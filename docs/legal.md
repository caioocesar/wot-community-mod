# Legal considerations

**This is not legal advice.** It records the working assumptions this project follows and what it does about
them. If you are a rights holder and want something changed or removed, open an issue or contact the maintainer
through the GitHub profile; requests will be handled promptly.

## Status

* This is an **unofficial** fan project. It is not authorised, licensed or endorsed by any rights holder and must
  never be described as official.
* Two separate sets of rights are involved:
  1. **The game**, *The Wheel of Time* (Legend Entertainment, published by GT Interactive, 1999): its code, maps,
     textures, sounds, music, movies and scripts are copyrighted. The current rights holder and the terms of the GOG
     edition are discussed in [research/engine-and-tools.md](research/engine-and-tools.md).
  2. **The setting**: names, places and terms from Robert Jordan's book series (saidin, saidar, Shadar Logoth,
     Mashadar, Balefire and so on). Lore-consistent fan mechanics grant no right to that intellectual property.

## What this repository contains, and what it does not

| Contains | Does not contain |
|---|---|
| Original code (UnrealScript subclasses, Python tools, native helpers, tests) and documentation | Game executables, libraries, packages (`.u .wot .utx .uax .usa ...`), maps, textures, sounds, music, movies, localisation files |
| A fork of an open-source renderer under the zlib licence, with every alteration marked | Extracted or exported game assets, recovered or exported game script, reverse-engineering databases |
| Identifiers, offsets and sizes measured for interoperability, described in our own words | Epic's Unreal 226 headers (they are copied at build time from the user's own clone and never redistributed) |
| Procedural generators for the mod's own HUD and effect textures | AI-generated or AI-retextured art, third-party model weights, scanned materials |
| | Screenshots or captures of the game |

Enforcement: `.gitignore`, the pre-commit hook and CI both run `wotaudit.repoguard`, which rejects Unreal package
magic, PE binaries, forbidden extensions, oversized files and UnrealScript lacking the `// Original work` header.

## How the original work is kept original

* Tools read game data **locally** and reduce embedded script to identifiers (class, function and variable
  names). Recovered script text is not committed, not published and was not pasted into external AI services
  (ADR-002, `wotaudit.scriptscan`).
* Before publication, all 103 UnrealScript files were compared locally against the 1,361 script buffers embedded in
  the game's 20 packages using 24-token shingles. Result: 65 matching shingles in 6 files, all 24 to 37 tokens long
  and idiomatic (iterating the pawn list, the signature of a `Killed` override, setting `DrawColor`). Only counts
  and our own files' positions were inspected. This supports, but does not prove, that no game code was copied.
* The mod is built by **subclassing** game classes; it references the game's identifiers (as every Unreal 1 mod
  must) but does not contain its code.

## Distribution model

Unreal 1 mods have traditionally shipped as **new packages** (`.u`, `.utx`) that reference but do not contain the
original packages and are installed over a legitimate copy. This project follows that model: it ships only original
sources, never modified copies of original files and never the original executables. Binary patches to `WoT.exe`
or the game's DLLs are a higher-risk category, were rejected (ADR-011) and are out of scope.

## Open questions

* Whether the current rights holder has a published fan-content or modding policy: UNKNOWN.
* The GOG EULA's position on reverse engineering for interoperability, which varies by jurisdiction: UNKNOWN.
* Whether services used for the maintainer's retexturing experiments claim rights over inputs or outputs: UNKNOWN;
  that is one reason no such output is published.
* Use of the book series' terms in a fan project: UNKNOWN; they are used descriptively.

## Third-party code

See [../THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).
