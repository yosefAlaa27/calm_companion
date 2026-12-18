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
