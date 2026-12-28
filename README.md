# Lumen Boss

Point your phone at the scene and it tells you which ND filter to put on your DJI drone. Free, no ads, no account. By Estudio Aéreo Labs (CAUSA LABS).

**[Download and how to use it](https://lumen-boss.pages.dev)** · [Español](README.es.md)

- Reads shutter, ISO and aperture from the phone's camera, a photo, or a drone's `.SRT`.
- Knows 32 DJI drones, their cameras and frame rates.
- English, Spanish and Portuguese. Android 7 or newer.
- Collects no data. See [Privacy](https://lumen-boss.pages.dev/#privacy).

It does not connect to the drone, and it is not affiliated with DJI.

## Build

Needs Flutter and JDK 17. Set your JDK path in `movil/android/gradle.properties` if it differs.

```sh
cd movil
flutter test
flutter build apk --release --target-platform android-arm,android-arm64,android-x64
```

Without `movil/android/key.properties` the APK is signed with the debug key. If you distribute your own version, change the application ID, the update address (`Actualizador.kt`), the name and the icon.

`flutter run` and debug builds install a separate test app, "Lumen Boss Dev". See [CONTRIBUTING.md](CONTRIBUTING.md) and [CHANGELOG.md](CHANGELOG.md).

## Layout

| Folder | What |
| --- | --- |
| `movil/` | The app: Flutter screen, CameraX bridge in Kotlin. The math is in `lib/nd.dart`. |
| `web/` | The website. |
| `tools/` | Drone list (`drones.mjs`), icons, signing key, publishing. |

Code comments and identifiers are in Spanish. **Add a language:** copy `movil/idiomas/en.json`, translate it and add it to `idiomas` in `movil/lib/textos.dart`.

## License

[MIT](LICENSE). The name, icon and fonts are not included.
