// Generates 8 seamless looping wake-up alarm sounds (16-bit mono PCM WAV,
// 22050 Hz, 2-4 s loops, 5 ms edge fades, normalized to -1 dBFS with tanh
// soft clipping) into android/app/src/main/res/raw/.
//
// Run with: dart run tools/gen_alarm_sounds.dart
// 100% original programmatic synthesis (no copied audio).

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const int sampleRate = 22050;
const double twoPi = 2.0 * math.pi;
const double targetPeak = 0.89125; // -1.0 dBFS

void main() {
  final outDir = Directory('android/app/src/main/res/raw');
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }

  final generators = <String, List<double> Function()>{
    'alarm_classic_beep': genClassicBeep,
    'alarm_escalating': genEscalating,
    'alarm_siren': genSiren,
    'alarm_buzzer': genBuzzer,
    'alarm_bell': genBell,
    'alarm_rapid_pulse': genRapidPulse,
    'alarm_two_tone': genTwoTone,
    'soft_chimes': genSoftChimes,
  };

  int totalBytes = 0;
  for (final entry in generators.entries) {
    final samples = entry.value();
    final processed = _finalizeLoop(samples);
    final file = File('${outDir.path}/${entry.key}.wav');
    _writeWav16Mono(file, processed);
    final bytes = file.lengthSync();
    totalBytes += bytes;
    final dur = processed.length / sampleRate;
    stdout.writeln(
      'Wrote ${file.path} (${dur.toStringAsFixed(2)}s, ${(bytes / 1024).toStringAsFixed(1)} KB)',
    );
  }

  stdout.writeln(
    'Total generated size: ${(totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
  );
}

/// Applies tanh soft clipping, 5 ms edge fades for click-free looping, and
/// normalizes peak amplitude to -1 dBFS (~0.891).
List<double> _finalizeLoop(List<double> input, {double drive = 1.15}) {
  final n = input.length;
  final out = List<double>.filled(n, 0.0);

  double maxAbs = 0.0;
  for (int i = 0; i < n; i++) {
    final x = input[i] * drive;
    // Smooth tanh soft clipping
    final e2x = math.exp(2.0 * x.clamp(-10.0, 10.0));
    final clipped = (e2x - 1.0) / (e2x + 1.0);
    out[i] = clipped;
    final a = clipped.abs();
    if (a > maxAbs) maxAbs = a;
  }

  if (maxAbs > 1e-9) {
    final scale = targetPeak / maxAbs;
    for (int i = 0; i < n; i++) {
      out[i] *= scale;
    }
  }

  // 5 ms cosine fade-in and fade-out at loop boundaries
  final fadeSamples = (0.005 * sampleRate).round().clamp(1, n ~/ 4);
  for (int i = 0; i < fadeSamples; i++) {
    final w = 0.5 - 0.5 * math.cos(math.pi * i / fadeSamples);
    out[i] *= w;
    out[n - 1 - i] *= w;
  }

  return out;
}

