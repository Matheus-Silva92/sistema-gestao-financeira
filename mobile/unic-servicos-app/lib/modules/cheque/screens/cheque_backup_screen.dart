import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../shared/theme.dart';
import '../services/cheque_api.dart';

class ChequeBackupScreen extends StatefulWidget {
  const ChequeBackupScreen({super.key});
  @override
  State<ChequeBackupScreen> createState() => _ChequeBackupScreenState();
}

class _ChequeBackupScreenState extends State<ChequeBackupScreen> {
  final _api = ChequeApi();
  bool _exportando = false;
  bool _restaurando = false;
  String? _mensagem;
  Map<String, dynamic>? _ultimoBackup;

  Future<void> _exportar() async {
    setState(() {
      _exportando = true;
      _mensagem = null;
    });
    try {
      final backup = await _api.exportarBackup();
      setState(() {
        _ultimoBackup = backup;
        _mensagem =
            'Backup gerado: ${(backup['clientes'] as List?)?.length ?? 0} clientes, '
            '${(backup['cheques'] as List?)?.length ?? 0} cheques.';
      });
    } catch (e) {
      setState(() => _mensagem = e.toString());
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _restaurarDoUltimoBackup() async {
    if (_ultimoBackup == null) return;
    setState(() {
      _restaurando = true;
      _mensagem = null;
    });
    try {
      final resultado = await _api.restaurarBackup(
        _ultimoBackup!['clientes'] ?? [],
        _ultimoBackup!['cheques'] ?? [],
      );
      setState(() => _mensagem = resultado['mensagem'] ?? 'Backup restaurado.');
    } catch (e) {
      setState(() => _mensagem = e.toString());
    } finally {
      if (mounted) setState(() => _restaurando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Icon(Icons.backup, size: 48, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text('Backup e restauração', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text(
          'Exporte todos os seus clientes e cheques em JSON, ou restaure um backup anterior.',
          style: TextStyle(color: AppColors.textMuted),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: _exportando ? null : _exportar,
          icon: const Icon(Icons.download),
          label: Text(_exportando ? 'Gerando...' : 'Exportar backup'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: (_ultimoBackup == null || _restaurando) ? null : _restaurarDoUltimoBackup,
          icon: const Icon(Icons.upload),
          label: Text(_restaurando ? 'Restaurando...' : 'Restaurar último backup gerado'),
        ),
        if (_mensagem != null) ...[
          const SizedBox(height: 16),
          Text(_mensagem!, style: const TextStyle(color: AppColors.textMuted)),
        ],
        if (_ultimoBackup != null) ...[
          const SizedBox(height: 20),
          const Text('Prévia do JSON:', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.bgAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              const JsonEncoder.withIndent('  ').convert(_ultimoBackup).substring(
                  0, _ultimoBackup.toString().length > 800 ? 800 : _ultimoBackup.toString().length),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ],
      ],
    );
  }
}
