# Oracle Launcher Plus — Stories

## M1 Core Loop (0.1.0)

### S-001 Choose and verify GBC ROMs
As the player, I drop or choose an Oracle of Ages or Oracle of Seasons ROM (`.gbc`, `.zip`, or `.7z`) and see whether it is the supported USA copy.
Screens: play, play-seasons
Acceptance:
- [unit] Verifies file size (1,048,576 bytes), GBC cartridge header title (`ZELDA NAYRU` / `ZELDA DIN`), and SHA-1 (`880374fb...` / `ba126829...`), rejecting wrong size, other games, wrong revisions, or patched ROMs.
- [unit] Reads a single `.gbc` out of `.zip` or `.7z` without copying the ROM permanently.
- [self] Dropping either game's ROM on the other game's page switches to the matching game.
- [snap] Welcome drop zone renders cleanly in light and dark mode.
Status: done

### S-002 Prepare isolated build tools
As the player, the launcher downloads pinned CMake and Ninja (SHA-256 verified) and builds SDL2 from source into `<buildRoot>/Tools/` so building needs only Apple's Command Line Tools and never Homebrew.
Screens: install
Acceptance:
- [unit] `BuildTools` verifies SHA-256 markers and generates a stable `librariesKey` for SDL2.
- [unit] CMake arguments include `-DCMAKE_IGNORE_PREFIX_PATH=/opt/homebrew;/usr/local` and `arm64`.
- [self] Missing Command Line Tools state renders cleanly with install guidance.
Status: done

### S-003 Build Oracle of Ages & Oracle of Seasons from pinned sources
As the player, I click Build Game and the launcher fetches pinned `oracle-recompiled` and `gb-recompiled`, compiles `gbrecomp`, lifts my ROM to C, patches the generated `CMakeLists.txt` for macOS + `@rpath` SDL2, compiles the native arm64 binary, and runs a headless smoke test.
Screens: install
Depends: S-001, S-002
Acceptance:
- [unit] `BuildRecipe` pins `oracle-recompiled` and `gb-recompiled` commits and generates valid CMakeLists / macOS link checks.
- [unit] `GameBuilder.checkLinks` rejects binaries linking `/opt/homebrew` or `/usr/local`.
- [live] Building from a real `.gbc` ROM produces a working arm64 binary and passes headless smoke test.
Status: done

### S-004 Profiles and Play
As the player, each built game becomes a profile I can launch, stop, time, rename, duplicate, rebuild in place, or delete, with crash detection and problem report zip export.
Screens: play, play-seasons, profiles
Depends: S-003
Acceptance:
- [unit] `ProfileBuilder.install` and `update` preserve saves and `bindings.cfg` on rebuild.
- [self] Profiles can be created, renamed, duplicated, revealed, and deleted; Play stats and failure banner work.
- [snap] Play pages (Ages & Seasons) and Profiles page pass grid checks in light and dark mode.
Status: done

### S-005 Save backups and emulator save import
As the player, I can back up, restore, delete, and import 32 KiB `.sav`/`.srm` saves from emulator folders for each profile.
Screens: saves
Depends: S-004
Acceptance:
- [unit] `SaveBackup` creates dated zip backups, restores safely, and prunes old backups.
- [unit] `SaveImport` discovers 32 KiB GBC saves by release name and imports them cleanly.
- [self] Backup and restore round-trip works in `/tmp`.
Status: done

### S-006 Per-profile Display, Sound, and Controls settings
As the player, I configure window scale, scaling filter, scanlines, vsync, speed, volume, auto-save, keyboard bindings, and controller bindings per profile via `bindings.cfg`.
Screens: settings-display, settings-sound, settings-controls
Depends: S-004
Acceptance:
- [unit] `GBBindings` reads and writes `gb-recompiled`'s `bindings.cfg` format without losing unknown keys.
- [unit] Keyboard scancode mapping and conflict detection work for all 8 Game Boy buttons.
- [snap] Settings › Display, Sound, and Controls tabs pass grid checks in light and dark mode.
Status: done

### S-007 Game Art, RetroAchievements, Data Folder, and Localization
As the player, I can display my own GBC media folder art, sign in to RetroAchievements (softcore progress), move the data folder to another disk, and use the app in English or French.
Screens: settings-general, settings-appearance, settings-updates, log
Depends: S-004
Acceptance:
- [unit] `GameArt` discovers GBC fanart, logos, 2dboxes, and manuals in standard media roots.
- [self] Data folder move, RetroAchievements sample sheet, and Log viewer pass self-test.
- [snap] `tools/l10n-check.sh` passes with 0 missing French strings; all light and dark snapshots pass grid checks.
Status: done