void _writeWav16Mono(File file, List<double> samples) {
  final numSamples = samples.length;
  final dataSize = numSamples * 2;
  final fileSize = 36 + dataSize;

  final bytes = ByteData(44 + dataSize);
  void writeAscii(int offset, String s) {
    for (int i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bytes.setUint32(4, fileSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little); // PCM header size
  bytes.setUint16(20, 1, Endian.little); // PCM format
  bytes.setUint16(22, 1, Endian.little); // Mono
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
  bytes.setUint16(32, 2, Endian.little); // Block align
  bytes.setUint16(34, 16, Endian.little); // Bits per sample
  writeAscii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);

  int offset = 44;
  for (int i = 0; i < numSamples; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    final pcm = (clamped * 32767.0).round().clamp(-32768, 32767);
    bytes.setInt16(offset, pcm, Endian.little);
    offset += 2;
  }

  file.writeAsBytesSync(bytes.buffer.asUint8List());
}

double _beepEnvelope(int i, int len, {int edgeMs = 4}) {
  final edge = (edgeMs * sampleRate / 1000).round().clamp(1, len ~/ 3);
  if (i < edge) return 0.5 - 0.5 * math.cos(math.pi * i / edge);
  if (i >= len - edge) {
    return 0.5 - 0.5 * math.cos(math.pi * (len - 1 - i) / edge);
  }
  return 1.0;
}

/// 1. alarm_classic_beep:
/// Four 80 ms beeps at 2000 Hz separated by 80 ms silence, then 400 ms silence.
/// Two full cycles = 1.92s -> pad to exact 2.08s seamless loop (2 cycles * 1.04s).
List<double> genClassicBeep() {
  // Single cycle: 4 * (80ms on + 80ms off) - last 80ms + 400ms = 960ms.
  // Repeat 3 cycles = 2.88s.
  const double beepSec = 0.080;
  const double gapSec = 0.080;
  const double tailSec = 0.400;
  const double cycleSec = 4 * beepSec + 3 * gapSec + tailSec; // 0.96s
  const int cycles = 3;
  final totalSamples = (cycleSec * cycles * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  for (int c = 0; c < cycles; c++) {
    final cycleStart = c * cycleSec;
    for (int b = 0; b < 4; b++) {
      final startSec = cycleStart + b * (beepSec + gapSec);
      final s0 = (startSec * sampleRate).round();
      final len = (beepSec * sampleRate).round();
      for (int i = 0; i < len && s0 + i < totalSamples; i++) {
        final t = i / sampleRate;
        final env = _beepEnvelope(i, len, edgeMs: 3);
        // 2000 Hz fundamental + slight 4000 Hz harmonic for phone-speaker bite
        final sig = 0.85 * math.sin(twoPi * 2000.0 * t) +
            0.20 * math.sin(twoPi * 4000.0 * t);
        buf[s0 + i] = sig * env;
      }
    }
  }
  return buf;
}

/// 2. alarm_escalating:
/// Beep triplets at 1500 / 2000 / 2500 Hz, each repetition slightly faster.
List<double> genEscalating() {
  final freqs = [1500.0, 2000.0, 2500.0];
  // 5 triplets accelerating from 115ms to 65ms per tone
  final stepDurs = [0.115, 0.100, 0.088, 0.076, 0.065];
  final gapDurs = [0.070, 0.058, 0.048, 0.038, 0.030];
  final groupPauses = [0.220, 0.180, 0.140, 0.110, 0.240];

  double totalSec = 0.0;
  for (int r = 0; r < stepDurs.length; r++) {
    totalSec += 3 * stepDurs[r] + 2 * gapDurs[r] + groupPauses[r];
  }
  final totalSamples = (totalSec * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  double cursor = 0.0;
  for (int r = 0; r < stepDurs.length; r++) {
    final toneLen = (stepDurs[r] * sampleRate).round();
    final amp = 0.72 + 0.07 * r;
    for (int fIdx = 0; fIdx < freqs.length; fIdx++) {
      final s0 = (cursor * sampleRate).round();
      final freq = freqs[fIdx];
      for (int i = 0; i < toneLen && s0 + i < totalSamples; i++) {
        final t = i / sampleRate;
        final env = _beepEnvelope(i, toneLen, edgeMs: 3);
        final sig = 0.82 * math.sin(twoPi * freq * t) +
            0.22 * math.sin(twoPi * freq * 2.0 * t);
        buf[s0 + i] = sig * env * amp;
      }
      cursor += stepDurs[r];
      if (fIdx < freqs.length - 1) {
        cursor += gapDurs[r];
      }
    }
    cursor += groupPauses[r];
  }
  return buf;
}

/// 3. alarm_siren:
/// Sine sweep 600 to 1400 Hz and back every 1.2 s, with added 2nd and 3rd harmonics.
List<double> genSiren() {
  const double period = 1.2;
  const int cycles = 3; // 3.6s seamless loop
  final totalSamples = (period * cycles * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  double phase = 0.0;
  for (int i = 0; i < totalSamples; i++) {
    final t = i / sampleRate;
    final sweep = 0.5 - 0.5 * math.cos(twoPi * t / period); // 0 -> 1 -> 0
    final freq = 600.0 + 800.0 * sweep; // 600 Hz to 1400 Hz
    phase += twoPi * freq / sampleRate;
    final sig = 0.62 * math.sin(phase) +
        0.26 * math.sin(2.0 * phase) +
        0.16 * math.sin(3.0 * phase);
    buf[i] = sig;
  }
  return buf;
}

/// 4. alarm_buzzer:
/// Harsh square wave at 220 Hz plus odd harmonics, 0.5 s on / 0.2 s off.
List<double> genBuzzer() {
  const double onSec = 0.5;
  const double offSec = 0.2;
  const double cycleSec = onSec + offSec; // 0.7s
  const int cycles = 4; // 2.8s seamless loop
  final totalSamples = (cycleSec * cycles * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  final onSamples = (onSec * sampleRate).round();
  for (int c = 0; c < cycles; c++) {
    final s0 = (c * cycleSec * sampleRate).round();
    for (int i = 0; i < onSamples && s0 + i < totalSamples; i++) {
      final t = i / sampleRate;
      final env = _beepEnvelope(i, onSamples, edgeMs: 4);
      // Band-limited harsh square wave (odd harmonics 1..15 emphasizing 660-3300 Hz)
      double sig = 0.0;
      for (int h = 1; h <= 15; h += 2) {
        final boost = (h >= 3 && h <= 11) ? 1.35 : 0.9;
        sig += (boost / h) * math.sin(twoPi * 220.0 * h * t);
      }
      buf[s0 + i] = sig * env;
    }
  }
  return buf;
}

/// 5. alarm_bell:
/// Mechanical alarm-clock bell: FM synthesis with partials near 1200 / 1850 / 2600 Hz,
/// fast decay, struck rapidly and alternating.
List<double> genBell() {
  const double durSec = 2.4;
  final totalSamples = (durSec * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  // Rapid alternating clapper strikes (~15 Hz) with a brief pause every 0.8s
  const double strikeInterval = 0.064;
  final strikeLen = (0.095 * sampleRate).round();
  int strikeIdx = 0;
  for (double tStart = 0.0; tStart < durSec - 0.05; tStart += strikeInterval) {
    final phaseInBlock = tStart % 0.8;
    if (phaseInBlock > 0.64) {
      strikeIdx++;
      continue;
    }
    final s0 = (tStart * sampleRate).round();
    final alt = (strikeIdx % 2 == 0) ? 1.0 : 1.03;
    for (int i = 0; i < strikeLen && s0 + i < totalSamples; i++) {
      final t = i / sampleRate;
      final env = math.exp(-t * 36.0) * (1.0 - math.exp(-t * 900.0));
      final mod = 2.4 * math.exp(-t * 48.0) * math.sin(twoPi * 310.0 * t);
      final p1 = 0.48 * math.sin(twoPi * 1200.0 * alt * t + mod);
      final p2 = 0.34 * math.sin(twoPi * 1850.0 * alt * t + mod * 0.8);
      final p3 = 0.28 * math.sin(twoPi * 2600.0 * alt * t + mod * 0.6);
      buf[s0 + i] += (p1 + p2 + p3) * env;
    }
    strikeIdx++;
  }
  return buf;
}

/// 6. alarm_rapid_pulse:
/// 3000 Hz tone gated at 12 Hz.
List<double> genRapidPulse() {
  const double durSec = 2.5; // exact 30 pulses at 12 Hz
  final totalSamples = (durSec * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  for (int i = 0; i < totalSamples; i++) {
    final t = i / sampleRate;
    final gateWave = math.sin(twoPi * 12.0 * t);
    // Crisp smoothed gate (duty ~55%)
    final gate = (gateWave > -0.1)
        ? math.min(1.0, (gateWave + 0.1) * 5.0)
        : 0.0;
    final tone = 0.85 * math.sin(twoPi * 3000.0 * t) +
        0.18 * math.sin(twoPi * 1500.0 * t);
    buf[i] = tone * gate;
  }
  return buf;
}

/// 7. alarm_two_tone:
/// Alternating 880 Hz / 1175 Hz, 0.3 s each, with slight distortion.
List<double> genTwoTone() {
  const double segSec = 0.3;
  const int pairs = 4; // 2.4s seamless loop
  final totalSamples = (segSec * 2 * pairs * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  final segSamples = (segSec * sampleRate).round();
  for (int p = 0; p < pairs * 2; p++) {
    final freq = (p % 2 == 0) ? 880.0 : 1175.0;
    final s0 = (p * segSec * sampleRate).round();
    for (int i = 0; i < segSamples && s0 + i < totalSamples; i++) {
      final t = i / sampleRate;
      final env = _beepEnvelope(i, segSamples, edgeMs: 4);
      final raw = 0.78 * math.sin(twoPi * freq * t) +
          0.28 * math.sin(twoPi * freq * 2.0 * t) +
          0.14 * math.sin(twoPi * freq * 3.0 * t);
      buf[s0 + i] = raw * env * 1.25;
    }
  }
  return buf;
}

/// 8. soft_chimes (gentle):
/// Ascending sine notes with exponential decay.
List<double> genSoftChimes() {
  const double durSec = 3.6;
  final totalSamples = (durSec * sampleRate).round();
  final buf = List<double>.filled(totalSamples, 0.0);

  // Pentatonic ascending chime motif (C5, D5, E5, G5, A5, C6)
  const notes = [523.25, 587.33, 659.25, 783.99, 880.00, 1046.50];
  const starts = [0.05, 0.45, 0.85, 1.30, 1.75, 2.25];

  for (int nIdx = 0; nIdx < notes.length; nIdx++) {
    final freq = notes[nIdx];
    final s0 = (starts[nIdx] * sampleRate).round();
    final noteLen = (1.15 * sampleRate).round();
    for (int i = 0; i < noteLen && s0 + i < totalSamples; i++) {
      final t = i / sampleRate;
      final attack = 1.0 - math.exp(-t * 95.0);
      final decay = math.exp(-t * 3.4);
      final sig = 0.72 * math.sin(twoPi * freq * t) +
          0.20 * math.sin(twoPi * freq * 2.0 * t) * math.exp(-t * 6.0) +
          0.08 * math.sin(twoPi * freq * 3.0 * t) * math.exp(-t * 10.0);
      buf[s0 + i] += sig * attack * decay * 0.65;
    }
  }
  return buf;
}
