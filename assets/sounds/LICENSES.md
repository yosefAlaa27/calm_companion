# Nature Sounds Licenses & Firebase Storage Hosting (`assets/sounds/LICENSES.md`)

Nature sounds are **NOT bundled in the APK**. They are hosted on Firebase Storage under `nature_sounds/` and downloaded on demand with local caching.

All 5 chosen sounds are **Creative Commons 0 (CC0 / Public Domain)** from Freesound.org (no CC-BY, no NC).

| Sound ID | Label (EN / AR) | Firebase Storage Path | Freesound.org CC0 Source | License |
|---|---|---|---|---|
| `rain` | Rain / مطر | `nature_sounds/rain.mp3` | [Soft rain in the city at night ambience by mihnelis](https://freesound.org/people/mihnelis/sounds/868297/) (alt: [Rain Loop by hargissssound](https://freesound.org/people/hargissssound/sounds/316920/)) | CC0 1.0 |
| `fire` | Fire / نار هادئة | `nature_sounds/fire.mp3` | [Fire crackling in fireplace by Davor](https://freesound.org/people/Davor/sounds/546246/) (alt: [Crackling Fire by samarobryn](https://freesound.org/people/samarobryn/)) | CC0 1.0 |
| `forest` | Forest / غابة | `nature_sounds/forest.mp3` | [Ambiance_Wind_Forest_Calm_Loop_Stereo by Nox_Sound](https://freesound.org/people/Nox_Sound/) (alt: [Forest_Birds (loop) 02 by VKProduktion](https://freesound.org/people/VKProduktion/)) | CC0 1.0 |
| `waves` | Waves / أمواج البحر | `nature_sounds/waves.mp3` | [Gentle Waves - Quiet Beach by amholma](https://freesound.org/people/amholma/) (alt: [Ocean Waves by Noted451](https://freesound.org/people/Noted451/)) | CC0 1.0 |
| `wind` | Wind / رياح | `nature_sounds/wind.mp3` | [Ambiance_Wind_Calm_Loop by Nox_Sound](https://freesound.org/people/Nox_Sound/) | CC0 1.0 |

> **Upload Instructions:** Convert each downloaded CC0 track to a seamless calm MP3 (128 kbps) and upload to your Firebase Storage bucket under `nature_sounds/{id}.mp3` with public read rules (`allow read: if true;` on `nature_sounds/{file}`).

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

