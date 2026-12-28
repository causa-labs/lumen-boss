# Contributing

Thanks for helping. English or Spanish are both fine.

1. Fork the repository and create a short branch: `fix/...`, `exp/...`, `docs/...` or `limpieza/...` (cleanup).
2. Make the change and run `cd movil && flutter test`.
3. Open a pull request with a title in English (`Short name · description`). Tests run on every PR.
4. A maintainer reviews it before it is merged. Merging does not build or publish anything.

**Test app.** `flutter run` or a debug build installs "Lumen Boss Dev" (`com.causalabs.lumenboss.dev`) next to the real app. It does not update itself.

**Never commit** signing keys, passwords, tokens or personal data. Drone data goes in `tools/drones.mjs` with its source; then run `node tools/drones.mjs`.

---

**Español.** Haz un fork y una rama corta, corre `flutter test`, abre un PR con título en inglés. Alguien que mantiene el proyecto lo revisa antes de unirlo. Las compilaciones de prueba se instalan como «Lumen Boss Dev», junto a la app real. Nunca subas llaves, contraseñas ni datos personales.
