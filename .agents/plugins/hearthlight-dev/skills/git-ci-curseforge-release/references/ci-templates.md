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
> Verified with `BigWigsMods/packager@v2` (`with: args: -d -e` dry-run): because the repository is copied into `.release/<package-as>/`, nested addon folders require `<package-as>/<subdir>: <subdir>`. Leave root `LICENSE` unignored so it ships as `<package-as>/LICENSE`.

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

      - name: Run repository guardrails
        run: python .tools/guardrails.py

      - name: Run guardrail tests
        run: python .tools/tests/test_guardrails.py

      - name: Run unit tests
        run: busted --lua=lua --output=plainTerminal tests

      - name: Packager dry-run
        uses: BigWigsMods/packager@v2
        with:
          args: -d -e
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
        with:
          args: -e
        env:
          CF_API_KEY: ${{ secrets.CF_API_KEY }}
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```
