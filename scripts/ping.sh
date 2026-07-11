#!/usr/bin/env sh
set -eu

# ENV vars:
#   CLAUDE_CODE_OAUTH_TOKEN - OAuth token for headless auth (required)
#   CLAUDE_PING_MESSAGE     - message to send (default: "oi")
#   CLAUDE_WORK_DIR         - working directory for claude (default: /workspace)
#   CLAUDE_BIN              - path to claude binary (default: claude)
#   CLAUDE_EXTRA_FLAGS      - extra flags passed to claude (default: --print)
#   CODEX_PING_MESSAGE      - message to send (default: "oi")
#   CODEX_BIN               - path to codex binary (default: codex)

CLAUDE_PING_MESSAGE="${CLAUDE_PING_MESSAGE:-oi}"
CLAUDE_WORK_DIR="${CLAUDE_WORK_DIR:-/workspace}"
CLAUDE_BIN="${CLAUDE_BIN:-claude}"
CLAUDE_EXTRA_FLAGS="${CLAUDE_EXTRA_FLAGS:---print}"
CODEX_PING_MESSAGE="${CODEX_PING_MESSAGE:-oi}"
CODEX_BIN="${CODEX_BIN:-codex}"

ping_claude() {
  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Pinging claude with message: '${CLAUDE_PING_MESSAGE}'"
  # shellcheck disable=SC2086
  "${CLAUDE_BIN}" ${CLAUDE_EXTRA_FLAGS} "${CLAUDE_PING_MESSAGE}"
}

ping_codex() {
  if ! "${CODEX_BIN}" login status >/dev/null 2>&1; then
    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Codex is not logged in. Complete the device-login URL below."
    "${CODEX_BIN}" login --device-auth
  fi

  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Pinging codex with message: '${CODEX_PING_MESSAGE}'"
  "${CODEX_BIN}" exec --ephemeral --skip-git-repo-check --sandbox read-only "${CODEX_PING_MESSAGE}"
}

cd "${CLAUDE_WORK_DIR}"

ping_claude &
claude_pid=$!
ping_codex &
codex_pid=$!

claude_status=0
codex_status=0
wait "${claude_pid}" || claude_status=$?
wait "${codex_pid}" || codex_status=$?

if [ "${claude_status}" -ne 0 ] || [ "${codex_status}" -ne 0 ]; then
  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Failed: claude=${claude_status}, codex=${codex_status}." >&2
  exit 1
fi

echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Done."
