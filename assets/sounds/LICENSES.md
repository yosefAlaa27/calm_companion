# Nature Sounds Licenses (`assets/sounds/`)

All 9 Focus ambient sounds (8 CC0 natural tracks + 1 original seamless Clock Ticking loop) are **bundled locally in `assets/sounds/`** for instant **100% offline** playback (zero Firebase Storage or runtime network downloads).

Every natural track is verified **Creative Commons 0 (CC0 1.0 / Public Domain)** from Freesound.org; `nature_clock_tick.wav` is synthesized programmatically by `tools/gen_clock_tick_sound.dart`.

| Sound ID | Label (EN / AR) | Bundled Local Asset | Source | License |
|---|---|---|---|---|
| `rain` | Rain / مطر | `assets/sounds/nature_rain.mp3` | [RainLoop.wav by plyboard9](https://freesound.org/people/plyboard9/sounds/531871/) | CC0 1.0 |
| `fire` | Fire / نار هادئة | `assets/sounds/nature_fire.mp3` | [Fire crackling in fireplace by Davor](https://freesound.org/people/Davor/sounds/382616/) | CC0 1.0 |
| `forest` | Forest / غابة | `assets/sounds/nature_forest.mp3` | [Ambiance_Wind_Forest_Trees_Loop_01.wav by Nox_Sound](https://freesound.org/people/Nox_Sound/sounds/530908/) | CC0 1.0 |
| `waves` | Ocean Waves / أمواج البحر | `assets/sounds/nature_waves.mp3` | [Gentle Ocean Waves Loop by kkenny101](https://freesound.org/people/kkenny101/sounds/852826/) | CC0 1.0 |
| `wind` | Wind / رياح | `assets/sounds/nature_wind.mp3` | [Looping Wind & Noise by kkenny101](https://freesound.org/people/kkenny101/sounds/852845/) | CC0 1.0 |
| `thunder` | Thunder / رعد | `assets/sounds/nature_thunder.mp3` | [thunder and gentle rain_01.flac by wwstudioswastaken](https://freesound.org/people/wwstudioswastaken/sounds/641055/) | CC0 1.0 |
| `night` | Night / سكون الليل | `assets/sounds/nature_night.mp3` | [Dusk Ambience (cicadas & crickets) by serøutōnin--deprivəd](https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/882905/) | CC0 1.0 |
| `birds` | Birds / عصافير الصباح | `assets/sounds/nature_birds.mp3` | [Forest Birds & Dawn Ambience by BayTsai](https://freesound.org/people/BayTsai/sounds/860231/) | CC0 1.0 |
| `clock_tick` | Clock Ticking / تكتكة ساعة | `assets/sounds/nature_clock_tick.wav` | Synthesized by `tools/gen_clock_tick_sound.dart` (2.0 s seamless 60 BPM loop) | Mizan 360 Original |

---

# Wake-Up Alarm Sounds (`android/app/src/main/res/raw/`)

All standalone wake-up alarm sounds are **100% original audio synthesized programmatically** by `tools/gen_alarm_sounds.dart` (16-bit mono PCM WAV, 22,050 Hz, 2–4 s seamless loops with 5 ms edge fades, normalized to -1 dBFS with soft clipping). No third-party or existing app audio is copied. Licensing belongs to the Mizan 360 project (original work).

| Resource Name | Category | Description | Generator |
|---|---|---|---|
| `alarm_classic_beep.wav` | Intense | Four 80 ms beeps at 2000 Hz separated by 80 ms silence, then 400 ms silence | `tools/gen_alarm_sounds.dart` |
| `alarm_escalating.wav` | Intense | Accelerating beep triplets at 1500 / 2000 / 2500 Hz | `tools/gen_alarm_sounds.dart` |
| `alarm_siren.wav` | Intense | 600–1400 Hz sine sweep with 2nd & 3rd harmonics (1.2 s cycle) | `tools/gen_alarm_sounds.dart` |
| `alarm_buzzer.wav` | Intense | Harsh 220 Hz square wave + odd harmonics, 0.5 s on / 0.2 s off | `tools/gen_alarm_sounds.dart` |
| `alarm_bell.wav` | Intense | Mechanical FM bell with partials near 1200 / 1850 / 2600 Hz | `tools/gen_alarm_sounds.dart` |
| `alarm_rapid_pulse.wav` | Intense | 3000 Hz tone gated at 12 Hz | `tools/gen_alarm_sounds.dart` |
| `alarm_two_tone.wav` | Intense | Alternating 880 Hz / 1175 Hz (0.3 s each) with slight distortion | `tools/gen_alarm_sounds.dart` |
| `soft_chimes.wav` | Gentle | Ascending sine chime notes with exponential decay | `tools/gen_alarm_sounds.dart` |
