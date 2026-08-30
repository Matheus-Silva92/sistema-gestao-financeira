import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../modules/cheque/models/cheque_models.dart';
import '../modules/financeiro/models/financeiro_models.dart';
import '../shared/formatters.dart';

typedef ParcelaTapCallback = void Function(int parcelaId);

/// Representação genérica de "uma conta que pode estar vencendo/vencida" —
/// tanto faz se é uma Parcela do Troca Contas ou um Cheque do Troca Cheque
/// Fácil: os dois viram um `_ContaAviso` antes de agendar, para o serviço
/// de notificações não precisar saber a diferença entre os dois módulos.
class _ContaAviso {
  final int id;
  final int origem; // 0 = parcela (financeiro), 1 = cheque
  final bool pago;
  final String dataVencimento;
  final String nome;
  final String numeroOuParcela;
  final double valor;
  _ContaAviso({
    required this.id,
    required this.origem,
    required this.pago,
    required this.dataVencimento,
    required this.nome,
    required this.numeroOuParcela,
    required this.valor,
  });
}

/// Notificações locais (Android) de parcelas/cheques vencendo ou vencidos.
///
/// Regras principais (ver prompt do usuário):
/// - ID da notificação é derivado do ID real da conta + do módulo de
///   origem (nunca aleatório), para permitir cancelar exatamente a
///   notificação certa e para que sincronizar várias vezes NUNCA crie
///   duplicatas — mesmo com uma parcela #7 do financeiro e um cheque #7
///   existindo ao mesmo tempo.
/// - A notificação só é cancelada quando o backend confirma o pagamento
///   (ver FinanceiroApi.pagarParcela / ChequeApi.atualizarStatusCheque)
///   — nunca só por ter sido tocada.
/// - O usuário escolhe, na tela de Perfil de qualquer um dos dois módulos
///   (a configuração é única para o app inteiro), quantos avisos por dia
///   quer e em quais horários.
/// - Falhas aqui (permissão negada, plugin indisponível, etc.) nunca podem
///   derrubar o app: as rotinas automáticas (sync, cancelamento) são
///   protegidas por try/catch. As rotinas chamadas manualmente pela tela de
///   configurações (teste, status) propagam o erro de propósito, para o
///   usuário conseguir ver exatamente o que está impedindo a notificação.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  static const _channelId = 'contas_parcelas';
  static const _channelName = 'Contas e parcelas';
  static const _channelDescription = 'Avisos de parcelas/cheques vencendo ou vencidos';
  static const _permissaoJaPedidaKey = 'notif_permissao_ja_pedida';
  static const _ativadoKey = 'notif_ativado';
  // Chave NOVA (v2): guarda cada horário como minutos desde a meia-noite
  // (0..1439), ex: "481,780" = 08:01 e 13:00. A chave antiga ('notif_horarios')
  // só guardava a HORA cheia (0..23) e por isso qualquer minuto diferente de
  // 00 era perdido/ignorado — é exatamente o bug relatado. Trocar de chave
  // (em vez de tentar reinterpretar o valor antigo) evita ambiguidade: um
  // "8" salvo no formato antigo não pode ser distinguido com segurança de um
  // "8" minutos do formato novo. Quem tinha configuração antiga volta a usar
  // o padrão uma única vez e pode reconfigurar em segundos.
  static const _horariosKey = 'notif_horarios_min_v2'; // "481,780,1080,1260"
  static const _idTeste = 999999999;

  // Horários padrão (usados até o usuário configurar os dele na tela de
  // Perfil), em MINUTOS desde a meia-noite: 08:00, 13:00, 18:00, 21:00.
  // O usuário pode escolher de 1 a 6 horários por dia, com QUALQUER minuto.
  static const List<int> _horariosPadrao = [8 * 60, 13 * 60, 18 * 60, 21 * 60];
  static const int _maxSlots = 6; // reserva de slots de ID, ver _cancelarConta
  static const int _minutosPorDia = 24 * 60;

  bool _initialized = false;
  ParcelaTapCallback? _onTap;
  int? _pendingParcelaId;

  /// Deve ser chamado uma única vez, antes do runApp.
  Future<void> init() async {
    if (_initialized) return;
    try {
      tzdata.initializeTimeZones();
      try {
        // Deriva o fuso local a partir do offset UTC do próprio aparelho
        // (sem depender de nenhum plugin nativo extra). Cobre bem o caso
        // mais comum (Brasil, sem horário de verão desde 2019: sempre um
        // número inteiro de horas). Fusos com meia hora (ex: Índia) não são
        // representáveis por um Etc/GMT fixo; nesse caso raro mantém o
        // fallback (UTC) em vez de quebrar a inicialização.
        final offsetMinutos = DateTime.now().timeZoneOffset.inMinutes;
        if (offsetMinutos % 60 == 0) {
          final horas = offsetMinutos ~/ 60;
          // Convenção invertida dos nomes Etc/GMT: "Etc/GMT-3" = UTC+3.
          final nomeZona = horas == 0 ? 'UTC' : 'Etc/GMT${horas > 0 ? '-' : '+'}${horas.abs()}';
          tz.setLocalLocation(tz.getLocation(nomeZona));
        }
      } catch (_) {
        // Sem fuso do aparelho disponível: mantém o padrão (UTC) em vez de
        // quebrar a inicialização — os horários podem ficar levemente
        // incorretos nesse caso raro, mas o app continua funcionando.
      }

      const androidInit = AndroidInitializationSettings('ic_notification');
      const initSettings = InitializationSettings(android: androidInit);

      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          _tratarToque(response.payload);
        },
      );

      const canal = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(canal);

      // App aberto a partir de uma notificação (app fechado/cold start).
      final detalhes = await _plugin.getNotificationAppLaunchDetails();
      if (detalhes?.didNotificationLaunchApp == true) {
        _tratarToque(detalhes?.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('NotificationService.init falhou (ignorado): $e');
    } finally {
      _initialized = true;
    }
  }

  void _tratarToque(String? payload) {
    if (payload == null) return;
    // payload = "origem:id" (ex: "0:42" = parcela 42, "1:7" = cheque 7).
    // Hoje só a aba de Parcelas sabe abrir a partir de uma notificação;
    // toques em avisos de cheque simplesmente abrem o app (comportamento
    // seguro, sem quebrar nada).
    final partes = payload.split(':');
    if (partes.length != 2) return;
    final origem = int.tryParse(partes[0]);
    final id = int.tryParse(partes[1]);
    if (origem != 0 || id == null) return;
    if (_onTap != null) {
      _onTap!(id);
    } else {
      // UI ainda não está pronta (cold start): guarda para consumir depois.
      _pendingParcelaId = id;
    }
  }

  /// Registrado pela UI assim que o navigatorKey estiver disponível. Se já
  /// havia um toque pendente (app aberto pela notificação), dispara na hora.
  void setTapHandler(ParcelaTapCallback handler) {
    _onTap = handler;
    final pendente = _pendingParcelaId;
    if (pendente != null) {
      _pendingParcelaId = null;
      handler(pendente);
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Pede a permissão de notificação (Android 13+) e de alarme exato
  /// (Android 12+) apenas uma vez por instalação, respeitando a resposta do
  /// usuário depois disso.
  Future<void> solicitarPermissaoSeNecessario() async {
    try {
      final jaPedida = await _storage.read(key: _permissaoJaPedidaKey);
      if (jaPedida == 'sim') return;
      await _android?.requestNotificationsPermission();
      try {
        // Sem essa permissão os avisos ainda funcionam, só ficam sujeitos a
        // atrasos do Android (modo inexato usado como fallback abaixo).
        await _android?.requestExactAlarmsPermission();
      } catch (_) {}
      await _storage.write(key: _permissaoJaPedidaKey, value: 'sim');
    } catch (e) {
      debugPrint('Permissão de notificação não pôde ser solicitada (ignorado): $e');
    }
  }

  /// true = permissão de notificação concedida agora. Usado pela tela de
  /// configurações para mostrar o status real ao usuário.
  Future<bool> permissaoConcedida() async {
    try {
      final ok = await _android?.areNotificationsEnabled();
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> estaAtivado() async {
    try {
      final v = await _storage.read(key: _ativadoKey);
      return v != 'nao'; // padrão: ativado
    } catch (_) {
      return true;
    }
  }

  /// Liga/desliga os avisos. Quando desligado, cancela tudo na hora. Quem
  /// chamar com `ativo: true` deve, em seguida, chamar `sincronizarParcelas`
  /// / `sincronizarCheques` (as telas de Perfil já fazem isso) para
  /// recriar os avisos pendentes.
  Future<void> definirAtivado(bool ativo) async {
    try {
      await _storage.write(key: _ativadoKey, value: ativo ? 'sim' : 'nao');
    } catch (_) {}
    if (!ativo) {
      await cancelarTodas();
    }
  }

  /// Horários configurados pelo usuário (1 a 6 por dia), cada um em MINUTOS
  /// desde a meia-noite (ex: 481 = 08:01). Use [horaDoMinuto]/[minutoDoMinuto]
  /// para exibir. Se ele nunca configurou nada, usa o padrão
  /// [08:00, 13:00, 18:00, 21:00].
  Future<List<int>> obterHorarios() async {
    try {
      final v = await _storage.read(key: _horariosKey);
      if (v == null || v.trim().isEmpty) return List.of(_horariosPadrao);
      final minutos = v
          .split(',')
          .map((s) => int.tryParse(s.trim()))
          .whereType<int>()
          .where((m) => m >= 0 && m < _minutosPorDia)
          .toSet()
          .toList()
        ..sort();
      if (minutos.isEmpty) return List.of(_horariosPadrao);
      return minutos.length > _maxSlots ? minutos.sublist(0, _maxSlots) : minutos;
    } catch (_) {
      return List.of(_horariosPadrao);
    }
  }

  /// Salva os horários escolhidos pelo usuário (de 1 a 6 horários/dia), cada
  /// um em MINUTOS desde a meia-noite — aceita QUALQUER minuto (0..1439),
  /// não só horas cheias. Não reagenda sozinho — quem chamar deve rodar
  /// `sincronizarParcelas`/`sincronizarCheques` em seguida (a tela de Perfil
  /// já faz isso).
  Future<void> definirHorarios(List<int> minutos) async {
    final validos = minutos.where((m) => m >= 0 && m < _minutosPorDia).toSet().toList()..sort();
    final limitados = (validos.isEmpty ? List.of(_horariosPadrao) : validos);
    final finais = limitados.length > _maxSlots ? limitados.sublist(0, _maxSlots) : limitados;
    try {
      await _storage.write(key: _horariosKey, value: finais.join(','));
    } catch (_) {}
  }

  /// Auxiliares para a UI converter "minutos desde a meia-noite" em hora/minuto.
  static int horaDoMinuto(int minutosDoDia) => minutosDoDia ~/ 60;
  static int minutoDoMinuto(int minutosDoDia) => minutosDoDia % 60;
  static int minutoDoDia(int hora, int minuto) => hora * 60 + minuto;

  /// Dispara uma notificação AGORA (não agendada), só para o usuário
  /// confirmar na hora que o canal/permissão/ícone estão funcionando —
  /// sem precisar esperar nenhum dos horários programados. Propaga o erro
  /// de propósito para a tela de configurações poder mostrá-lo.
  Future<void> enviarTeste() async {
    const detalhesAndroid = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
    );
    await _plugin.show(
      _idTeste,
      'Teste de notificação',
      'Se você está vendo isto, as notificações do app estão funcionando.',
      const NotificationDetails(android: detalhesAndroid),
    );
  }

  // ID = contaId * 100 + origem * 10 + slot. Isso garante que uma parcela
  // #7 (origem 0) e um cheque #7 (origem 1) NUNCA usam o mesmo conjunto de
  // IDs de notificação, mesmo tendo o mesmo número no banco de dados de
  // cada módulo.
  int _idSlot(int contaId, int origem, int slot) => contaId * 100 + origem * 10 + slot;

  /// Sincroniza as notificações com a lista completa de PARCELAS do
  /// usuário autenticado (módulo Troca Contas). Seguro para chamar quantas
  /// vezes for preciso (login, volta ao primeiro plano, etc.) — nunca cria
  /// duplicatas, sempre atualiza/reagenda usando o ID real da parcela.
  ///
  /// Retorna quantas parcelas ficaram com aviso ativo (útil para a tela de
  /// configurações mostrar "3 parcela(s) com aviso ativo" e o usuário
  /// conseguir confirmar que os dados batem com o esperado).
  Future<int> sincronizarParcelas(List<Parcela> parcelas) async {
    final contas = parcelas
        .map((p) => _ContaAviso(
              id: p.id,
              origem: 0,
              pago: p.status == 'pago',
              dataVencimento: p.dataVencimento,
              nome: (p.clienteNome == null || p.clienteNome!.trim().isEmpty) ? 'Cliente' : p.clienteNome!,
              numeroOuParcela: 'Parcela ${p.numero}',
              valor: p.valor,
            ))
        .toList();
    return _sincronizar(contas, origem: 0);
  }

  /// Igual a `sincronizarParcelas`, mas para os CHEQUES do módulo Troca
  /// Cheque Fácil.
  Future<int> sincronizarCheques(List<Cheque> cheques) async {
    final contas = cheques
        .map((c) => _ContaAviso(
              id: c.id,
              origem: 1,
              pago: c.status == 'pago' || c.status == 'cancelado',
              dataVencimento: c.dataVencimento,
              nome: (c.clienteNome == null || c.clienteNome!.trim().isEmpty) ? 'Cliente' : c.clienteNome!,
              numeroOuParcela: c.numeroCheque == null || c.numeroCheque!.trim().isEmpty
                  ? 'Cheque'
                  : 'Cheque nº ${c.numeroCheque}',
              valor: c.valor,
            ))
        .toList();
    return _sincronizar(contas, origem: 1);
  }

  Future<int> _sincronizar(List<_ContaAviso> contas, {required int origem}) async {
    if (!_initialized) return 0;
    try {
      if (!await estaAtivado()) {
        // Não usa cancelarTodas() aqui: cancelarTodas() derruba avisos do
        // OUTRO módulo também, e aqui só sabemos que ESTE módulo está
        // sincronizando. Quem desliga o interruptor já chama
        // cancelarTodas() diretamente (ver definirAtivado).
        return 0;
      }
      final horarios = await obterHorarios();
      final idsAtivos = <int>{};
      for (final c in contas) {
        if (c.pago) {
          await _cancelarConta(c.id, origem);
          continue;
        }
        final bucket = _bucketDe(c.dataVencimento);
        if (bucket == null) {
          // Ainda não está próxima do vencimento: garante que não existe
          // notificação "adiantada" para ela.
          await _cancelarConta(c.id, origem);
          continue;
        }
        idsAtivos.add(c.id);
        await _agendarConta(c, bucket, horarios);
      }
      await _cancelarOrfas(idsAtivos, origem);
      return idsAtivos.length;
    } catch (e) {
      debugPrint('Sincronização de notificações falhou (ignorado): $e');
      return 0;
    }
  }

  /// Cancela as notificações diárias de uma PARCELA (chamado quando o
  /// backend confirma o pagamento, ou quando a parcela deixa de existir).
  Future<void> cancelarParcela(int parcelaId) => _cancelarConta(parcelaId, 0);

  /// Cancela as notificações diárias de um CHEQUE (chamado quando o
  /// backend confirma o pagamento/cancelamento).
  Future<void> cancelarCheque(int chequeId) => _cancelarConta(chequeId, 1);

  Future<void> _cancelarConta(int contaId, int origem) async {
    try {
      for (var slot = 1; slot <= _maxSlots; slot++) {
        await _plugin.cancel(_idSlot(contaId, origem, slot));
      }
    } catch (e) {
      debugPrint('Cancelamento de notificação falhou (ignorado): $e');
    }
  }

  /// Cancela todas as notificações dos dois módulos (usado no logout e ao
  /// desativar nas configurações, já que as contas pertencem a um usuário
  /// específico).
  Future<void> cancelarTodas() async {
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('cancelarTodas falhou (ignorado): $e');
    }
  }

  /// Remove notificações "órfãs" de UM módulo: contas que já tiveram
  /// notificação agendada por este app mas que não aparecem mais entre as
  /// ativas (foram pagas em outro dispositivo/no site, ou foram
  /// excluídas). Só mexe nos IDs do `origem` informado, para nunca afetar
  /// as notificações pendentes do outro módulo.
  Future<void> _cancelarOrfas(Set<int> idsAtivos, int origem) async {
    try {
      final pendentes = await _plugin.pendingNotificationRequests();
      for (final req in pendentes) {
        if (req.id == _idTeste) continue;
        final slot = req.id % 10;
        if (slot < 1 || slot > _maxSlots) continue; // não é nosso esquema de ID
        final origemDoId = (req.id ~/ 10) % 10;
        if (origemDoId != origem) continue; // pertence ao outro módulo
        final contaId = req.id ~/ 100;
        if (!idsAtivos.contains(contaId)) {
          await _plugin.cancel(req.id);
        }
      }
    } catch (e) {
      debugPrint('Limpeza de notificações órfãs falhou (ignorado): $e');
    }
  }

  /// 'amanha' | 'hoje' | 'atrasada' | null (ainda não é hora de notificar).
  String? _bucketDe(String dataVencimentoIso) {
    try {
      final soData =
          dataVencimentoIso.length >= 10 ? dataVencimentoIso.substring(0, 10) : dataVencimentoIso;
      final partes = soData.split('-');
      if (partes.length != 3) return null;
      final venc = DateTime(int.parse(partes[0]), int.parse(partes[1]), int.parse(partes[2]));
      final agora = DateTime.now();
      final hoje = DateTime(agora.year, agora.month, agora.day);
      final diff = venc.difference(hoje).inDays;
      if (diff < 0) return 'atrasada';
      if (diff == 0) return 'hoje';
      if (diff == 1) return 'amanha';
      return null;
    } catch (_) {
      return null;
    }
  }

  (String, String) _textoDe(_ContaAviso c, String bucket) {
    final valorFmt = _moeda.format(c.valor);
    switch (bucket) {
      case 'amanha':
        return ('Conta vence amanhã', '${c.nome} — ${c.numeroOuParcela}\n$valorFmt');
      case 'hoje':
        return ('Conta vencendo hoje', '${c.nome} — ${c.numeroOuParcela}\n$valorFmt');
      default:
        return (
          'Conta vencida',
          '${c.nome} — ${c.numeroOuParcela}\n$valorFmt\nVencida desde ${formatarDataBr(c.dataVencimento)}'
        );
    }
  }

  Future<void> _agendarConta(_ContaAviso c, String bucket, List<int> horarios) async {
    final (titulo, corpo) = _textoDe(c, bucket);
    final payload = '${c.origem}:${c.id}';

    final detalhesAndroid = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      // Regra mais importante do pedido: tocar na notificação NÃO pode
      // fazer ela desaparecer sozinha. Só o pagamento confirmado cancela.
      autoCancel: false,
      // `ongoing: false` para não impedir o usuário de dispensar
      // manualmente pelas configurações normais do Android (nada de
      // gambiarra para prender a notificação contra a vontade do usuário).
      ongoing: false,
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(corpo),
    );
    final detalhes = NotificationDetails(android: detalhesAndroid);

    // Sempre limpa TODOS os slots reservados (0.._maxSlots) antes de
    // reagendar só os horários atuais: se o usuário tinha 4 horários
    // configurados e reduziu para 2, os slots 3 e 4 antigos não podem
    // sobrar "presos" tocando no horário velho.
    for (var slot = 1; slot <= _maxSlots; slot++) {
      await _plugin.cancel(_idSlot(c.id, c.origem, slot));
    }

    for (var i = 0; i < horarios.length; i++) {
      final minutosDoDia = horarios[i];
      final slot = i + 1;
      final id = _idSlot(c.id, c.origem, slot);
      final quando = _proximaOcorrencia(minutosDoDia);
      try {
        // Tenta horário exato primeiro (mais confiável). Se o aparelho não
        // conceder a permissão de alarme exato (Android 12+), cai para o
        // modo inexato em vez de simplesmente não agendar nada.
        await _plugin.zonedSchedule(
          id,
          titulo,
          corpo,
          quando,
          detalhes,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: payload,
        );
      } catch (e) {
        debugPrint('Agendamento exato falhou, tentando modo inexato: $e');
        try {
          await _plugin.zonedSchedule(
            id,
            titulo,
            corpo,
            quando,
            detalhes,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: DateTimeComponents.time,
            payload: payload,
          );
        } catch (e2) {
          debugPrint('Agendamento de notificação falhou (ignorado): $e2');
        }
      }
    }
  }

  /// [minutosDoDia] é o horário em minutos desde a meia-noite (ex: 481 =
  /// 08:01), aceitando QUALQUER minuto, não só horas cheias.
  tz.TZDateTime _proximaOcorrencia(int minutosDoDia) {
    final hora = minutosDoDia ~/ 60;
    final minuto = minutosDoDia % 60;
    final agora = tz.TZDateTime.now(tz.local);
    var data = tz.TZDateTime(tz.local, agora.year, agora.month, agora.day, hora, minuto);
    if (data.isBefore(agora)) {
      data = data.add(const Duration(days: 1));
    }
    return data;
  }
}
