#!/usr/bin/env sh
set -eu

# ENV vars:
#   CLAUDE_SETUP_TOKEN   - long-lived token from `claude setup-token` (required)
#   CLAUDE_PING_MESSAGE  - message to send (default: "oi")
#   CLAUDE_WORK_DIR      - working directory for claude (default: /workspace)
#   CLAUDE_BIN           - path to claude binary (default: claude)
#   CLAUDE_EXTRA_FLAGS   - extra flags passed to claude (optional)

CLAUDE_PING_MESSAGE="${CLAUDE_PING_MESSAGE:-oi}"
CLAUDE_WORK_DIR="${CLAUDE_WORK_DIR:-/workspace}"
CLAUDE_BIN="${CLAUDE_BIN:-claude}"
CLAUDE_EXTRA_FLAGS="${CLAUDE_EXTRA_FLAGS:-}"

# Write credentials from env var so claude can authenticate headlessly.
# CLAUDE_SETUP_TOKEN is a long-lived token produced by `claude setup-token`.
if [ -n "${CLAUDE_SETUP_TOKEN:-}" ]; then
  mkdir -p "${HOME}/.claude"
  printf '{"claudeAiOauthToken":"%s"}' "${CLAUDE_SETUP_TOKEN}" > "${HOME}/.claude/.credentials.json"
  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Credentials written from CLAUDE_SETUP_TOKEN."
else
  echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] WARNING: CLAUDE_SETUP_TOKEN not set — relying on existing credentials."
fi

echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Pinging claude with message: '${CLAUDE_PING_MESSAGE}'"

cd "${CLAUDE_WORK_DIR}"

# shellcheck disable=SC2086
"${CLAUDE_BIN}" ${CLAUDE_EXTRA_FLAGS} "${CLAUDE_PING_MESSAGE}"

echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Done."
