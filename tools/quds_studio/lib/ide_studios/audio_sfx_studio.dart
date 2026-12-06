/// Procedural audio SFX synthesizer, live oscilloscope/ADSR viewer, and 16-bit PCM WAV exporter.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

// =============================================================================
// #4 — Procedural Audio SFX & Waveform Synth Studio (`quds:audio` + Real WAV)
// =============================================================================

/// Configurable procedural SFX synth parameters.
class QudsSfxPreset {
  const QudsSfxPreset({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.waveform, // sine, square, saw, triangle, noise
    required this.freqHz,
    required this.slideHz,
    required this.durationMs,
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String waveform;
  final double freqHz;
  final double slideHz;
  final int durationMs;
  final double attack;
  final double decay;
  final double sustain;
  final double release;
}

const List<QudsSfxPreset> qudsBuiltInSfxPresets = [
  QudsSfxPreset(
    id: 'laser',
    nameAr: 'ليزر فضائي',
    nameEn: 'Laser Zap',
    waveform: 'saw',
    freqHz: 920,
    slideHz: -680,
    durationMs: 260,
    attack: 0.04,
    decay: 0.25,
    sustain: 0.45,
    release: 0.35,
  ),
  QudsSfxPreset(
    id: 'jump',
    nameAr: 'قفزة لاعب',
    nameEn: 'Hero Jump',
    waveform: 'square',
    freqHz: 260,
    slideHz: 420,
    durationMs: 220,
    attack: 0.05,
    decay: 0.20,
    sustain: 0.65,
    release: 0.25,
  ),
  QudsSfxPreset(
    id: 'coin',
    nameAr: 'جمع عملة',
    nameEn: 'Coin Pickup',
    waveform: 'triangle',
    freqHz: 988,
    slideHz: 330,
    durationMs: 280,
    attack: 0.02,
    decay: 0.18,
    sustain: 0.55,
    release: 0.45,
  ),
  QudsSfxPreset(
    id: 'explosion',
    nameAr: 'انفجار قوي',
    nameEn: 'Explosion',
    waveform: 'noise',
    freqHz: 140,
    slideHz: -110,
    durationMs: 480,
    attack: 0.02,
    decay: 0.38,
    sustain: 0.30,
    release: 0.50,
  ),
  QudsSfxPreset(
    id: 'powerup',
    nameAr: 'تعزيز طاقة',
    nameEn: 'Power-Up',
    waveform: 'sine',
    freqHz: 440,
    slideHz: 560,
    durationMs: 360,
    attack: 0.08,
    decay: 0.15,
    sustain: 0.72,
    release: 0.30,
  ),
  QudsSfxPreset(
    id: 'chime',
    nameAr: 'تنبيه واجهة',
    nameEn: 'UI Chime',
    waveform: 'sine',
    freqHz: 740,
    slideHz: 120,
    durationMs: 200,
    attack: 0.03,
    decay: 0.22,
    sustain: 0.40,
    release: 0.55,
  ),
];

/// Synthesizes normalized mono PCM samples (`-1.0..1.0`) for the given preset.
Float32List synthesizeQudsSfxSamples({
  required String waveform,
  required double freqHz,
  required double slideHz,
  required int durationMs,
  required double attack,
  required double decay,
  required double sustain,
  required double release,
  int sampleRate = 22050,
}) {
  final n = ((sampleRate * durationMs) / 1000.0).round().clamp(128, 44100);
  final out = Float32List(n);
  var phase = 0.0;
  var lcg = 0x13579BDF;

  for (var i = 0; i < n; i++) {
    final t = i / n;
    // ADSR envelope
    double env;
    final aEnd = attack.clamp(0.01, 0.4);
    final dEnd = (aEnd + decay.clamp(0.01, 0.4)).clamp(aEnd + 0.01, 0.85);
    final rStart = (1.0 - release.clamp(0.05, 0.6)).clamp(dEnd, 0.98);
    if (t < aEnd) {
      env = t / aEnd;
    } else if (t < dEnd) {
      final dt = (t - aEnd) / (dEnd - aEnd);
      env = 1.0 - dt * (1.0 - sustain);
    } else if (t < rStart) {
      env = sustain;
    } else {
      final rt = (t - rStart) / (1.0 - rStart);
      env = sustain * (1.0 - rt);
    }

    final curFreq = (freqHz + slideHz * t).clamp(35.0, 6000.0);
    phase += (2.0 * math.pi * curFreq) / sampleRate;
    final normPhase = (phase / (2.0 * math.pi)) % 1.0;

    double osc;
    switch (waveform) {
      case 'square':
        osc = normPhase < 0.5 ? 0.85 : -0.85;
      case 'saw':
        osc = 2.0 * normPhase - 1.0;
      case 'triangle':
        osc = 1.0 - 4.0 * (normPhase - 0.5).abs();
      case 'noise':
        lcg = (lcg * 1664525 + 1013904223) & 0x7FFFFFFF;
        osc = (lcg / 0x3FFFFFFF) - 1.0;
      default:
        osc = math.sin(phase);
    }
    out[i] = (osc * env).clamp(-1.0, 1.0);
  }
  return out;
}

/// Encodes mono PCM samples into a real binary RIFF/WAVE 16-bit `.wav` file.
Uint8List encodeQudsWav16(Float32List samples, {int sampleRate = 22050}) {
  final dataLen = samples.length * 2;
  final buf = ByteData(44 + dataLen);
  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buf.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buf.setUint32(4, 36 + dataLen, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buf.setUint32(16, 16, Endian.little);
  buf.setUint16(20, 1, Endian.little); // PCM
  buf.setUint16(22, 1, Endian.little); // Mono
  buf.setUint32(24, sampleRate, Endian.little);
  buf.setUint32(28, sampleRate * 2, Endian.little);
  buf.setUint16(32, 2, Endian.little);
  buf.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  buf.setUint32(40, dataLen, Endian.little);

  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i] * 32767.0).round().clamp(-32768, 32767);
    buf.setInt16(44 + i * 2, v, Endian.little);
  }
  return buf.buffer.asUint8List();
}

