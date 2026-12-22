# Oracle Launcher Plus

> [Version française](README.fr.md)

A native Apple silicon Mac launcher that builds [`oracle-recompiled`](https://github.com/sp00nznet/oracle-recompiled) — the static recompilations of *The Legend of Zelda: Oracle of Ages* and *The Legend of Zelda: Oracle of Seasons* powered by [`gb-recompiled`](https://github.com/sp00nznet/gb-recompiled) — on your own Mac from your own `.gbc` ROMs, then plays them with per-profile saves, settings, and RetroAchievements.

**[Download Oracle Launcher Plus](https://github.com/matguitarist/zOracleLauncherPlus/releases/latest/download/zOracleLauncherPlus.dmg)** · macOS 26 or later, Apple silicon.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/play-dark.webp">
  <img src="docs/screenshots/play-light.webp" alt="Oracle Launcher Plus Play page for Oracle of Ages and Oracle of Seasons">
</picture>

## What it does

- **Verifies your ROMs in place** (`.gbc`, `.zip`, or `.7z`) for *Oracle of Ages* (USA) and *Oracle of Seasons* (USA) without copying or uploading them.
- **Builds natively on Apple silicon** from pinned `oracle-recompiled` and `gb-recompiled` commits using Apple's Command Line Tools, downloaded CMake/Ninja (SHA-256 checked), and SDL2 built from source (no Homebrew required).
- **Profiles & saves**: keep separate profiles per game, back up and restore 32 KiB `.sav` files, and import existing emulator saves.
- **Per-profile settings**: configure window scale, scaling filter, scanlines, V-Sync, volume, speed, keyboard, and controller bindings (`bindings.cfg`).
- **Your media & RetroAchievements**: optionally display art and manuals from your own GBC media folder and view your RetroAchievements progress.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/profiles-dark.webp">
  <img src="docs/screenshots/profiles-light.webp" alt="Oracle Launcher Plus Profiles view">
</picture>

## Build from source

Requires macOS 26 on Apple silicon and Swift 6.2 (Xcode / Command Line Tools):

```zsh
./build.sh --open
```

Run tests and checks:

```zsh
swift test --scratch-path ~/Library/Developer/zOracleLauncherPlus/test-build
tools/selftest.sh
tools/snap.sh
tools/grid-lint.sh
swift tools/check-layout.swift /tmp/zOracleLauncherPlus-shots/*-layout.json
tools/l10n-check.sh
```

## Legal

Oracle Launcher Plus ships **no ROMs, no game assets, and no recompiled game code**. You provide your own legally obtained `.gbc` ROMs; each port is built locally on your Mac. Unofficial project, not affiliated with Nintendo, Capcom, or the authors of `oracle-recompiled` / `gb-recompiled`.

## License

MIT — see [LICENSE](LICENSE).
