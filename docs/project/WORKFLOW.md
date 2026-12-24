# Hearthlight UI — Engineering & Release Workflow

This document defines the Git, testing, CI/CD, CurseForge deployment, and token-efficient AI workflow for **Hearthlight UI**.

---

## 1. Repository & Local Dev Layout

Keep addon runtime code isolated inside `HearthlightUI/` at the repository root so tooling, docs, tests, and agent configs stay cleanly separated:

```text
hearthlight-ui/
├── HearthlightUI/          # Addon runtime folder (the ONLY folder shipped to CurseForge)
├── tests/                  # Headless Lua 5.1 Busted unit tests & WoW API mocks
├── docs/project/           # Blueprint, API probe results, and this workflow guide
├── docs/curseforge/        # CurseForge listing copy, categories, and submission notes
├── .github/workflows/      # ci.yml (PRs/main) and release.yml (tag -> CurseForge)
├── .agents/                # Project plugin, subagents, and on-demand skills
├── .luacheckrc             # Lua 5.1 + WoW 1.60.1 global lint rules
├── .pkgmeta                # BigWigsMods/packager packaging, changelog & ignore rules
├── LICENSE                 # MIT license (bundled into HearthlightUI/LICENSE in zips)
├── CHANGELOG.md            # Release changelog read by BigWigsMods/packager
├── README.md               # Public GitHub & CurseForge overview
└── AGENTS.md               # Ultra-compact always-on workspace invariants
```

### Local WoW Testing via Directory Junction (Windows)
Link `HearthlightUI/` directly into your *WoW: Forever* `AddOns` folder so edits are live on `/reload` without copying files:

```powershell
New-Item -ItemType Junction `
  -Path "C:\Path\To\WoWForever\Interface\AddOns\HearthlightUI" `
  -Target "f:\Development\hearthlight ui\HearthlightUI"
```

---

## 2. End-to-End Pipeline

```mermaid
flowchart LR
    B["Feature Branch"] --> I["Implement Module"]
    I --> T["Luacheck + Busted"]
    T --> R["Combat/Taint Review"]
    R --> G["In-Game Smoke (/reload)"]
    G --> PR["Pull Request & GitHub CI"]
    PR --> M["Merge to main"]
    M --> Tag["Push SemVer Tag (v*)"]
    Tag --> CF["BigWigs Packager -> GitHub Release + CurseForge"]
```

---

## 3. Git & Branching Strategy

* **`main`:** Always green, linted, tested, and packager-verified.
* **Short-lived branches:** `feat/<topic>`, `fix/<topic>`, `ci/<topic>`, `docs/<topic>`.
* **Conventional Commits:** Prefix messages with `feat:`, `fix:`, `chore:`, `ci:`, `docs:`, or `test:` so `BigWigsMods/packager` auto-generates clean release changelogs.
* **Release Tags:**
  * `vX.Y.Z-alpha.N` → CurseForge **Alpha**
  * `vX.Y.Z-beta.N` → CurseForge **Beta**
  * `vX.Y.Z` → CurseForge **Release** + GitHub Release

---

## 4. Testing & Quality Gates

| Tier | Tool / Command | Scope | When Run |
| :--- | :--- | :--- | :--- |
| **1. Static & TOC** | `luacheck HearthlightUI --no-color -q` + TOC path check | Lua 5.1 syntax, global leaks, missing/stale `.toc` entries | Every edit & CI |
| **2. Headless Unit** | `busted --lua=lua tests` | Pure logic across `29` spec files (`177` checks) | Every PR & CI |
| **3. In-Game Torture** | `/hl probe`, `/hl test ...`, `/console taintLog 1` | Combat/mount lockdown, stance paging, `IsIndoors()`, Polestar/Questie overlap | Pre-release & milestone gates |

Run the repository guardrails with:

```powershell
python .tools/guardrails.py
```

The guardrails compile every runtime Lua file with Lua 5.1, enforce the 200-local/60-upvalue limits, verify TOC entries, block known deprecated globals, and reject raw `PLAYER_REGEN_ENABLED` registration.

Run one spec with:

