#!/usr/bin/env sh
set -eu

tmpdir=$(mktemp -d)
trap 'rm -rf "${tmpdir}"' EXIT

printf '%s\n' '#!/usr/bin/env sh' 'exit 1' >"${tmpdir}/claude"
printf '%s\n' '#!/usr/bin/env sh' 'case "$1" in status) exit 0;; exec) echo codex-ran;; esac' >"${tmpdir}/codex"
chmod +x "${tmpdir}/claude" "${tmpdir}/codex"

if CLAUDE_BIN="${tmpdir}/claude" CODEX_BIN="${tmpdir}/codex" CLAUDE_WORK_DIR="${tmpdir}" scripts/ping.sh >"${tmpdir}/output" 2>&1; then
  exit 1
fi

grep -qx 'codex-ran' "${tmpdir}/output"
