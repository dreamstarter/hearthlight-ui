---
name: git-ci-curseforge-release
description: Use when setting up or operating the Git workflow, GitHub Actions CI, .pkgmeta packaging, or automated CurseForge deployments with BigWigsMods/packager.
---

# Git, CI/CD & Automated CurseForge Releases

## 1. Branching & Commits
- Keep `main` always green and releasable; develop on `feat/<scope>`, `fix/<scope>`, `ci/<scope>`, or `docs/<scope>`.
- Use Conventional Commits (`feat:`, `fix:`, `chore:`, `ci:`, `docs:`, `test:`) so `BigWigsMods/packager` generates clean changelogs automatically.

## 2. Pre-PR & CI Gate
Every PR and push to `main` must pass:
1. `luacheck HearthlightUI --no-color -q` (0 warnings / 0 errors)
2. `python .tools/guardrails.py` (Lua 5.1 compile, 200-local/60-upvalue limits, TOC integrity, deprecated API & raw combat-queue check)
3. `python .tools/tests/test_guardrails.py`
4. `busted --lua=lua --output=plainTerminal tests` (`leafo/gh-actions-lua@v10` exposes `lua`, not `lua5.1`)
5. `BigWigsMods/packager@v2` dry-run (`with: args: -d -e`) with `.pkgmeta` `move-folders: HearthlightUI/HearthlightUI: HearthlightUI`, followed by zip archive verification confirming required files (`HearthlightUI.toc`, `Bindings.xml`, `LICENSE`) and zero dev/CI/script files leaked.

## 3. Release Tagging Convention
- **Alpha:** `v1.0.0-alpha.1` (auto-tagged Alpha on CurseForge)
- **Beta:** `v1.0.0-beta.1` (auto-tagged Beta on CurseForge)
- **Release:** `v1.0.0` (auto-tagged Release on CurseForge + GitHub Release)

## 4. CurseForge Setup Checklist
1. In `HearthlightUI/HearthlightUI.toc`, include:
   ```toc
   ## Interface: 16001
   ## Version: @project-version@
   ## X-Category: Interface Enhancements
   ## X-License: MIT
   ## X-Website: https://github.com/dreamstarter/hearthlight-ui
   ## X-Curse-Project-ID: <YOUR_PROJECT_ID>
   ```
2. Keep a root `LICENSE` file unignored in `.pkgmeta` so `BigWigsMods/packager@v2` bundles `HearthlightUI/LICENSE` into release zips.
3. Add `CF_API_KEY` in GitHub Repo **Settings → Secrets and variables → Actions**.
4. Set `enable-nolib-creation: no` in `.pkgmeta` (zero external libraries).
5. **First-upload check:** Verify on CurseForge how *WoW: Forever* `1.60.1` (`16001`) maps to CurseForge's game-version taxonomy during the first `-alpha.1` upload, and adjust packager/TOC metadata if CurseForge requires a specific flavor tag.

## 5. Templates
Read [ci-templates.md](./references/ci-templates.md) only when creating or updating `.pkgmeta`, `.github/workflows/ci.yml`, or `.github/workflows/release.yml`.
