import 'package:flutter/material.dart';
import 'theme.dart';

/// Réplica de renderCalendario()/desenharCalendario() do site: mostra um
/// mês por vez, com navegação, e destaca os dias que têm parcela (cor
/// conforme o status), igual à legenda "Vencimento previsto / Pago / Atrasado".
///
/// [diasStatus] é um mapa 'yyyy-MM-dd' -> 'pendente'|'pago'|'atrasado'.
class MiniCalendario extends StatefulWidget {
  final Map<String, String> diasStatus;
  final DateTime mesInicial;

  const MiniCalendario({
    super.key,
    required this.diasStatus,
    required this.mesInicial,
  });

  @override
  State<MiniCalendario> createState() => _MiniCalendarioState();
}

class _MiniCalendarioState extends State<MiniCalendario> {
  late DateTime _mes;

  @override
  void initState() {
    super.initState();
    _mes = DateTime(widget.mesInicial.year, widget.mesInicial.month);
  }

  @override
  void didUpdateWidget(covariant MiniCalendario oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mesInicial.year != widget.mesInicial.year ||
        oldWidget.mesInicial.month != widget.mesInicial.month) {
      _mes = DateTime(widget.mesInicial.year, widget.mesInicial.month);
    }
  }

  static String _chave(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Color _corStatus(String status) {
    switch (status) {
      case 'pago':
        return AppColors.mint;
      case 'atrasado':
        return AppColors.red;
      default:
        return AppColors.green; // pendente / vencimento previsto
    }
  }

  static const _nomesMes = [
    '', 'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho',
    'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro'
  ];

  @override
  Widget build(BuildContext context) {
    final primeiroDia = DateTime(_mes.year, _mes.month, 1);
    final diasNoMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final offset = primeiroDia.weekday % 7; // domingo = 0
    final hoje = DateTime.now();
    // Cor do módulo atual (azul no TrocaContas, verde no TrocaCheque),
    // usada para dar fundo às setas de navegação do calendário — antes
    // ficavam sem nenhum destaque e praticamente somem no fundo cinza.
    final corModulo = Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(Icons.chevron_left, size: 18, color: corModulo),
                style: IconButton.styleFrom(
                  backgroundColor: corModulo.withOpacity(0.12),
                  shape: const CircleBorder(),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month - 1)),
              ),
              Text('${_nomesMes[_mes.month]} de ${_mes.year}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              IconButton(
                icon: Icon(Icons.chevron_right, size: 18, color: corModulo),
                style: IconButton.styleFrom(
                  backgroundColor: corModulo.withOpacity(0.12),
                  shape: const CircleBorder(),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month + 1)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final letra in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                Center(
                    child: Text(letra,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textSoft, fontWeight: FontWeight.w600))),
              for (var i = 0; i < offset; i++) const SizedBox.shrink(),
              for (var dia = 1; dia <= diasNoMes; dia++)
                Builder(builder: (_) {
                  final data = DateTime(_mes.year, _mes.month, dia);
                  final status = widget.diasStatus[_chave(data)];
                  final ehHoje =
                      data.year == hoje.year && data.month == hoje.month && data.day == hoje.day;
                  return Center(
                    child: Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: status != null ? _corStatus(status).withOpacity(.85) : null,
                        shape: BoxShape.circle,
                        border: ehHoje ? Border.all(color: AppColors.primary, width: 1.4) : null,
                      ),
                      child: Text('$dia',
                          style: TextStyle(
                            fontSize: 11,
                            color: status != null ? Colors.white : AppColors.text,
                            fontWeight: status != null ? FontWeight.w700 : FontWeight.w400,
                          )),
                    ),
                  );
                }),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            children: [
              _legenda('Vencimento previsto', AppColors.green),
              _legenda('Pago', AppColors.mint),
              _legenda('Atrasado', AppColors.red),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legenda(String texto, Color cor) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(texto, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
        ],
      );
}
