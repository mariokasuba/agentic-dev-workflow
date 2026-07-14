# Provider reference — Gitea (self-hosted)

CLI: [`tea`](https://gitea.com/gitea/tea) for repo/PR state, plus the Gitea REST
API for branch protection and Actions (pipeline) polling, which `tea` covers only
partially. Set `GITEA_URL` (instance base URL) and `OWNER`/`REPO` for the snippets.

## Prerequisites

```bash
tea login list                       # must show the instance
tea login add                        # interactive — ask the user to run this if missing
```

A token with **repo + actions (read)** scope is needed for REST calls. `tea` stores one in
`~/.config/tea/config.yml`:

```bash
GITEA_TOKEN=$(tea login list -o simple | awk '{print $NF}')   # or read config.yml directly
```

## Phase A — Repo bootstrap

```bash
tea repo create --name <repo> --description "..." --private
# push scaffold (README, PLAN.md, .gitea/workflows/verify.yml, .gitignore) to main first
```

### Branch protection on `main` (REST — tea doesn't cover it)

```bash
curl -sf -X POST "$GITEA_URL/api/v1/repos/$OWNER/$REPO/branch_protections" \
  -H "Authorization: token $GITEA_TOKEN" -H "Content-Type: application/json" \
  -d '{"branch_name":"main","enable_push":false,"required_approvals":1,
       "enable_status_check":true,"status_check_contexts":["verify"]}'
```

`status_check_contexts` must match the job name in your workflow.

## CI conventions (Gitea Actions)

Workflows live in `.gitea/workflows/`. Syntax mirrors GitHub Actions. Use pinned
builder images and lockfile-keyed caching. Because many self-hosted runners are a
single serial instance, add `concurrency` + `cancel-in-progress` to every workflow.

## Phase B — PR flow

```bash
git switch -c feat/<slug>
# ...implement + verify locally...
git push -u origin feat/<slug>

# tea pr create; if it errors "local repository required" (a known bug on some
# mounts), create via REST instead:
jq -n --arg h "feat/<slug>" --arg t "feat: <summary>" \
      --arg body "Implements PLAN.md item «<item>»." \
  '{head:$h, base:"main", title:$t, body:$body}' | \
curl -sf -X POST -H "Authorization: token $GITEA_TOKEN" -H "Content-Type: application/json" \
  "$GITEA_URL/api/v1/repos/$OWNER/$REPO/pulls" -d @- | jq '{number, html_url}'
```

### Watch CI to green (REST poll)

```bash
# Latest runs (filter by head branch / commit)
curl -sf -H "Authorization: token $GITEA_TOKEN" \
  "$GITEA_URL/api/v1/repos/$OWNER/$REPO/actions/runs?limit=5" | \
  jq '.workflow_runs[] | {id, head_branch, status, conclusion}'

# On failure, fetch job logs:
curl -sf -H "Authorization: token $GITEA_TOKEN" \
  "$GITEA_URL/api/v1/repos/$OWNER/$REPO/actions/runs/<run_id>/jobs"
curl -sf -H "Authorization: token $GITEA_TOKEN" \
  "$GITEA_URL/api/v1/repos/$OWNER/$REPO/actions/jobs/<job_id>/logs"
```

Poll ~20–30 s in the background until the run leaves `in_progress`/`queued`.
If an endpoint 404s (version differences), fall back to the commit status API:
`/repos/$OWNER/$REPO/commits/<sha>/status`.

### Merge (only after human approval)

```bash
tea pr merge <n>       # respects repo merge style; the agent never self-approves
```

## Useful tea commands

```bash
tea pr ls / tea pr <n> / tea pr checkout <n>
tea pr approve <n> / tea pr reject <n>      # reviews — agent never self-approves
tea issues ls / tea issues create           # optional; PLAN.md is the source of truth here
tea release create --tag vX.Y.Z
tea notifications
```

## Common self-hosted gotchas

- **Internal CA / TLS:** Node-based actions (e.g. upload-artifact) fail with
  `unable to get local issuer certificate` because Node ignores the system CA
  store. Fix with `env: NODE_EXTRA_CA_CERTS: /etc/ssl/certs/ca-certificates.crt`
  (trust the CA — don't disable verification).
- **`actions/upload-artifact@v4`** may fail with `GHESNotSupportedError` on older
  Gitea; use `@v3`.
- **Executable bits** can be lost when committing from a Windows/WSL mount
  (`gradlew` lands `100644` → `Permission denied` on the runner). Fix with
  `git update-index --chmod=+x <file>`.
- **API vs SSH hosts** may differ on self-hosted instances — confirm both remotes.
- **Serial runner:** builds queue; use `concurrency`/`cancel-in-progress`.