/// Generates clean Quds 1.2 `quds:audio` synth code.
String generateQudsAudioSynthCode({
  required String presetId,
  required String waveform,
  required double freqHz,
  required double slideHz,
  required int durationMs,
  required double attack,
  required double decay,
  required double sustain,
  required double release,
}) {
  return '''use quds:audio as audio

# Procedural SFX: $presetId
sfx_$presetId = audio.synth(
  wave: "$waveform",
  freq: ${freqHz.toStringAsFixed(0)},
  slide: ${slideHz.toStringAsFixed(0)},
  durationMs: $durationMs,
  adsr: [${attack.toStringAsFixed(2)}, ${decay.toStringAsFixed(2)}, ${sustain.toStringAsFixed(2)}, ${release.toStringAsFixed(2)}],
)

audio.play(sfx_$presetId, volume: 0.85)
''';
}

/// Feature #4 — Procedural Audio SFX & Waveform Synth Studio.
class QudsAudioSfxStudioWidget extends StatefulWidget {
  const QudsAudioSfxStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onExportWavBase64,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final void Function(String fileName, String base64Wav) onExportWavBase64;
  final VoidCallback onClose;

  @override
  State<QudsAudioSfxStudioWidget> createState() =>
      _QudsAudioSfxStudioWidgetState();
}

class _QudsAudioSfxStudioWidgetState extends State<QudsAudioSfxStudioWidget> {
  String _presetId = 'laser';
  String _waveform = 'saw';
  double _freqHz = 920;
  double _slideHz = -680;
  int _durationMs = 260;
  double _attack = 0.04;
  double _decay = 0.25;
  double _sustain = 0.45;
  double _release = 0.35;
  String? _exportStatus;

