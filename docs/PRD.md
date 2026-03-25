# PRD — Claude Code Ping (Working Time Window Initializer)

## Problem

Claude Code tracks accounting/session time only when actively used. There is no automated mechanism to "open" the working time window at the start of a shift. A scheduled ping is needed to initialize the session headlessly.

## Solution

A Kubernetes CronJob that runs `claude '<message>'` on a defined schedule. Authentication uses a long-lived token from `claude setup-token` (valid ~1 year), stored in a K8s Secret and injected into `~/.claude/.credentials.json` at runtime. No PVC or interactive login needed.

## Goals

- Fire a claude ping at a configurable schedule (e.g., 09:00 on weekdays)
- Run fully headless inside Kubernetes — no human intervention
- All config externalized via environment variables
- Log timestamp of each ping for auditability

## Non-Goals

- Does not interpret Claude's response
- Does not manage token rotation (setup-token lasts ~1 year; rotate manually)
- Does not handle multiple concurrent sessions

---

## Authentication Design

Claude Code uses **OAuth**, not an API key. It is tied to your claude.ai Pro/Max subscription.

```
claude setup-token
  └─ produces a long-lived token (~1 year)
       └─ stored in K8s Secret (CLAUDE_SETUP_TOKEN)
            └─ ping.sh writes it to ~/.claude/.credentials.json at pod startup
                 └─ claude CLI authenticates normally
```

> **Why not a PVC?** `setup-token` produces a static long-lived token — no refresh writes needed during the ping. A Secret is sufficient and simpler.

> **Why not a ConfigMap?** The token is a credential. Use a Secret so it is base64-stored and access-controlled by RBAC.

---

## Environment Variables

| Variable              | Source    | Default          | Description                                           |
|-----------------------|-----------|------------------|-------------------------------------------------------|
| `CLAUDE_SETUP_TOKEN`  | Secret    | —                | Long-lived token from `claude setup-token` (required) |
| `CLAUDE_PING_MESSAGE` | ConfigMap | `oi`             | Message sent to claude to open the session            |
| `CLAUDE_WORK_DIR`     | ConfigMap | `/workspace`     | Working directory when running claude                 |
| `CLAUDE_BIN`          | ConfigMap | `claude`         | Path to claude binary inside the container            |
| `CLAUDE_EXTRA_FLAGS`  | ConfigMap | _(empty)_        | Extra CLI flags forwarded to claude                   |

CronJob schedule and timezone are set directly in `k8s/cronjob.yaml`.

---

## File Structure

```
.
├── Dockerfile                       # builds image with claude CLI
├── docs/
│   └── PRD.md                       # this file
├── k8s/
│   ├── kustomization.yaml           # kustomize entry point
│   ├── configmap.yaml               # non-sensitive env vars
│   ├── scripts-configmap.yaml       # ping.sh mounted into pod at /scripts
│   ├── secret.yaml                  # CLAUDE_SETUP_TOKEN template
│   └── cronjob.yaml                 # CronJob definition
└── scripts/
    └── ping.sh                      # standalone script (local dev / CI)
```

---

## Deployment

### 1. Generate the setup token (once, on any logged-in machine)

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
  --from-literal=CLAUDE_SETUP_TOKEN=<token-from-step-1> \
  --dry-run=client -o yaml | kubectl apply -f -
```

### Trigger manually

```sh
kubectl create job --from=cronjob/claude-ping manual-ping -n claude-ping
```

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
RUN npm install -g @anthropic-ai/claude-code
# docker build -t drecchia/claude-ping:latest .
# docker push drecchia/claude-ping:latest
```

---

## Observability

- Each run logs `[<ISO timestamp>] Credentials written...` and `[<ISO timestamp>] Done.`
- Job history: 3 successful + 3 failed retained by default
- `concurrencyPolicy: Forbid` prevents overlapping runs
