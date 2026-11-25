import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

void playHabitChime() {
  try {
    final ctx = web.AudioContext();
    final osc = ctx.createOscillator();
    final gain = ctx.createGain();

    osc.type = 'sine';
    osc.frequency.setValueAtTime(528.0, ctx.currentTime); // Solfeggio 528Hz transformation/peace tone

    gain.gain.setValueAtTime(0.18, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.55);

    osc.connect(gain);
    gain.connect(ctx.destination);

    osc.start();
    osc.stop(ctx.currentTime + 0.55);
  } catch (_) {
    SystemSound.play(SystemSoundType.click);
  }
}

void playCelebrationChime() {
  try {
    final ctx = web.AudioContext();
    final notes = [523.25, 659.25, 783.99, 1046.50]; // C5, E5, G5, C6 chord arpeggio
    
    for (int i = 0; i < notes.length; i++) {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      final startTime = ctx.currentTime + (i * 0.12);
      final stopTime = startTime + 0.5;

      osc.type = 'triangle';
      osc.frequency.setValueAtTime(notes[i], startTime);

      gain.gain.setValueAtTime(0.15, startTime);
      gain.gain.exponentialRampToValueAtTime(0.001, stopTime);

      osc.connect(gain);
      gain.connect(ctx.destination);

      osc.start(startTime);
      osc.stop(stopTime);
    }
  } catch (_) {
    SystemSound.play(SystemSoundType.click);
  }
}
