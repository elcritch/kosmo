# Repository Guidelines

## Project Structure & Modules
- `src/`: Library modules. Keep the root module named after the package.
- `tests/`: Unit tests using Nim's `unittest`; test files should start with `t`.
- Root files: `kosmo.nimble` for package metadata, `config.nims` for common compiler switches, and `README.md` for usage.

## Build, Test, And Development
- Install deps with Atlas: `atlas install`.
- Do not use Nimble for dependency resolution in normal development; use Atlas and its generated `deps/` folder and `nim.cfg`.
- Run multiple or all tests with `atlas-run tests [test-selections]`. Omit selections to run the full suite, or pass one or more test selectors to run focused tests. Selectors match as `foo` -> `tests/tfoo*.nim`, `foo.nim` -> `tests/tfoo.nim`, and `examples/foo*.nim` -> `examples/foo*.nim`. Do not adjust the `--jobs` count or the `--nimcache`.
- Import editor tests in `tests/tkosmo.nim` and process or native integration tests in `tests/tintegrations.nim`.
- Use the [Merenda dev-control MCP server](deps/merenda/docs/dev-control.md#mcp-server) for native app inspection, renderer screenshots, input automation, and CSS reloads. Read Merenda's dev-control guide before capturing live screenshots.
  - Build Kosmo with `-d:merenda.devControl` and launch it with `MERENDA_DEV_CONTROL=1 MERENDA_BACKGROUND=1`. On macOS, this keeps windows hidden and leaves focus with the current app.
  - Use `merenda_apps` to find the running app, then `merenda_windows` with its PID to identify the target window.
- Execute a single test locally using Nim:
  - `nim c -r tests/tkosmo.nim`
  - `nim c -r -d:debug tests/tkosmo.nim`


## Coding Style & Naming
- Indentation: 2 spaces; no tabs.
- Nim style: types in `PascalCase`, procs/vars in `camelCase`, modules in lowercase or concise `lowerCamel`.
- Format touched Nim files with `nph src/*.nim tests/*.nim` when available.

## Testing Guidelines
- Use `unittest` with descriptive `suite` and `test` names.
- Add tests under `tests/`, mirroring module names where practical.
- CI builds the Windows test runners on Linux under Wine with `.github/scripts/build-windows-tests.sh`. Manual CI runs also run them on Windows with `.github/scripts/run-windows-tests.ps1`.
- CI builds and runs the tests with Merenda's shared NimKit library, as the released apps do. To do the same locally, run `.github/scripts/fetch-nimkit.sh`, then pass `-- -d:merenda.nimkitDynlib -d:nativeLibrary=<absolute path to the library in deps/merenda/build>` to `atlas-run tests`.
- Use only NimKit's public modules in tests. When a test needs something the shared library does not export, wrap it in `testNeeding` from `tests/support/nimkitexports.nim`, which skips it there. Ask for the export in Merenda.
- In tests that wait without an application loop, call `pollMainThread` from `tests/support/mainthreadpolling.nim`. The shared library has its own scheduler, which polling Kosmo's thread alone does not reach.
- Import `support/backgroundwindows` first in both test runners to request background presentation for native windows. Set `MERENDA_BACKGROUND=0` to interact with test windows.
- Keep tests deterministic and avoid network access unless the test explicitly targets networking.

## Commit & Pull Requests
- Commits: short, imperative mood, such as `add parser`.
- PRs: include a clear description, summary of changes, test coverage notes, and any concurrency or GC considerations.
- Requirements: CI must pass; include tests for new behavior and update docs for user-facing changes.