  void _applyPreset(QudsSfxPreset p) {
    setState(() {
      _presetId = p.id;
      _waveform = p.waveform;
      _freqHz = p.freqHz;
      _slideHz = p.slideHz;
      _durationMs = p.durationMs;
      _attack = p.attack;
      _decay = p.decay;
      _sustain = p.sustain;
      _release = p.release;
      _exportStatus = null;
    });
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

    final samples = synthesizeQudsSfxSamples(
      waveform: _waveform,
      freqHz: _freqHz,
      slideHz: _slideHz,
      durationMs: _durationMs,
      attack: _attack,
      decay: _decay,
      sustain: _sustain,
      release: _release,
    );
    final wavBytes = encodeQudsWav16(samples);
    final code = generateQudsAudioSynthCode(
      presetId: _presetId,
      waveform: _waveform,
      freqHz: _freqHz,
      slideHz: _slideHz,
      durationMs: _durationMs,
      attack: _attack,
      decay: _decay,
      sustain: _sustain,
      release: _release,
    );

    return Material(
      key: const Key('ide_audio_sfx_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded,
                    size: 18, color: Color(0xFFA78BFA)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو المؤثرات الصوتية والموجات الإجرائية (quds:audio SFX)'
                        : 'Procedural SFX & Waveform Synth Studio (quds:audio)',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilledButton.icon(
                  key: const Key('ide_audio_export_wav_btn'),
                  onPressed: () {
                    final fname = 'sfx_$_presetId.wav.b64';
                    widget.onExportWavBase64(fname, base64Encode(wavBytes));
                    setState(() {
                      _exportStatus = widget.arabic
                          ? '✓ تم توليد وتصدير WAV حقيقي (${(wavBytes.length / 1024).toStringAsFixed(1)} KB • 22.05kHz 16-bit PCM)'
                          : '✓ Exported 16-bit PCM WAV (${(wavBytes.length / 1024).toStringAsFixed(1)} KB)';
                    });
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.audio_file_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'تصدير .wav' : 'Export .wav',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  key: const Key('ide_audio_insert_code_btn'),
                  onPressed: () => widget.onInsertCode(code),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'إدراج كود الصوت' : 'Insert Code',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          if (_exportStatus != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(
                _exportStatus!,
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                // Left: Presets + Waveform & ADSR controls
                SizedBox(
                  width: 280,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.arabic
                                ? 'مؤثرات ألعاب وواجهات جاهزة'
                                : 'Game & UI SFX Presets',
                            style: TextStyle(
                                color: text,
                                fontWeight: FontWeight.w700,
                                fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final p in qudsBuiltInSfxPresets)
                                ChoiceChip(
                                  key: Key('ide_sfx_preset_${p.id}'),
                                  label: Text(
                                    widget.arabic ? p.nameAr : p.nameEn,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: _presetId == p.id,
                                  onSelected: (_) => _applyPreset(p),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.arabic ? 'شكل الموجة' : 'Oscillator Wave',
                            style: TextStyle(
                                color: text,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5),
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: [
                              for (final wf in [
                                'sine',
                                'square',
                                'saw',
                                'triangle',
                                'noise'
                              ])
                                ChoiceChip(
                                  label: Text(wf,
                                      style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5)),
                                  selected: _waveform == wf,
                                  onSelected: (_) =>
                                      setState(() => _waveform = wf),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _synthSlider(
                              widget.arabic ? 'التردد (Hz)' : 'Frequency',
                              '${_freqHz.round()} Hz',
                              _freqHz,
                              80,
                              2000,
                              (v) => setState(() => _freqHz = v),
                              text,
                              muted),
                          _synthSlider(
                              widget.arabic ? 'انزلاق التردد' : 'Freq Slide',
                              '${_slideHz.round()} Hz',
                              _slideHz,
                              -1200,
                              1200,
                              (v) => setState(() => _slideHz = v),
                              text,
                              muted),
                          _synthSlider(
                              widget.arabic ? 'المدة (ms)' : 'Duration',
                              '$_durationMs ms',
                              _durationMs.toDouble(),
                              80,
                              800,
                              (v) => setState(() => _durationMs = v.round()),
                              text,
                              muted),
                          _synthSlider(
                              'Attack / Release',
                              '${_attack.toStringAsFixed(2)} / ${_release.toStringAsFixed(2)}',
                              _release,
                              0.05,
                              0.6,
                              (v) => setState(() => _release = v),
                              text,
                              muted),
                        ],
                      ),
                    ),
                  ),
                ),
                // Center: Oscilloscope Waveform + ADSR Visualizer
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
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
                                    ? 'عارض الموجة الصوتية ومغلف ADSR الحي'
                                    : 'Live Oscilloscope & ADSR Envelope',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '22.05 kHz • 16-bit PCM • ${(wavBytes.length / 1024).toStringAsFixed(1)} KB',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                color: Color(0xFF38BDF8),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0F1A),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: CustomPaint(
                              painter: _WaveformOscilloscopePainter(
                                samples: samples,
                                attack: _attack,
                                decay: _decay,
                                sustain: _sustain,
                                release: _release,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _legendDot(
                                widget.arabic ? 'الموجة الصوتية' : 'PCM Wave',
                                const Color(0xFF38BDF8),
                                muted),
                            _legendDot(
                                widget.arabic ? 'مغلف ADSR' : 'ADSR Envelope',
                                const Color(0xFFA78BFA),
                                muted),
                            Text(
                              'Samples: ${samples.length}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  color: muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Right: Generated quds:audio code
                Expanded(
                  flex: 3,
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
                        Text(
                          widget.arabic
                              ? 'كود quds:audio المولّد'
                              : 'Generated quds:audio Code',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.24),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                code,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  height: 1.45,
                                  color: Color(0xFFC4B5FD),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(String label, Color color, Color muted) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11, color: muted)),
      ],
    );
  }

  Widget _synthSlider(
    String label,
    String val,
    double cur,
    double min,
    double max,
    ValueChanged<double> onChanged,
    Color text,
    Color muted,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: TextStyle(color: text, fontSize: 11)),
            ),
            Text(val,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                    fontFamily: 'monospace', fontSize: 10.5, color: muted)),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
          ),
          child: Slider(
            value: cur.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _WaveformOscilloscopePainter extends CustomPainter {
  const _WaveformOscilloscopePainter({
    required this.samples,
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
  });

  final Float32List samples;
  final double attack;
  final double decay;
  final double sustain;
  final double release;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    // Grid lines
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);
    canvas.drawLine(Offset(0, size.height * 0.25),
        Offset(size.width, size.height * 0.25), gridPaint);
    canvas.drawLine(Offset(0, size.height * 0.75),
        Offset(size.width, size.height * 0.75), gridPaint);

    // Waveform path
    if (samples.isNotEmpty) {
      final path = Path();
      final stride = math.max(1, samples.length ~/ 260);
      var first = true;
      for (var i = 0; i < samples.length; i += stride) {
        final x = (i / samples.length) * size.width;
        final y = midY - samples[i] * (size.height * 0.42);
        if (first) {
          path.moveTo(x, y);
          first = false;
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // ADSR Envelope Overlay
    final aX = attack.clamp(0.01, 0.4) * size.width;
    final dX = (attack + decay).clamp(0.05, 0.85) * size.width;
    final rX = (1.0 - release.clamp(0.05, 0.6)).clamp(0.1, 0.98) * size.width;
    final topY = size.height * 0.08;
    final susY = midY - sustain * (size.height * 0.42);
    final adsrPath = Path()
      ..moveTo(0, midY)
      ..lineTo(aX, topY)
      ..lineTo(dX, susY)
      ..lineTo(math.max(dX, rX), susY)
      ..lineTo(size.width, midY);

    canvas.drawPath(
      adsrPath,
      Paint()
        ..color = const Color(0xFFA78BFA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformOscilloscopePainter oldDelegate) =>
      true;
}