```powershell
busted --lua=lua --output=plainTerminal tests/fader_spec.lua
```

Run the guardrail tests with:

```powershell
python .tools/tests/test_guardrails.py
```

---

## 5. CI/CD & Automated CurseForge Deployment

1. **Pull Requests & `main` Pushes (`.github/workflows/ci.yml`):**
   * Installs Lua 5.1, `luacheck`, and `busted`.
   * Runs `luacheck`, repository guardrails/TOC integrity, guardrail unit tests, and `busted` unit tests.
   * Runs `BigWigsMods/packager@v2` in dry-run mode (`with: args: -d -e`) and verifies `.release/HearthlightUI-*-forever.zip` contains `HearthlightUI/HearthlightUI.toc`, `HearthlightUI/Bindings.xml`, and `HearthlightUI/LICENSE` with no nested folder or leaked dev/script files.
   * Check CI runs from CLI with `gh run list --repo dreamstarter/hearthlight-ui --limit 5` and `gh run watch <run_id> --repo dreamstarter/hearthlight-ui --exit-status`.
2. **Tag Releases (`.github/workflows/release.yml`):**
   * Re-runs the CI gate job first; validates `CF_API_KEY` is configured (manual `workflow_dispatch` defaults to `dry_run: true` → `-d -e`), then executes `BigWigsMods/packager@v2` (`with: args: -e`) with `CF_API_KEY` and `GITHUB_TOKEN`.
   * Publishes the zipped addon to **CurseForge** and creates a matching **GitHub Release** with auto-generated notes.
3. **One-Time CurseForge Setup:**
   * Keep `## X-Curse-Project-ID: 1901116`, `## X-Category: Interface Enhancements`, `## X-License: MIT`, `## X-Website: https://github.com/dreamstarter/hearthlight-ui`, and `## Version: @project-version@` in `HearthlightUI/HearthlightUI.toc`.
   * Keep root `LICENSE` unignored in `.pkgmeta` so `BigWigsMods/packager` bundles `HearthlightUI/LICENSE` in release zips.
   * Add `CF_API_KEY` under GitHub **Settings → Secrets and variables → Actions**.
   * Keep `CHANGELOG.md` updated before tagging; `.pkgmeta` declares `manual-changelog` and excludes `README.md`/`CHANGELOG.md` from the shipped addon zip.
   * Verify on the first `-alpha.1` upload how CurseForge maps `## Interface: 16001` (*WoW: Forever* `1.60.1`).

---

## 6. Agent & Skill Dispatch

| Task | Subagent | Skill(s) Loaded on Demand | Recommended Model |
| :--- | :--- | :--- | :--- |
| Build/refactor Lua modules | `lua-addon-engineer` | `wow-lua-module`, `wow-1601-api-probe` | Default (`inherit`) for complex logic; `flash` for simple edits |
| Combat, taint & Lua 5.1 audit | `combat-taint-reviewer` | *(none needed)* | Default (`inherit`) |
| Lint, Busted tests & CI/CurseForge | `release-cicd-engineer` | `wow-test-and-lint`, `git-ci-curseforge-release` | `flash` / `flash_lite` |
| Quick file search / summary | `research` | *(none)* | `flash_lite` |

---

## 7. Token-Efficiency Playbook

1. **Keep `AGENTS.md` tiny:** Only permanent invariants live in root `AGENTS.md`; procedures live in on-demand skills and `references/`.
2. **Record `/hl probe` once:** Save confirmed `1.60.1` API findings to `docs/project/API_PROBE_RESULTS.md` so agents read a 20-line table instead of re-discovering APIs.
3. **Targeted reads only:** Search with `rg -n` first, then read only the needed line range.
4. **Filter tool output:** Use `-q` / `--no-color` / failure-only flags on `luacheck`, `busted`, and packager logs.
5. **Right-size subagent models:** Route mechanical lint, test, CI, and file lookups to `flash` or `flash_lite`; reserve higher-tier models for `ThemeEngine`, `UnitFrames`, and combat-lockdown design.
6. **Batch work per module:** Implement → lint/test → audit in one tight loop instead of piecemeal multi-turn edits.
