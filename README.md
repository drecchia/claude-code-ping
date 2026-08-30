# claude-code-ping

Kubernetes CronJob that pings Claude Code and Codex on a schedule to initialize their working time windows.

For deployment and operations, see [the usage guide](docs/USAGE.md).

## How it works

The job fires `claude 'oi'` and `codex exec 'oi'` at the configured time. Claude authenticates with its setup token; Codex uses a one-time ChatGPT device login. Both processes start independently in the same Job: a login or ping failure in one does not prevent the other from running.

Authentication uses a long-lived Claude token in a K8s Secret. On the first Codex run, `codex login --device-auth` prints a URL in the Job logs; complete it with the ChatGPT account that has Codex access. The resulting Codex credentials live in a small PVC, so later runs are non-interactive. No `OPENAI_API_KEY` is used.

```
CronJob (schedule)
  └─ Pod
       ├─ Secret → CLAUDE_CODE_OAUTH_TOKEN
       ├─ PVC → Codex login credentials
       ├─ ConfigMap → env vars (messages, bin paths, flags)
       └─ ping.sh → runs claude --print and codex exec in parallel
```

## Prerequisites

- Kubernetes cluster (1.27+ for `timeZone` support)
- `kubectl` + `kustomize`
- Docker Hub account (`drecchia/claude-ping`)
- A Kubernetes StorageClass that can provision a 64Mi PVC
- Claude Code installed locally with an active Pro/Max subscription
- ChatGPT account with Codex access

## Quick start

**1. Build and push the image**

```sh
docker build -t drecchia/claude-ping:latest -t "drecchia/claude-ping:$(cat VERSION)" .
docker push drecchia/claude-ping:latest
docker push "drecchia/claude-ping:$(cat VERSION)"
```

**2. Generate a long-lived token**

On any machine where you are logged into Claude Code:

```sh
claude setup-token
# Copy the output token (sk-ant-...)
```

**3. Deploy**

```sh
kubectl create namespace claude-ping
kubectl apply -k k8s/

kubectl create secret generic claude-ping-secret \
  --namespace=claude-ping \
  --from-literal=CLAUDE_CODE_OAUTH_TOKEN=<token> \
  --dry-run=client -o yaml | kubectl apply -f -
```

Done. The CronJob will fire on the next scheduled run.

**First Codex login**

Trigger a job and watch its logs. When the device-login URL appears, open it and finish the ChatGPT login. The job then stores Codex credentials in the PVC for later runs.

```sh
kubectl create job --from=cronjob/claude-ping codex-login -n claude-ping
kubectl logs -n claude-ping -f job/codex-login
```

## Configuration

Non-sensitive values live in `k8s/configmap.yaml`:

| Variable              | Default      | Description                          |
|-----------------------|--------------|--------------------------------------|
| `CLAUDE_PING_MESSAGE` | `oi`         | Message sent to claude               |
| `CLAUDE_WORK_DIR`     | `/workspace` | Working directory inside the pod     |
| `CLAUDE_BIN`          | `claude`     | Path to the claude binary            |
| `CLAUDE_EXTRA_FLAGS`  | `--print`    | Extra flags forwarded to claude      |
| `ENABLE_CLAUDE`       | `true`       | Set `false` to disable Claude        |
| `CODEX_PING_MESSAGE`  | `oi`         | Message sent to codex                |
| `CODEX_BIN`           | `codex`      | Path to codex binary                 |
| `ENABLE_CODEX`        | `true`       | Set `false` to disable Codex         |

Schedule and timezone are set in `k8s/cronjob.yaml` (`spec.schedule` / `spec.timeZone`).

## Operations

**Trigger manually**
```sh
kubectl create job --from=cronjob/claude-ping manual-ping -n claude-ping
```

**Check logs**
```sh
kubectl logs -n claude-ping -l app=claude-ping --tail=50
```

**Change schedule**
```sh
kubectl patch cronjob claude-ping -n claude-ping \
  --type='json' \
  -p='[{"op":"replace","path":"/spec/schedule","value":"0 8 * * 1-5"}]'
```

**Rotate token** (yearly)
```sh
claude setup-token
kubectl create secret generic claude-ping-secret \
  --namespace=claude-ping \
  --from-literal=CLAUDE_CODE_OAUTH_TOKEN=<new-token> \
  --dry-run=client -o yaml | kubectl apply -f -
```

## File structure

```
.
├── Dockerfile                    # node:20-alpine + Claude and Codex CLIs
├── scripts/
│   └── ping.sh                   # entrypoint (local dev / CI)
├── k8s/
│   ├── kustomization.yaml
│   ├── configmap.yaml            # env vars
│   ├── scripts-configmap.yaml    # ping.sh as ConfigMap volume
│   ├── secret.yaml               # CLAUDE_CODE_OAUTH_TOKEN template
│   ├── codex-auth-pvc.yaml       # persistent Codex login credentials
│   └── cronjob.yaml              # CronJob definition
└── docs/
    └── PRD.md                    # full design doc
```

## Why not an API key?

Claude Code authenticates via OAuth (your claude.ai account), not an API key. `claude setup-token` produces a headless-friendly OAuth token scoped to your subscription — no per-token billing, no separate API plan needed.
