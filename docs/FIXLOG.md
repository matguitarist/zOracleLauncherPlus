# Fix Log

## 2026-12-04 — `gbrecomp` failed with `Unknown option: --prefix`

- **Cause**: `GameBuilder` passed `--prefix <executable>` to `gbrecomp`, which does not accept `--prefix` — `gbrecomp` derives `output_prefix` from `sanitize_prefix(fs::path(rom_path).stem().string())`.
- **Fix**: Create a temporary symlink `<work>/<recipe.executable>.gbc` pointing to the player's ROM (removed via `defer`) and invoke `gbrecomp <romLink> -o <gameSource>`.
- **Rule**: Always verify external CLI flags directly against the pinned upstream `main.cpp` and cover the argument list with a unit test.

## 2026-12-04 — CMake failed to find `gbrecomp/runtime/third_party/imgui/imgui.cpp`

- **Cause**: `runtime/third_party/imgui` is a git submodule of `sp00nznet/gb-recompiled` (`ocornut/imgui` at `ba84d2d37253c89b17b2cb7b357e130093b79ef5`), so cloning `gb-recompiled` without submodules left `imgui/` empty.
- **Fix**: Pin `Dear ImGui` (`ocornut/imgui` at `ba84d2d37253c89b17b2cb7b357e130093b79ef5`) in `BuildRecipe.sharedSources` at path `gbrecomp/runtime/third_party/imgui`.
- **Rule**: Check `.gitmodules` recursively on every pinned upstream repository so all required submodules are explicitly pinned in `BuildRecipe.sharedSources`.
