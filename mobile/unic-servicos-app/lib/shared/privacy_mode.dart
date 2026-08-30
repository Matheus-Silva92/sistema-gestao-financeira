import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Controlador do "Modo Discreto": quando ligado, os valores em R$ (e
/// outros dados sensíveis, como CPF/telefone) somem da tela e viram
/// "••••••" — pensado para o usuário poder abrir o app perto do cliente,
/// em transporte público etc. sem expor números.
///
/// Existe uma instância independente por módulo ([financeiro] e [cheque]),
/// cada uma persistida com sua própria chave — ligar num módulo não liga
/// automaticamente no outro.
class ModoDiscreto extends ValueNotifier<bool> {
  final String _chave;
  static const _storage = FlutterSecureStorage();

  ModoDiscreto._(this._chave) : super(false) {
    _carregar();
  }

  static final ModoDiscreto financeiro = ModoDiscreto._('modo_discreto_financeiro');
  static final ModoDiscreto cheque = ModoDiscreto._('modo_discreto_cheque');

  Future<void> _carregar() async {
    try {
      final salvo = await _storage.read(key: _chave);
      if (salvo != null) value = salvo == '1';
    } catch (_) {
      // Sem storage disponível (ex: primeiro boot) -> mantém desligado.
    }
  }

  Future<void> alternar() async {
    value = !value;
    try {
      await _storage.write(key: _chave, value: value ? '1' : '0');
    } catch (_) {}
  }
}

/// Máscara padrão usada no lugar de valores em R$/dados sensíveis quando
/// o modo discreto está ligado.
const String mascaraDiscreta = 'R\$ ••••••';
const String mascaraDiscretaSimples = '••••••';

/// Aplica a máscara a [texto] se [notifier] estiver com o modo discreto
/// ligado — usado no lugar de exibir direto o retorno de um
/// `NumberFormat.currency(...).format(...)` (ou qualquer outro dado
/// sensível) nas telas dos dois módulos.
String ocultar(ValueNotifier<bool> notifier, String texto, {String? mascara}) {
  return notifier.value ? (mascara ?? mascaraDiscretaSimples) : texto;
}

/// Mixin utilitário para as telas (State) que precisam repintar quando o
/// usuário liga/desliga o modo discreto — sem precisar recarregar dados
/// da API (diferente do DataRefreshBus). Basta chamar
/// `escutarModoDiscreto(ModoDiscreto.financeiro)` no initState e
/// `pararDeEscutarModoDiscreto()` no dispose.
mixin ModoDiscretoAware<T extends StatefulWidget> on State<T> {
  ModoDiscreto? _modoDiscretoEscutado;

  void escutarModoDiscreto(ModoDiscreto notifier) {
    _modoDiscretoEscutado = notifier;
    notifier.addListener(_repintar);
  }

  void pararDeEscutarModoDiscreto() {
    _modoDiscretoEscutado?.removeListener(_repintar);
  }

  void _repintar() {
    if (mounted) setState(() {});
  }
}

/// Botão de olho para ligar/desligar o modo discreto — usado na AppBar
/// dos dois shells (Financeiro e Cheque). Ícone maior e nas cores da
/// bandeira do Brasil (pedido do cliente): círculo do meio (a "pupila")
/// verde, resto do olho (contorno) amarelo.
class BotaoModoDiscreto extends StatelessWidget {
  final ModoDiscreto notifier;
  const BotaoModoDiscreto({super.key, required this.notifier});

  @override
  Widget build(BuildContext context) {
    // Verde e amarelo fixos (bandeira do Brasil), independentes da cor
    // do módulo (azul no Financeiro, verde no Cheque) — o ícone deve
    // sempre ficar verde/amarelo, não a cor do tema.
    const verdeBandeira = Color(0xFF009C3B);
    const amareloBandeira = Color(0xFFFFDF00);
    return ValueListenableBuilder<bool>(
      valueListenable: notifier,
      builder: (_, oculto, __) => IconButton(
        tooltip: oculto ? 'Mostrar valores' : 'Modo discreto (ocultar valores)',
        onPressed: notifier.alternar,
        iconSize: 30,
        icon: SizedBox(
          width: 32,
          height: 32,
          child: oculto
              // Olho fechado: sem "pupila" para mostrar, só o traço —
              // mantém o amarelo da bandeira.
              ? const Icon(Icons.visibility_off_rounded, size: 28, color: amareloBandeira)
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.remove_red_eye_outlined, size: 30, color: amareloBandeira),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(color: verdeBandeira, shape: BoxShape.circle),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
