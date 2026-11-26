# Documentation map

## Start here

| Document | What it answers |
|---|---|
| [architecture.md](architecture.md) | What the components are, the engine ABI facts, how the build avoids redistributing Epic's headers |
| [building.md](building.md) | Reproducible steps and what each one printed on 2026-11-26 |
| [installation.md](installation.md) | What the tools do to your game (nothing to the install) and what is optional |
| [compatibility.md](compatibility.md) | Exactly what was tested, and what was not |
| [limitations.md](limitations.md) | The honest list of gaps |
| [legal.md](legal.md) and [../THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md) | Rights, provenance, third-party terms |

## Engineering record

| Document | Content |
|---|---|
| [DECISIONS.md](DECISIONS.md) | 77 architecture decision records with context, decision, consequences, dates |
| [STATUS.md](STATUS.md) | Chronological, label-by-label state of every milestone (VERIFIED / LIKELY / UNKNOWN / BLOCKED) |
| [ROADMAP.md](ROADMAP.md) | Milestones and what each one concluded |
| [audits/](audits) | Renderer results, HD texture support audit, graphics feasibility |
| [research/](research) | Design notes and research per feature, including engine/tool research with sources |
| [architecture/](architecture) | Channelling and circles rules |
| [../experiments/](../experiments) | Per-milestone harness scripts and `RESULTS.md` files with the measurements |

## Reading the engineering record

The record was written while the project was private and contains references to material that is **not
published** here, on purpose:

* `docs/HANDOFF.md`, `docs/reviews/*_OWNER_REVIEW.md` and `AGENTS.md`: internal continuation notes and the
  maintainer's play-test checklists.
* `integrations/assetpipeline/`: text deliveries from the maintainer's separate, private AssetPipeline project
  (strand sets, VFX flipbooks); their licensing review is open ([limitations.md](limitations.md)).
* "gallery wot-m4.x" and `<cache>` paths: screenshot galleries and caches that live outside the repository
  (game captures are not published, see [legal.md](legal.md)).
* `docs/audits/installation-inventory.*`, `gameplay-architecture.md`, `shadar-logoth-feasibility.md`: inventories
  derived from the game's content; left out as a precaution.

Paths like `<cache>`, `<game-dir>` and `<repo>` replace the maintainer's machine-specific locations. Wording such
as "the owner" refers to the project maintainer. Measurements are from one machine
([compatibility.md](compatibility.md)).
