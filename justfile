set shell := ["bash", "-eu", "-o", "pipefail", "-c"]
set positional-arguments

tooling_flake := "path:."

# Bash prefix that loads tracked Nix files into `files` and exits when there are none.
collect_nix_files := 'mapfile -t files < <(rg --files -g "*.nix"); if [[ "${#files[@]}" -eq 0 ]]; then exit 0; fi;'

default:
    @just --list

# Install what a fresh checkout needs (git hooks).
install: prek-install

# Install the configured git hooks with prek.
prek-install:
    nix develop '{{ tooling_flake }}' -c prek install

# Format tracked Nix files.
fmt:
    nix develop '{{ tooling_flake }}' -c bash -euo pipefail -c '{{ collect_nix_files }} nixfmt "${files[@]}"'

# Check Nix formatting only.
fmt-check:
    nix develop '{{ tooling_flake }}' -c bash -euo pipefail -c '{{ collect_nix_files }} nixfmt --check "${files[@]}"'

# Run lint checks.
lint: lint-nix lint-shell
    @echo "✅ lint passed"

# Lint Nix configs (statix + deadnix + formatting check).
lint-nix:
    nix develop '{{ tooling_flake }}' -c statix check .
    nix develop '{{ tooling_flake }}' -c bash -euo pipefail -c '{{ collect_nix_files }} deadnix --fail --no-underscore "${files[@]}"'
    nix develop '{{ tooling_flake }}' -c bash -euo pipefail -c '{{ collect_nix_files }} nixfmt --check "${files[@]}"'

# Lint shell scripts.
lint-shell:
    nix develop '{{ tooling_flake }}' -c shellcheck scripts/*.sh

# Scan the Git history for secrets. HEAD's history holds every committed line,
# and a `gitleaks dir` scan would also read ignored local files such as .direnv/.
gitleaks:
    nix develop '{{ tooling_flake }}' -c gitleaks git --config .gitleaks.toml --no-banner --redact --log-opts="HEAD" .

# Build package.
build:
    nix build -L '{{ tooling_flake }}#codex'

# Lightweight validation for the automated updater workflow.
validate-update: fmt-check lint
    nix build --dry-run -L '{{ tooling_flake }}#codex'
    @echo "✅ update validation passed"

# Run package with forwarded args.
run *args='--help':
    nix run '{{ tooling_flake }}#codex' -- "$@"

# Update version/hash pins in package.nix.
update version="":
    if [[ -n "$1" ]]; then \
      ./scripts/update-package.sh --version "$1"; \
    else \
      ./scripts/update-package.sh; \
    fi

# Full validation gate.
check: fmt-check lint gitleaks
    nix flake check --all-systems '{{ tooling_flake }}'
    nix run '{{ tooling_flake }}#codex' -- --version
    @echo "✅ check passed"
