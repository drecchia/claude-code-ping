# PRD — Claude Code and Codex Ping (Working Time Window Initializer)

## Problem

Claude Code and Codex track usage only when actively used. A scheduled ping opens both working windows at the start of a shift.

## Solution

A Kubernetes CronJob that runs `claude '<message>'` and `codex exec '<message>'` on a defined schedule. Claude uses a long-lived token from `claude setup-token`; Codex uses a one-time ChatGPT device login persisted on a PVC.

## Goals

- Fire Claude and Codex pings at a configurable schedule (e.g., 09:00 on weekdays)
- Let each ping run independently so an authentication failure in one does not block the other
- All config externalized via environment variables
- Log timestamp of each ping for auditability

## Non-Goals

- Does not interpret Claude's response
- Does not manage token rotation (setup-token lasts ~1 year; rotate manually)
- Does not handle multiple concurrent sessions

---

## Authentication Design

Claude Code uses OAuth through `CLAUDE_CODE_OAUTH_TOKEN`. Codex uses the ChatGPT subscription login flow, never `OPENAI_API_KEY`.

```
Claude setup-token
  └─ Secret → CLAUDE_CODE_OAUTH_TOKEN → claude CLI

codex login --device-auth (once)
  └─ URL in Job logs → ChatGPT login → PVC at /root/.codex → codex exec
```

> **Why a PVC?** Claude does not need one, but Codex's device-login credentials must survive the first Job.

> **Why not a ConfigMap?** The token is a credential. Use a Secret so it is base64-stored and access-controlled by RBAC.

---

## Environment Variables

| Variable              | Source    | Default          | Description                                           |
|-----------------------|-----------|------------------|-------------------------------------------------------|
| `CLAUDE_CODE_OAUTH_TOKEN` | Secret | — | Long-lived token from `claude setup-token` (required) |
| `CLAUDE_PING_MESSAGE` | ConfigMap | `oi`             | Message sent to claude to open the session            |
| `CLAUDE_WORK_DIR`     | ConfigMap | `/workspace`     | Working directory when running claude                 |
| `CLAUDE_BIN`          | ConfigMap | `claude`         | Path to claude binary inside the container            |
| `CLAUDE_EXTRA_FLAGS`  | ConfigMap | _(empty)_        | Extra CLI flags forwarded to claude                   |
| `ENABLE_CLAUDE`       | ConfigMap | `true`           | Set `false` to disable Claude                         |
| `CODEX_PING_MESSAGE` | ConfigMap | `oi`             | Message sent to codex                                 |
| `CODEX_BIN`          | ConfigMap | `codex`          | Path to codex binary                                  |
| `ENABLE_CODEX`        | ConfigMap | `true`           | Set `false` to disable Codex                          |

CronJob schedule and timezone are set directly in `k8s/cronjob.yaml`.

---

## File Structure

```
.
├── Dockerfile                       # builds image with Claude and Codex CLIs
├── docs/
│   └── PRD.md                       # this file
├── k8s/
│   ├── kustomization.yaml           # kustomize entry point
│   ├── configmap.yaml               # non-sensitive env vars
│   ├── scripts-configmap.yaml       # ping.sh mounted into pod at /scripts
│   ├── secret.yaml                  # CLAUDE_SETUP_TOKEN template
│   ├── codex-auth-pvc.yaml          # persists Codex login credentials
│   └── cronjob.yaml                 # CronJob definition
└── scripts/
    └── ping.sh                      # standalone script (local dev / CI)
```

---

## Deployment

### 1. Generate the Claude setup token (once, on any logged-in machine)

```sh
claude setup-token
# Copy the output token (sk-ant-...)
```

### 2. Create namespace and apply resources

```sh
kubectl create namespace claude-ping
kubectl apply -k k8s/
```

### 3. Inject the token into the Secret

```sh
kubectl create secret generic claude-ping-secret \
  --namespace=claude-ping \
  --from-literal=CLAUDE_CODE_OAUTH_TOKEN=<token-from-step-1> \
  --dry-run=client -o yaml | kubectl apply -f -
```

### Trigger manually

```sh
kubectl create job --from=cronjob/claude-ping manual-ping -n claude-ping
```

On the first run, follow the Codex device-login URL from the Job logs. The login is stored in the PVC and later runs need no interaction.

### Check logs

```sh
kubectl logs -n claude-ping -l app=claude-ping --tail=50
```

### Change schedule

```sh
kubectl patch cronjob claude-ping -n claude-ping \
  --type='json' \
  -p='[{"op":"replace","path":"/spec/schedule","value":"0 8 * * 1-5"}]'
```

---

## Token Rotation

`setup-token` tokens expire in approximately 1 year. To rotate:

```sh
claude setup-token   # generates a new token
kubectl create secret generic claude-ping-secret \
  --namespace=claude-ping \
  --from-literal=CLAUDE_SETUP_TOKEN=<new-token> \
  --dry-run=client -o yaml | kubectl apply -f -
```

---

## Container Image

The image must have the `claude` CLI available:

```dockerfile
FROM node:20-alpine
RUN npm install -g @anthropic-ai/claude-code @openai/codex
# docker build -t drecchia/claude-ping:latest .
# docker push drecchia/claude-ping:latest
```

---

## Observability

- Each run logs distinct Claude and Codex ping events, then their combined result.
- Job history: 3 successful + 3 failed retained by default
- `concurrencyPolicy: Forbid` prevents overlapping runs
