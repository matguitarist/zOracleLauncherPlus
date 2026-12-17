# Oracle Launcher Plus (`zOracleLauncherPlus`)

A native Apple silicon Mac launcher in SwiftUI that builds `oracle-recompiled` (The Legend of Zelda: Oracle of Ages
and The Legend of Zelda: Oracle of Seasons, statically recompiled with `sp00nznet/gb-recompiled`) on the player's
own Mac from their own `.gbc` ROMs, then plays them, keeping saves and settings across profiles. A sibling of
Metroid Advance Launcher Plus and Minish Cap Launcher Plus.

Shared rules for my Mac apps (build and check, design rules, skills, git):
@~/.claude/mac-app-conventions.md

Shared rules for how every project is laid out and named:
@~/.claude/project-layout.md

## Layout

- `Sources/zOracleLauncherPlus/` the app. `App.swift` has the window, menus, and the database location.
- `Sources/zOracleLauncherPlusKit/` the GBC / `gb-recompiled` logic: the two games (`Game.swift`), GBC ROM verification
  (`ROMCheck.swift`), build tools and `gbrecomp` builder (`BuildTools.swift`, `BuildRecipe.swift`, `GameBuilder.swift`),
  profiles and saves (`ProfileBuilder.swift`, `ProfileFiles.swift`, `SaveBackup.swift`, `SaveImport.swift`),
  `bindings.cfg` settings (`GameSettings.swift`, `Controls.swift`, `SDLKeyName.swift`), game art (`GameArt.swift`),
  launch & crash reports (`GameLaunch.swift`, `GameReport.swift`), and credits (`Credits.swift`).
  Tests in `Tests/zOracleLauncherPlusKitTests/`.
- Shared kits: `LogKit`, `ProcessKit`, `ArchiveKit`, `DownloadKit`, `FileKit`, `AppTestKit`, `ShaderKit`,
  `AchievementsKit`, and `Sparkle`.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `~/Applications/zOracleLauncherPlus.app`.
- Release: `tools/release.sh <version>` (settings in `release.conf`, version in `Info.plist.in`). Use the `mac-release` skill.
- `docs/` the brief (`BRIEF.md`) and user stories (`STORIES.md`).

## How `oracle-recompiled` differs from the GBA launchers

- **Two Game Boy Color games, one runtime (`sp00nznet/gb-recompiled`).** `Game.ages` (Oracle of Ages) and
  `Game.seasons` (Oracle of Seasons) are 1 MiB `.gbc` ROMs (`MBC5+RAM+BATTERY`, CGB-only, 32 KiB SRAM).
- **ROM is baked into the generated C.** Unlike `gbarecomp`, `gbrecomp` emits `oracle_of_<game>_rom.c` at build time
  from the player's ROM and compiles it into the local binary, so the ROM is needed to build/rebuild (never copied
  permanently or shipped).
- **Settings in `bindings.cfg`.** `gb-recompiled`'s `menu_gui.cpp` reads and writes `bindings.cfg` next to the
  executable (window scale 1–8×, scaling filter nearest/linear/Scale2x, V-Sync, scanlines, speed, FPS counter,
  master volume, auto-save, keyboard scancodes, and gamepad bindings + deadzone).
- **No FreeType required.** `oracle-recompiled` bundles Dear ImGui and links only `SDL2` (built from source into
  `<buildRoot>/Tools/`) plus macOS system libraries.
- **32 KiB SRAM saves.** `gb-recompiled` names saves from header bytes `0x134..0x143`: `ZELDA NAYRUAZ8E.sav` for
  Oracle of Ages and `ZELDA DIN.sav` for Oracle of Seasons.
- **RetroAchievements** through `AchievementsKit`, softcore only, using each game's USA GBC MD5 hash.

## Checks specific to this app

- `APP_SNAPSHOT_MIN=1 tools/snap.sh` shoots the window at its smallest size.
- `APP_SNAPSHOT_CONTROLLER="Pro Controller;Stadia Controller" tools/snap.sh` shows Settings › Controls as with those
  controllers connected, the first in use (ControllerKit guesses the family from the name); empty for none.
  `APP_SNAPSHOT_PRESSED=right,l1` holds buttons down.
- `AGES_ROM_PATH=<rom> SEASONS_ROM_PATH=<rom> APP_SELFTEST_BUILD=1 tools/selftest.sh` builds each game whose ROM is
  given for real (several minutes, needs the network) and runs a headless smoke test.
- Never test against the real database, `~/Library/Application Support/zOracleLauncherPlus/zOracleLauncherPlus.store`.
- Never copy, ship, upload or download the ROM, any Nintendo/Capcom art, or code generated from the ROM.
  The player's ROM is read where it is. A ROM in a `.zip` or `.7z` is unpacked into a private temp folder (mode 700)
  for the build and deleted after. Generated sources stay in `<buildRoot>/Builds/` and are removed after.
- Building needs only the Command Line Tools. `BuildTools` downloads CMake and Ninja (SHA-256 pinned) and builds
  SDL2 from a pinned commit into `<buildRoot>/Tools/`. The game must load only macOS's libraries and the SDL2 beside
  it (`GameBuilder.checkLinks`); never point a build at Homebrew.
