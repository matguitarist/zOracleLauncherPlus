# Fix Log

## 2026-12-04 — `gbrecomp` failed with `Unknown option: --prefix`

- **Cause**: `GameBuilder` passed `--prefix <executable>` to `gbrecomp`, which does not accept `--prefix` — `gbrecomp` derives `output_prefix` from `sanitize_prefix(fs::path(rom_path).stem().string())`.
- **Fix**: Create a temporary symlink `<work>/<recipe.executable>.gbc` pointing to the player's ROM (removed via `defer`) and invoke `gbrecomp <romLink> -o <gameSource>`.
- **Rule**: Always verify external CLI flags directly against the pinned upstream `main.cpp` and cover the argument list with a unit test.
