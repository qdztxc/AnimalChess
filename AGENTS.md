# Repository Guidelines

## Project Structure & Module Organization
- `core/`: game engine and AI logic. Main modules are `src/board.rs`, `src/chess.rs`, and `src/player/*`. Engine tests live in `core/src/tests.rs`; Rust benchmarks are in `core/benches/`.
- `bin/`: SDL2 desktop application (`bin/src/main.rs`, `bin/src/gui.rs`) that uses `animal_chess_core`.
- `assets/`: board, piece, and animation images used by the GUI.
- `pymodule/`: PyO3-based Python extension plus training scripts in `training/` and Python benchmarks in `benches/`.
- Root `Cargo.toml` is a workspace for `bin` and `core`; `pymodule` is maintained separately.

## Build, Test, and Development Commands
- `rustup default nightly`: switch to the expected Rust toolchain.
- `cargo run --release -p animal_chess`: build and run the desktop game.
- `cargo test -p animal_chess_core`: run core engine unit tests.
- `cargo bench -p animal_chess_core`: run Criterion benchmarks for engine performance.
- `cd pymodule && pip install -r requirements.txt && maturin develop`: build/install the Python extension in your active environment.
- `python pymodule/benches/core_benmark.py`: run Python-side benchmark script.

## Coding Style & Naming Conventions
- Rust uses 4-space indentation and standard naming: `snake_case` (functions/modules), `CamelCase` (types), `SCREAMING_SNAKE_CASE` (constants).
- Keep responsibilities separated: engine and algorithms in `core`, rendering/input in `bin`, training and experimentation in `pymodule/training`.
- Python code should follow PEP 8 naming and file layout.
- Run `cargo fmt --all` before committing; run `cargo clippy --workspace --all-targets` when touching non-trivial Rust logic.

## Testing Guidelines
- Add behavior-focused tests with `#[test]`, following existing names such as `test_load_and_get_fen`.
- Prefer placing core logic tests in `core/src/tests.rs` or nearby `#[cfg(test)]` modules.
- For search/evaluation changes, include benchmark updates in `core/benches/` or `pymodule/benches/`.
- Validate with `cargo test -p animal_chess_core` before opening a PR.

## Commit & Pull Request Guidelines
- Follow existing history style: short, imperative commit subjects (for example: `fix train.py`, `update readme`, `remove dep`).
- Keep commits scoped to one area (`core`, `bin`, or `pymodule`) when possible.
- PRs should include: concise summary, linked issue (if applicable), commands run for verification, and screenshots/GIFs for GUI changes.
- Avoid mixing refactors with behavior changes in the same PR.
