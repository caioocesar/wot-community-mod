# Contributing

Thanks for your interest. This is a technical, interoperability-focused fan project, so a few rules are
stricter than usual.

## The hard rule

**No proprietary game content in Git, in issues, in pull requests or in attachments.** That means no executables,
libraries, packages, maps, textures, sounds, music, movies, localisation files, extracted or exported assets,
recovered game script, screenshots or captures of the game, and no content derived from them (class dumps,
hash inventories of the install, decompilations). Identifiers, offsets, sizes and your own descriptions are fine.

Enable the local guard once per clone:

```powershell
git config core.hooksPath .githooks
```

CI runs the same guard and will fail a pull request that adds forbidden content. Do not bypass it with `--no-verify`.

## Provenance

* New code must be your own work or carry a compatible licence recorded in
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Do not paste code from the game, from leaked sources or from
  forums.
* New UnrealScript files must start with `// Original work` (the guard enforces it) and live under `mod/` or
  `experiments/packages/`.
* Do not send game files or script text to external AI services when working on this project.
* Third-party assets, model weights and AI-generated art need an explicit licence entry **before** they are added.

## Workflow

1. Open an issue before large changes.
2. `pip install -r requirements.txt` and `python -m unittest discover -s tests -t .` must pass.
3. New inspection or conversion tools get unit tests built on synthetic fixtures (`tests/pkgbuilder.py`), never on
   game data.
4. Conventional commit messages (`feat:`, `fix:`, `docs:`, `test:`, `chore:`), explicit file lists, no force-pushes.
5. Say what you verified and how. This project labels findings VERIFIED / LIKELY / UNKNOWN / BLOCKED, and an
   experiment is "successful" only after it ran and the result was observed. "Offline tested" means synthetic
   fixtures only.

## Useful contributions

* Test reports on hardware, Windows builds and game editions not listed in
  [docs/compatibility.md](docs/compatibility.md).
* LAN / internet multiplayer results.
* Fixes to the build scripts for other Visual Studio layouts.
* Documentation of engine ABI facts you measured yourself, with the method.

## Conduct

Be respectful and keep discussion on the technical subject. Rights holders' requests are taken seriously
([docs/legal.md](docs/legal.md)).
