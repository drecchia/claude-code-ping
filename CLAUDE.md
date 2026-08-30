# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this project does

Runs Claude and Codex pings in one Kubernetes CronJob to initialize their working time windows. Claude uses `claude setup-token`; Codex uses a one-time ChatGPT device login stored on a PVC.

## Build & deploy

```sh
# Build and push image
docker build -t drecchia/claude-ping:latest -t "drecchia/claude-ping:$(cat VERSION)" .
docker push drecchia/claude-ping:latest
docker push "drecchia/claude-ping:$(cat VERSION)"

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
1. Calls `claude $CLAUDE_EXTRA_FLAGS "$CLAUDE_PING_MESSAGE"` from `$CLAUDE_WORK_DIR`
2. Independently performs `codex login --device-auth` only when no Codex login is stored, then calls `codex exec`. Both processes are awaited before the Job result is reported.

The same script is embedded verbatim in `k8s/scripts-configmap.yaml` (mounted as a volume into the pod). **Keep both in sync when editing.**

K8s resources are managed via kustomize (`k8s/kustomization.yaml`). Non-sensitive env vars go in `k8s/configmap.yaml`; the Claude token goes in `k8s/secret.yaml`; `k8s/codex-auth-pvc.yaml` persists the Codex login.

## Key design decisions

- **PVC only for Codex**: Claude's static setup token stays in a Secret. Codex's device-login credentials must survive the first Job, so they are mounted at `/root/.codex` from a 64Mi PVC.
- **No API key**: Claude Code uses OAuth tied to a claude.ai Pro/Max subscription. `ANTHROPIC_API_KEY` is irrelevant here.
- **Auth token**: injected via `CLAUDE_CODE_OAUTH_TOKEN` env var (read natively by the claude CLI). No credentials file is written at runtime.
- **Non-interactive**: `--print` flag is the default in `CLAUDE_EXTRA_FLAGS` to prevent the CLI from entering interactive mode.
- **Independent toggles**: set `ENABLE_CLAUDE` or `ENABLE_CODEX` to `false` in `k8s/configmap.yaml` to run only the other CLI.
- **Schedule**: set in `k8s/cronjob.yaml` (`spec.schedule` / `spec.timeZone`), not in a ConfigMap. Patch directly or edit the file.
