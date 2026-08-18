#!/usr/bin/env bash
# Run the headless test suite: `./tests/run.sh` or `make test`.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
exec nvim --headless -u tests/minimal_init.lua -l tests/run.lua
