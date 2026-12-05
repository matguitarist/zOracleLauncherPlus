# Oracle Launcher Plus (`zOracleLauncherPlus`)

A native Apple silicon Mac launcher in SwiftUI that builds `oracle-recompiled` (The Legend of Zelda: Oracle of Ages and The Legend of Zelda: Oracle of Seasons, statically recompiled with `gb-recompiled`) on the player's own Mac from their own `.gbc` ROMs, then plays them with per-profile saves, settings, and RetroAchievements.

## Replaces

Manually building `sp00nznet/oracle-recompiled` and `sp00nznet/gb-recompiled` from the terminal, managing CMake/Ninja/SDL2 dependencies, juggling `bindings.cfg` and `.sav` files across profiles, and launching raw binaries.

## Main jobs

1. Pick and verify the player's own Oracle of Ages and/or Oracle of Seasons `.gbc` ROM (plain, `.zip`, or `.7z`) without copying or uploading it.
2. Build each game's native arm64 port locally on the player's Mac from pinned `oracle-recompiled` + `gb-recompiled` commits using downloaded CMake/Ninja and locally-built SDL2 (no Homebrew).
3. Play either game with isolated profiles, automatic save backups and emulator save import, per-profile Display/Sound/Controls settings (`bindings.cfg`), optional game art from the player's media folder, and RetroAchievements progress.

## Data

- `Profile`: `name`, `game` (`ages` or `seasons`), `gameVersion` (recipe version), `installedAt`, `lastPlayedAt`, `playTime`, `uuid`.
- `RomSource`: `game`, `path`, `bookmark`, `kind` (`.file`, `.zip`, `.7z`), `member`, `sha1`, `checkedAt`.
- Per-profile files in `<DataFolder>/Profiles/<uuid>/game/`: built executable (`oracle_of_ages` / `oracle_of_seasons`), `libSDL2-2.0.0.dylib`, `bindings.cfg`, and battery saves (`ZELDA NAYRUAZ8E.sav` / `ZELDA DIN.sav`).

## Platforms

Mac (Apple silicon, macOS 26) — Swift 6, SwiftUI, SwiftPM (`zOracleLauncherPlus` app + `zOracleLauncherPlusKit` library).

## Shape

Sidebar window (Games: Oracle of Ages, Oracle of Seasons; Profiles; Log) plus Settings window (General, Display, Sound, Controls, Appearance, Updates). Local data, works offline once built, no accounts (optional RetroAchievements sign-in).

## System hooks

- GameController framework for live controller detection in Settings › Controls.
- Local `NSEvent` key monitor for recording keyboard bindings.
- Sparkle for automatic updates; Keychain (via AchievementsKit/FileKit) for optional RetroAchievements token.

## Reference

Modeled directly on `MetroidAdvanceLauncherPlus` and `MinishCapLauncherPlus`, sharing the same SwiftUI shell, tokens, grid checks, and house kits (`LogKit`, `ProcessKit`, `ArchiveKit`, `DownloadKit`, `FileKit`, `AppTestKit`, `ShaderKit`, `AchievementsKit`).

## Look

Native macOS 26 with an Oracle emerald brand accent (when Mac accent is Multicolor). English and French throughout.

## Not in version one

- Bundling ROMs, generated C code, or copyrighted game assets.
- In-game RetroAchievements earning (rcheevos runtime integration is a future upstream/runtime milestone).
- Automated linked-game password transfer UI (players can use the in-game password system across both built games directly).
