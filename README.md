# Queens

A **LinkedIn Queens board puzzle generator** — creates valid N×N boards with
coloured regions, exactly one solution each, and graded difficulty.

Queens is LinkedIn's daily logic puzzle: place one 👑 in every row, column, and
coloured region so that no two queens touch (including diagonally). This repo
generates boards that satisfy all four rules, analyzes how hard they are to
solve by pure deduction, and can serve them as playable puzzles in the browser.

- [Rules & solving techniques](QUEENS.md) — the complete puzzle guide
- [Implementation plan](PLAN.md) — architecture and design decisions
- [Design docs](docs/) — algorithms, specs, and benchmarks

## Features

- Generate boards from 5×5 up to 20×20 with a target difficulty
  (`trivial` → `master`)
- Three region-generation algorithms: `bfs`, `nqueens-block`, `cpsat`
- Strict validation: exactly one solution, all regions connected
- Difficulty analysis based on deduction rules (what fraction is solvable
  without guessing)
- ASCII, JSON, and PNG output
- Interactive browser play with shareable URL-encoded puzzles
  (`queens share`, `queens pages`)

## Requirements

- **uv** — the project's package manager. uv also manages the **Python 3.14**
  toolchain itself (pinned in `.python-version`), downloading it on first use
  — you never install Python manually.

The easy way to get uv is the included [Nix flake](#nix-flake) — or install
it directly ([uv install docs](https://docs.astral.sh/uv/)).

## Quick start

### With Nix (recommended)

```bash
nix develop
# first run creates .venv and installs all dependencies (uv sync)
uv run queens generate -n 8 -d hard
```

### Without Nix

```bash
uv sync --group dev
uv run queens generate -n 8 -d hard
```

`uv sync` installs everything from `uv.lock` into `.venv`, so both paths give
you identical, pinned dependencies.

## CLI

```bash
# Generate a board (ASCII by default)
uv run queens generate -n 8 -d medium --seed 42

# As JSON, or as a PNG image
uv run queens generate -n 8 -f json
uv run queens generate -n 8 -o board.png

# Validate a board file: connectivity + exactly one solution
uv run queens validate board.json

# Benchmark generation speed
uv run queens benchmark --size 8 --count 50

# Play in the browser (URL hash encodes the board, no solution sent)
uv run queens share -n 8 -d hard

# Generate a shareable GitHub Pages puzzle URL
uv run queens pages -n 8 -d hard
uv run queens pages --deploy   # one-time: copy play.html to docs/ for Pages
```

Run `uv run queens --help` for the full command reference.

## Development

All tooling runs through `uv` so versions stay pinned:

```bash
uv run pytest                 # 104 tests
uv run ruff check src tests   # lint (rules: ALL)
uv run ruff format src tests  # format
uv run ruff check --fix .     # auto-fix
uv tool run pyrefly check .   # type checking (optional)
```

The [Zed](.zed/settings.json) config launches `pyrefly` and `ruff` via
`uv tool run`, so no global installs are needed.

## Nix flake

`flake.nix` provides a reproducible development environment:

| Output | What it gives you |
|---|---|
| `nix develop` | `uv` (plus `patchelf` on Linux) and an auto-provisioned `.venv` with **all** dependencies |
| `nix fmt` | Formats `flake.nix` itself |

Nix only provides `uv` — **uv manages the Python version too**: on shell
entry it downloads the CPython 3.14 pinned in `.python-version` to
`~/.local/share/uv/python/` (if missing) and runs `uv sync --group dev`,
which installs every runtime dependency (networkx, numpy, ortools, pillow,
typer) and dev tool (pytest, ruff) from PyPI into `.venv`, exactly as pinned
by `uv.lock`.

### Why dependencies come from uv, not nixpkgs

The project requires Python 3.14, and nixpkgs does not yet package **ortools**
for Python 3.14 — its nixpkgs build (`or-tools 9.15`) predates the version
constraint here (`ortools >= 9.15.6755`). Ortools does ship cp314 wheels for
all supported platforms, so uv — which resolves against the committed
`uv.lock` — is the reliable single source of truth for dependency versions.
This also means the versions you run locally are identical to CI and to
non-Nix contributors.

There is deliberately **no `nix build` package output** for the same reason:
a pure-Nix package build would require compiling or-tools from source against
Python 3.14. `uv build` / `uv run` covers packaging instead.

### NixOS notes

Manylinux wheels (numpy, ortools, …) are glibc binaries, and NixOS does not
search the Nix store for their runtime libraries by default. uv's own
managed Python (python-build-standalone) and its build backend are glibc
binaries too. The flake handles all of this automatically:

- **`LD_LIBRARY_PATH`** is set inside the shell so wheel imports
  (`import numpy`, `import ortools`) find `libstdc++`/`libz` etc.
- **`NIX_LD` / `NIX_LD_LIBRARY_PATH`** are exported for hosts that use
  [`programs.nix-ld`](https://wiki.nixos.org/wiki/Nix-ld).
- **stub-ld fallback**: on NixOS hosts without nix-ld (where stub-ld blocks
  glibc executables), the shell transparently patches the interpreter of the
  uv-managed Python, uv's build backend (`uv-build`), and any glibc binaries
  in `.venv` (e.g. `ruff`) onto the NixOS loader via `patchelf`. It
  re-triggers only if a later sync fails (e.g. after uv re-downloads a
  newer Python).

For the smoothest experience on NixOS — especially `uv tool run` commands
(pyrefly, ruff server) and uv-managed standalone binaries — enable nix-ld in
your system configuration:

```nix
programs.nix-ld = {
  enable = true;
  libraries = with pkgs; [ stdenv.cc.cc.lib zlib openssl libffi ];
};
```

### Pinning

`flake.lock` is committed, pinning `nixpkgs` for reproducibility. To lock the
flake input to a specific nixpkgs revision, replace `nixos-unstable` in
`flake.nix` with a full commit SHA:

```nix
nixpkgs.url = "github:NixOS/nixpkgs/0123456789abcdef…";
```

## Project layout

```
src/queens/          package source
  generator.py       board generation pipeline
  placement.py       queen placement strategies
  regions.py         region builders (bfs, nqueens-block, cpsat)
  solver.py          unique-solution verification
  difficulty.py      deduction-based difficulty analysis
  render.py          PNG rendering
  share.py           URL hash encoding
  play.html          in-browser puzzle (served by `queens share`)
  cli.py             typer CLI
tests/               pytest suite
docs/                design docs, specs, and the GitHub Pages entry point
PLAN.md              implementation plan
QUEENS.md            puzzle rules and solving techniques
```

## License

Not specified.
