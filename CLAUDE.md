# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this project does

Runs `claude '<message>'` on a Kubernetes CronJob to initialize the Claude Code working time window on a schedule. Auth is headless via `claude setup-token` (OAuth, not API key).

## Build & deploy

```sh
# Build and push image
docker build -t drecchia/claude-ping:latest .
docker push drecchia/claude-ping:latest

# Apply all K8s resources
kubectl create namespace claude-ping
kubectl apply -k k8s/

# Inject the long-lived token (generated via `claude setup-token`)
kubectl create secret generic claude-ping-secret \
  --namespace=claude-ping \
  --from-literal=CLAUDE_CODE_OAUTH_TOKEN=<token> \
  --dry-run=client -o yaml | kubectl apply -f -

# Trigger a manual run
kubectl create job --from=cronjob/claude-ping manual-ping -n claude-ping

# Check logs
kubectl logs -n claude-ping -l app=claude-ping --tail=50
```

## Architecture

The script (`scripts/ping.sh`) is the single entrypoint. It:
1. Writes `CLAUDE_SETUP_TOKEN` to `~/.claude/.credentials.json` so the claude CLI can authenticate headlessly
2. Calls `claude $CLAUDE_EXTRA_FLAGS "$CLAUDE_PING_MESSAGE"` from `$CLAUDE_WORK_DIR`

The same script is embedded verbatim in `k8s/scripts-configmap.yaml` (mounted as a volume into the pod). **Keep both in sync when editing.**

K8s resources are managed via kustomize (`k8s/kustomization.yaml`). Non-sensitive env vars go in `k8s/configmap.yaml`; the token goes in `k8s/secret.yaml` / the Secret created imperatively above.

## Key design decisions

- **No PVC**: `setup-token` produces a static long-lived token — no refresh writes to disk during the ping, so a Secret is sufficient.
- **No API key**: Claude Code uses OAuth tied to a claude.ai Pro/Max subscription. `ANTHROPIC_API_KEY` is irrelevant here.
- **Auth token**: injected via `CLAUDE_CODE_OAUTH_TOKEN` env var (read natively by the claude CLI). No credentials file is written at runtime.
- **Non-interactive**: `--print` flag is the default in `CLAUDE_EXTRA_FLAGS` to prevent the CLI from entering interactive mode.
- **Schedule**: set in `k8s/cronjob.yaml` (`spec.schedule` / `spec.timeZone`), not in a ConfigMap. Patch directly or edit the file.
