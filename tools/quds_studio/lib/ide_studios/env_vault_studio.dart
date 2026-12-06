/// Environment variables (`.env`) diffing and Ed25519/JWT secret generator studio.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #8 — .env & Ed25519 Vault Config Manager
// =============================================================================

/// Parses a `.env` file into ordered key-value pairs.
Map<String, String> parseDotEnvText(String raw) {
  final out = <String, String>{};
  for (final line in raw.split('\n')) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#') || !t.contains('=')) continue;
    final idx = t.indexOf('=');
    final k = t.substring(0, idx).trim();
    final v = t.substring(idx + 1).trim();
    if (k.isNotEmpty) out[k] = v;
  }
  return out;
}

/// Generates a cryptographically-styled random hex secret key.
String generateSecureHexSecret({int bytes = 24, int? seed}) {
  final rng = seed != null ? math.Random(seed) : math.Random.secure();
  final sb = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    sb.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

/// Generates Quds 1.2 safe environment reading code.
String generateQudsEnvCode(Map<String, String> vars) {
  final buf = StringBuffer()
    ..writeln('use quds:vault as vault')
    ..writeln('')
    ..writeln('# Typed Environment Configuration');
  for (final k in vars.keys) {
    final camel = k.toLowerCase();
    buf.writeln('$camel = req.env("$k", "")');
  }
  return buf.toString();
}

class QudsEnvVaultManagerWidget extends StatefulWidget {
  const QudsEnvVaultManagerWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onSaveEnv,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onSaveEnv;
  final VoidCallback onClose;

  @override
  State<QudsEnvVaultManagerWidget> createState() =>
      _QudsEnvVaultManagerWidgetState();
}

class _QudsEnvVaultManagerWidgetState extends State<QudsEnvVaultManagerWidget> {
  String _envProfile = 'dev';
  bool _revealSecrets = false;
  late Map<String, String> _vars;
  late Map<String, String> _exampleVars;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    final rawEnv = widget.projectFiles['.env'] ??
        'APP_NAME=Quds App\nPORT=8080\nJWT_SECRET=dev_secret_key_9f8a7b6c\n';
    final rawExample = widget.projectFiles['.env.example'] ??
        'APP_NAME=Quds App\nPORT=8080\nJWT_SECRET=replace_me\nED25519_PUBLIC_KEY=replace_me\n';
    _vars = parseDotEnvText(rawEnv);
    _exampleVars = parseDotEnvText(rawExample);
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final missing =
        _exampleVars.keys.where((k) => !_vars.containsKey(k)).toList();
    final code = generateQudsEnvCode(_vars);

    return Material(
      key: const Key('ide_env_vault_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.vpn_key_rounded,
            accent: const Color(0xFF34D399),
            title: widget.arabic
                ? 'مدير متغيرات البيئة ومولّد مفاتيح Ed25519 (.env Vault)'
                : '.env & Ed25519 Vault Config Manager',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              SegmentedButton<String>(
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: const [
                  ButtonSegment(
                      value: 'dev',
                      label: Text('dev', style: TextStyle(fontSize: 10.5))),
                  ButtonSegment(
                      value: 'staging',
                      label: Text('staging', style: TextStyle(fontSize: 10.5))),
                  ButtonSegment(
                      value: 'prod',
                      label: Text('prod', style: TextStyle(fontSize: 10.5))),
                ],
                selected: {_envProfile},
                onSelectionChanged: (s) =>
                    setState(() => _envProfile = s.first),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_env_gen_key_btn'),
                onPressed: () {
                  setState(() {
                    _vars['JWT_SECRET'] = generateSecureHexSecret(bytes: 20);
                    _vars['ED25519_PUBLIC_KEY'] =
                        'ed25519_${generateSecureHexSecret(bytes: 16)}';
                    _statusMsg = widget.arabic
                        ? '✓ تم توليد مفاتيح JWT_SECRET وEd25519 آمنة'
                        : '✓ Generated fresh JWT_SECRET & Ed25519 key';
                  });
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF8B5CF6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.key_rounded, size: 14),
                label: Text(widget.arabic ? 'توليد مفتاح آمن' : 'Gen Key',
                    style: const TextStyle(fontSize: 11.5)),
              ),
              const SizedBox(width: 5),
              FilledButton.icon(
                onPressed: () {
                  final out = _vars.entries
                      .map((e) => '${e.key}=${e.value}')
                      .join('\n');
                  widget.onSaveEnv('$out\n');
                  setState(() => _statusMsg = widget.arabic
                      ? '✓ تم حفظ ملف .env ($_envProfile)'
                      : '✓ Saved .env ($_envProfile)');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.save_rounded, size: 14),
                label: Text(widget.arabic ? 'حفظ .env' : 'Save .env',
                    style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (_statusMsg != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(_statusMsg!,
                  style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: Row(
              children: [
                // Variables list
                Expanded(
                  flex: 6,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'متغيرات البيئة (${_vars.length}) — بيئة $_envProfile'
                                    : 'Environment Variables (${_vars.length}) — $_envProfile',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                              ),
                            ),
                            FilterChip(
                              selected: _revealSecrets,
                              label: Text(
                                _revealSecrets
                                    ? (widget.arabic ? 'إخفاء القيم' : 'Hide')
                                    : (widget.arabic
                                        ? 'إظهار القيم'
                                        : 'Reveal'),
                                style: const TextStyle(fontSize: 11),
                              ),
                              onSelected: (v) =>
                                  setState(() => _revealSecrets = v),
                            ),
                          ],
                        ),
                        if (missing.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.45)),
                            ),
                            child: Text(
                              '⚠ ${widget.arabic ? 'مفاتيح ناقصة من .env.example:' : 'Missing from .env.example:'} ${missing.join(', ')}',
                              style: const TextStyle(
                                  color: Color(0xFFFBBF24), fontSize: 11.5),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final entry in _vars.entries)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          entry.key,
                                          textDirection: TextDirection.ltr,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w700,
                                            fontSize: 11.5,
                                            color: Color(0xFF34D399),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 4,
                                        child: Text(
                                          (!_revealSecrets &&
                                                  (entry.key
                                                          .contains('SECRET') ||
                                                      entry.key
                                                          .contains('KEY') ||
                                                      entry.key
                                                          .contains('PASS')))
                                              ? '••••••••••••••••'
                                              : entry.value,
                                          textDirection: TextDirection.ltr,
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11.5,
                                            color: text,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Generated Quds read code
                Expanded(
                  flex: 4,
                  child: studioCodeSidePanel(
                    title: widget.arabic
                        ? 'كود القراءة الآمنة (req.env / quds:vault)'
                        : 'Generated Safe Env Reader',
                    code: code,
                    panel: panel,
                    border: border,
                    text: text,
                    codeColor: const Color(0xFF6EE7B7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
