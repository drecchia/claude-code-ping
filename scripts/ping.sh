#!/usr/bin/env sh
set -eu

# ENV vars:
#   CLAUDE_CODE_OAUTH_TOKEN - OAuth token for headless auth (required)
#   CLAUDE_PING_MESSAGE     - message to send (default: "oi")
#   CLAUDE_WORK_DIR         - working directory for claude (default: /workspace)
#   CLAUDE_BIN              - path to claude binary (default: claude)
#   CLAUDE_EXTRA_FLAGS      - extra flags passed to claude (default: --print)
#   ENABLE_CLAUDE           - run the Claude ping (default: true)
#   CODEX_PING_MESSAGE      - message to send (default: "oi")
#   CODEX_BIN               - path to codex binary (default: codex)
#   CODEX_MODEL             - model passed to codex exec (default: gpt-5.6-luna)
#   ENABLE_CODEX            - run the Codex ping (default: true)

CLAUDE_PING_MESSAGE="${CLAUDE_PING_MESSAGE:-oi}"
CLAUDE_WORK_DIR="${CLAUDE_WORK_DIR:-/workspace}"
CLAUDE_BIN="${CLAUDE_BIN:-claude}"
CLAUDE_EXTRA_FLAGS="${CLAUDE_EXTRA_FLAGS:---print}"
ENABLE_CLAUDE="${ENABLE_CLAUDE:-true}"
CODEX_PING_MESSAGE="${CODEX_PING_MESSAGE:-oi}"
CODEX_BIN="${CODEX_BIN:-codex}"
CODEX_MODEL="${CODEX_MODEL:-gpt-5.6-luna}"
ENABLE_CODEX="${ENABLE_CODEX:-true}"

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
  "${CODEX_BIN}" exec --ephemeral --skip-git-repo-check --sandbox read-only --model "${CODEX_MODEL}" "${CODEX_PING_MESSAGE}"
}

cd "${CLAUDE_WORK_DIR}"

claude_pid=""
codex_pid=""

if [ "${ENABLE_CLAUDE}" = true ]; then
  ping_claude &
  claude_pid=$!
fi

if [ "${ENABLE_CODEX}" = true ]; then
  ping_codex &
  codex_pid=$!
fi

claude_status=0
codex_status=0
if [ -n "${claude_pid}" ]; then
  wait "${claude_pid}" || claude_status=$?
fi
if [ -n "${codex_pid}" ]; then
  wait "${codex_pid}" || codex_status=$?
fi

if [ "${claude_status}" -ne 0 ] || [ "${codex_status}" -ne 0 ]; then
  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Failed: claude=${claude_status}, codex=${codex_status}." >&2
  exit 1
fi

echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Done."
