# Usage guide

This CronJob starts independent Claude Code and Codex pings on a schedule. It can run either one or both.

## Requirements

- Kubernetes 1.27+ and `kubectl`.
- A default StorageClass able to provision a 64Mi `ReadWriteOnce` PVC (needed for Codex login persistence).
- Docker registry access for `drecchia/claude-ping`, or change the image in `k8s/cronjob.yaml`.
- A Claude Code subscription and setup token when Claude is enabled.
- A ChatGPT account with Codex access when Codex is enabled.

## Deploy

Build and push the image:

```sh
docker build -t drecchia/claude-ping:latest -t "drecchia/claude-ping:$(cat VERSION)" .
docker push drecchia/claude-ping:latest
docker push "drecchia/claude-ping:$(cat VERSION)"
```

Create the namespace and apply the manifests:

```sh
kubectl create namespace claude-ping
kubectl apply -k k8s/
```

If Claude is enabled, generate a setup token on a logged-in machine and store it in Kubernetes. Do not commit this token.

```sh
claude setup-token

kubectl create secret generic claude-ping-secret \
  --namespace=claude-ping \
  --from-literal=CLAUDE_CODE_OAUTH_TOKEN=<token> \
  --dry-run=client -o yaml | kubectl apply -f -
```

## First Codex login

Codex has no API key in this project. The first Job prints a device-login URL; open it, sign in with ChatGPT, and wait for the Job to finish. Its credentials are saved in the `claude-ping-codex-auth` PVC for later runs.

```sh
kubectl create job --from=cronjob/claude-ping codex-login -n claude-ping
kubectl logs -n claude-ping -f job/codex-login
```

If `ENABLE_CODEX` is `false`, this step is unnecessary.

## Choose what runs

Edit `k8s/configmap.yaml`, then reapply the manifests:

```sh
kubectl apply -k k8s/
```

| Mode | `ENABLE_CLAUDE` | `ENABLE_CODEX` |
|---|---:|---:|
| Both | `true` | `true` |
| Claude only | `true` | `false` |
| Codex only | `false` | `true` |

The two enabled processes start independently. A failed Claude authentication does not stop Codex from running, and vice versa. The Job reports failure only after both enabled processes have finished.

> The Codex PVC remains part of the base manifest even in Claude-only mode. A cluster without a usable StorageClass needs a Claude-only Kustomize overlay before it can schedule the Pod.

## Configure messages and schedule

Set messages and enable flags in `k8s/configmap.yaml`:

```yaml
data:
  CLAUDE_PING_MESSAGE: "oi"
  ENABLE_CLAUDE: "true"
  CODEX_PING_MESSAGE: "oi"
  ENABLE_CODEX: "true"
```

Set the schedule and timezone in `k8s/cronjob.yaml`. The checked-in configuration runs every day at 07:00 in `America/Sao_Paulo`:

```yaml
spec:
  schedule: "0 7 * * *"
  timeZone: "America/Sao_Paulo"
```

For weekdays at 09:00, use `schedule: "0 9 * * 1-5"`.

## Run and inspect

Run a one-off Job:

```sh
kubectl create job --from=cronjob/claude-ping manual-ping -n claude-ping
kubectl logs -n claude-ping -f job/manual-ping
```

Inspect the CronJob, recent Jobs, and persistent Codex login volume:

```sh
kubectl get cronjob,jobs -n claude-ping
kubectl get pvc claude-ping-codex-auth -n claude-ping
kubectl logs -n claude-ping -l app=claude-ping --tail=50
```

## Maintenance

Rotate the Claude token by running `claude setup-token` again and repeating the Secret command from the deploy section.

To sign Codex in with a different account, delete its saved credentials, then repeat the first-login procedure:

```sh
kubectl delete pvc claude-ping-codex-auth -n claude-ping
kubectl apply -k k8s/
```

Deleting the PVC permanently removes the saved Codex login. It does not affect the Claude Secret.
