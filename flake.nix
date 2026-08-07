{
  description = "Queens — LinkedIn Queens board puzzle generator";

  inputs = {
    # Keep in sync with the host channel; pin to a full revision for
    # reproducibility:
    #   nixpkgs.url = "github:NixOS/nixpkgs/<full-sha>";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      # All platforms that ortools 9.15+ ships Python 3.14 wheels for.
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      lib = nixpkgs.lib;

      # Shared between NIX_LD_LIBRARY_PATH (nix-ld) and the LD_LIBRARY_PATH
      # fallback: the shared libraries that manylinux wheels dlopen at
      # runtime but are not findable on NixOS without help.
      runtimeLibs = pkgs: [
        pkgs.stdenv.cc.cc.lib
        pkgs.zlib
        pkgs.openssl
        pkgs.libffi
      ];
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          # `nix develop` — full development environment.
          #
          # Nix only provides uv; uv manages the Python toolchain itself
          # (downloads the CPython 3.14 pinned in .python-version to
          # ~/.local/share/uv/python) and installs every dependency from
          # uv.lock into .venv:
          #
          #   - uv        dependency + Python version manager (uv sync)
          #   - patchelf  Linux only — repairs glibc binaries on NixOS
          #               hosts that lack programs.nix-ld
          #
          # Runtime deps (networkx, numpy, ortools, pillow, typer) and dev
          # deps (pytest, ruff) are installed from PyPI via uv because
          # ortools is not yet packaged for Python 3.14 in nixpkgs — it
          # does ship cp314 wheels for every platform listed above, so uv
          # is the reliable way to obtain it (and keeps versions identical
          # to what CI and non-Nix contributors run).
          default = pkgs.mkShell {
            packages = [
              pkgs.uv
            ]
            ++ lib.optionals pkgs.stdenv.isLinux [ pkgs.patchelf ];

            # For NixOS with `programs.nix-ld.enable = true`: lets uv's
            # glibc binaries (managed Python, uv-build backend, …) find
            # the NixOS loader and shared libraries.
            env = lib.optionalAttrs pkgs.stdenv.isLinux {
              NIX_LD = "${pkgs.stdenv.cc.bintools.dynamicLinker}";
              NIX_LD_LIBRARY_PATH = lib.makeLibraryPath (runtimeLibs pkgs);
            };

            shellHook = ''
              # NixOS: manylinux wheels (numpy, ortools, …) dlopen
              # libstdc++/libz at import time, but the Nix store is not
              # searched by default. nix-ld only fixes executables, so the
              # interpreter-based Python needs this too.
              if [ -f /etc/NIXOS ]; then
                export LD_LIBRARY_PATH="${lib.makeLibraryPath (runtimeLibs pkgs)}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
              fi

              if [ ! -d .venv ]; then
                echo "queens: creating .venv and installing dependencies (first run may take a moment)…"
              fi

              if ! uv sync --group dev; then
                if [ -f /etc/NIXOS ] && command -v patchelf > /dev/null 2>&1; then
                  # NixOS without programs.nix-ld: the uv-managed Python
                  # (python-build-standalone), uv's build backend
                  # (uv-build) and dev tools like ruff are glibc binaries
                  # whose /lib interpreter is blocked by stub-ld. Repoint
                  # them onto the NixOS loader and rebuild without
                  # isolation. uv re-downloads Python on version bumps, so
                  # this re-runs only when a subsequent sync fails again.
                  echo "queens: uv sync failed — retrying on NixOS with a patched interpreter…"
                  for py in "$HOME"/.local/share/uv/python/*/bin/python*; do
                    [ -f "$py" ] && [ ! -L "$py" ] || continue
                    head -c4 "$py" 2>/dev/null | grep -q ELF || continue
                    patchelf --set-interpreter "$NIX_LD" "$py"
                  done
                  [ -d .venv ] || uv venv -q --python 3.14
                  uv pip install -q "uv-build>=0.8.24,<0.9.0"
                  patchelf --set-interpreter "$NIX_LD" .venv/bin/uv-build
                  uv sync --no-build-isolation --group dev
                else
                  echo "queens: uv sync failed — see the error above" >&2
                  exit 1
                fi
              fi

              # NixOS: repoint any remaining glibc binaries in the venv
              # (ruff, …) whose /lib interpreter stub-ld blocks, onto the
              # NixOS loader. Idempotent — already-patched binaries report
              # a Nix-store loader and are skipped.
              if [ -f /etc/NIXOS ] && command -v patchelf > /dev/null 2>&1; then
                for f in .venv/bin/*; do
                  if head -c4 "$f" 2>/dev/null | grep -q ELF \
                    && patchelf --print-interpreter "$f" 2>/dev/null | grep -qE '^/(lib|lib64)/'; then
                    patchelf --set-interpreter "$NIX_LD" "$f"
                  fi
                done
              fi

              echo "queens: ready — try 'uv run queens generate' or 'uv run pytest'"
            '';
          };
        }
      );

      # `nix fmt` — format this flake itself (nixfmt-tree is the official
      # nix fmt integration; bare nixfmt expects file arguments, which
      # `nix fmt` does not forward).
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
