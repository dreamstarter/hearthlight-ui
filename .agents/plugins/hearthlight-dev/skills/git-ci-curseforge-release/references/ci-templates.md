# CI/CD & Packager Templates

Load this reference only when authoring or updating `.pkgmeta` or `.github/workflows/`.

## `.pkgmeta`
```yaml
package-as: HearthlightUI
enable-nolib-creation: no

move-folders:
  HearthlightUI/HearthlightUI: HearthlightUI

ignore:
  - .agents
  - .github
  - .gitignore
  - .luacheckrc
  - .pkgmeta
  - .token-counter
  - AGENTS.md
  - docs
  - tests
```
> Note: If the repo root itself is not nested and `HearthlightUI/` is a subfolder inside the repo, `move-folders: HearthlightUI: HearthlightUI` (or `HearthlightUI/<subdir>`) depends on repo name—verify with `BigWigsMods/packager` `-d -z` dry-run in CI and inspect the generated zip tree.

## `.github/workflows/ci.yml`
```yaml
name: CI

on:
  pull_request:
  push:
    branches: [main]

jobs:
  lint-and-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install Lua 5.1, Luacheck & Busted
        uses: leafo/gh-actions-lua@v10
        with:
          luaVersion: "5.1"
      - uses: leafo/gh-actions-luarocks@v4
      - run: luarocks install luacheck && luarocks install busted

      - name: Lint Lua 5.1
        run: luacheck HearthlightUI --no-color -q

      - name: Verify TOC File List
        run: |
          grep -E '^[^#[:space:]].+\.lua$' HearthlightUI/HearthlightUI.toc | tr -d '\r' | while read -r f; do
            test -f "HearthlightUI/$f" || { echo "Missing in TOC: $f"; exit 1; }
          done

      - name: Run Unit Tests
        run: busted --lua=lua5.1 --output=plainTerminal tests

      - name: Packager Dry-Run
        uses: BigWigsMods/packager@v2
        env:
          ARGS: "-d -z"
```

## `.github/workflows/release.yml`
```yaml
name: Release to CurseForge

on:
  push:
    tags:
      - 'v*'

jobs:
  gate:
    uses: ./.github/workflows/ci.yml

  release:
    needs: gate
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Package & Publish
        uses: BigWigsMods/packager@v2
        env:
          CF_API_KEY: ${{ secrets.CF_API_KEY }}
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```
