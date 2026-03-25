#!/usr/bin/env sh
set -eu

# ENV vars:
#   CLAUDE_CODE_OAUTH_TOKEN - OAuth token for headless auth (required)
#   CLAUDE_PING_MESSAGE     - message to send (default: "oi")
#   CLAUDE_WORK_DIR         - working directory for claude (default: /workspace)
#   CLAUDE_BIN              - path to claude binary (default: claude)
#   CLAUDE_EXTRA_FLAGS      - extra flags passed to claude (default: --print)

CLAUDE_PING_MESSAGE="${CLAUDE_PING_MESSAGE:-oi}"
CLAUDE_WORK_DIR="${CLAUDE_WORK_DIR:-/workspace}"
CLAUDE_BIN="${CLAUDE_BIN:-claude}"
CLAUDE_EXTRA_FLAGS="${CLAUDE_EXTRA_FLAGS:---print}"

echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Pinging claude with message: '${CLAUDE_PING_MESSAGE}'"

cd "${CLAUDE_WORK_DIR}"

# shellcheck disable=SC2086
"${CLAUDE_BIN}" ${CLAUDE_EXTRA_FLAGS} "${CLAUDE_PING_MESSAGE}"

echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Done."
