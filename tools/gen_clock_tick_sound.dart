import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Generates a warm, realistic, sample-exact 2.0-second mechanical clock
/// tick-tock loop (`assets/sounds/nature_clock_tick.wav`) for Mizan 360's
/// offline Focus Timer ambient sounds.
///
/// Format: 16-bit mono PCM WAV, 22,050 Hz, 2.000 s (44,100 samples, ~88 KB).
/// Original synthesized audio (Mizan 360 project license, 100% offline).
void main() {
  const sampleRate = 22050;
  const durationSec = 2.0; // 1.0s "tick" + 1.0s "tock" = 60 BPM exact loop
  final totalSamples = (sampleRate * durationSec).round();
  final buffer = Float64List(totalSamples);

  final rng = math.Random(3602026);

  void addClick({
    required double startSec,
    required double f1,
    required double f2,
    required double f3,
    required double amp,
    required double decaySec,
    required double noiseAmp,
  }) {
    final startIdx = (startSec * sampleRate).round();
    final lenSamples = (0.09 * sampleRate).round();
    for (int i = 0; i < lenSamples; i++) {
      final idx = (startIdx + i) % totalSamples;
      final t = i / sampleRate;
      // Fast 0.8 ms attack to avoid digital clipping while keeping crisp mechanical snap
      final attack = t < 0.0008 ? (t / 0.0008) : 1.0;
      final envMain = attack * math.exp(-t / decaySec);
      final envFast = attack * math.exp(-t / (decaySec * 0.35));

      final body = 0.55 * math.sin(2 * math.pi * f1 * t) * envMain +
          0.32 * math.sin(2 * math.pi * f2 * t) * envFast +
          0.18 * math.sin(2 * math.pi * f3 * t) * math.exp(-t / (decaySec * 0.22));

      // Subtle mechanical escapement impulse noise
      final noise = (rng.nextDouble() * 2.0 - 1.0) *
          noiseAmp *
          attack *
          math.exp(-t / 0.0045);

      buffer[idx] += amp * (body + noise);
    }
  }

  // "Tick" at t = 0.05 s (primary pallet impact + tiny secondary mechanical echo)
  addClick(
    startSec: 0.050,
    f1: 1320.0,
    f2: 2740.0,
    f3: 4480.0,
    amp: 0.85,
    decaySec: 0.011,
    noiseAmp: 0.32,
  );
  addClick(
    startSec: 0.064,
    f1: 1850.0,
    f2: 3320.0,
    f3: 5100.0,
    amp: 0.22,
    decaySec: 0.006,
    noiseAmp: 0.14,
  );

  // "Tock" at t = 1.05 s (slightly warmer/lower wooden cavity tone)
  addClick(
    startSec: 1.050,
    f1: 1040.0,
    f2: 2210.0,
    f3: 3720.0,
    amp: 0.78,
    decaySec: 0.013,
    noiseAmp: 0.28,
  );
  addClick(
    startSec: 1.066,
    f1: 1520.0,
    f2: 2890.0,
    f3: 4300.0,
    amp: 0.18,
    decaySec: 0.007,
    noiseAmp: 0.12,
  );

  // Normalize peak to -4 dBFS (~0.63) for comfortable, crisp study volume
  double peak = 0.0;
  for (final s in buffer) {
    final a = s.abs();
    if (a > peak) peak = a;
  }
  final gain = peak > 0 ? (0.63 / peak) : 1.0;

  final pcm = Int16List(totalSamples);
  for (int i = 0; i < totalSamples; i++) {
    final v = (buffer[i] * gain).clamp(-1.0, 1.0);
    pcm[i] = (v * 32767.0).round();
  }

  final outFile = File('assets/sounds/nature_clock_tick.wav');
  outFile.parent.createSync(recursive: true);
  outFile.writeAsBytesSync(_encodeWav(pcm, sampleRate));
  stdout.writeln(
    'Generated ${outFile.path} (${outFile.lengthSync()} bytes, ${durationSec}s @ ${sampleRate}Hz)',
  );
}

Uint8List _encodeWav(Int16List samples, int sampleRate) {
  final dataBytes = samples.length * 2;
  final bytes = ByteData(44 + dataBytes);

  void writeAscii(int offset, String s) {
    for (int i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataBytes, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little); // PCM fmt chunk size
  bytes.setUint16(20, 1, Endian.little); // PCM format
  bytes.setUint16(22, 1, Endian.little); // Mono
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
  bytes.setUint16(32, 2, Endian.little); // BlockAlign
  bytes.setUint16(34, 16, Endian.little); // BitsPerSample
  writeAscii(36, 'data');
  bytes.setUint32(40, dataBytes, Endian.little);

  int offset = 44;
  for (int i = 0; i < samples.length; i++) {
    bytes.setInt16(offset, samples[i], Endian.little);
    offset += 2;
  }
  return bytes.buffer.asUint8List();
}
