# Fix Log

## 2026-12-24 The build could install an app with a broken signature

Symptom: `./build.sh` said "installed … (signed: …)", but the app's signature didn't verify.
Cause: the script took the first certificate listed, which can be listed and still not sign, and hid codesign's failure with `|| true`.
Fix: `build.sh` tries each certificate on a small file and uses the first that signs, stops when compiling, signing or verifying fails, and replaces the installed app only after that.
Rule: Never hide a signing failure. Verify the finished app before it replaces the one that works.

## 2026-12-10 A reinstall that fails leaves half a profile

Symptom: when reinstalling a game into an existing profile failed (a file in it that couldn't be deleted), the
profile lost most of its files, saves included, and the install still reported "copy failed".
Cause: `ProfileBuilder.install` removed the old profile and then moved the new one in; `removeItem` deletes what it
can before it stops at the first file it can't, so the old profile was half gone before the move was even tried.
Fix: the new profile is swapped in with `FileManager.replaceItemAt`, keeping the old one as "<name>.old" until the
swap is done, then deleting it as far as it can (the same fix as SM Launcher Plus a8c5b2d). Checked in
`KitTests.aReplaceThatFailsKeepsTheOldProfile`.
Rule: replace a folder by swapping it in one step (`replaceItemAt`), never by removing it first; and when you pass
a backup name, the URL `replaceItemAt` returns is the new item, not the backup.

## 2026-12-04 — `gbrecomp` failed with `Unknown option: --prefix`

- **Cause**: `GameBuilder` passed `--prefix <executable>` to `gbrecomp`, which does not accept `--prefix` — `gbrecomp` derives `output_prefix` from `sanitize_prefix(fs::path(rom_path).stem().string())`.
- **Fix**: Create a temporary symlink `<work>/<recipe.executable>.gbc` pointing to the player's ROM (removed via `defer`) and invoke `gbrecomp <romLink> -o <gameSource>`.
- **Rule**: Always verify external CLI flags directly against the pinned upstream `main.cpp` and cover the argument list with a unit test.

## 2026-12-04 — CMake failed to find `gbrecomp/runtime/third_party/imgui/imgui.cpp`

- **Cause**: `runtime/third_party/imgui` is a git submodule of `sp00nznet/gb-recompiled` (`ocornut/imgui` at `ba84d2d37253c89b17b2cb7b357e130093b79ef5`), so cloning `gb-recompiled` without submodules left `imgui/` empty.
- **Fix**: Pin `Dear ImGui` (`ocornut/imgui` at `ba84d2d37253c89b17b2cb7b357e130093b79ef5`) in `BuildRecipe.sharedSources` at path `gbrecomp/runtime/third_party/imgui`.
- **Rule**: Check `.gitmodules` recursively on every pinned upstream repository so all required submodules are explicitly pinned in `BuildRecipe.sharedSources`.
