# Provider reference — Azure DevOps

CLI: `az` with the **azure-devops** extension. Repos, PRs, and pipelines are all
driven through `az repos` / `az pipelines` / `az repos policy`.
Azure DevOps has no single "watch" command, so CI is **polled** (see below).
When a flag is rejected, check `az <group> <cmd> --help` — the extension's flags
shift between versions.

## Prerequisites

```bash
az extension add --name azure-devops        # once per machine
az login                                     # interactive; or: az devops login (paste a PAT on stdin)
az account show                              # confirm signed in
```

PAT scopes needed: **Code (Read & Write)**, **Build (Read & Execute)**, **Pull Request Threads**.
Set defaults so you can omit `--organization` / `--project`:

```bash
az devops configure --defaults \
  organization=https://dev.azure.com/<org> project="<project>"
```

Grab the repo id (a GUID) once — branch policies need it:

```bash
REPO_ID=$(az repos show --repository <repo> --query id -o tsv)
```

## Phase A — Repo bootstrap

```bash
az repos create --name <repo> --query remoteUrl -o tsv     # prints the clone URL
git remote add origin <remoteUrl>
git push -u origin main                                     # scaffold: README, PLAN.md, .gitignore, azure-pipelines.yml
```

The first scaffold push to `main` is the only allowed direct write.

### Create the pipeline, then require it

```bash
az pipelines create --name verify \
  --repository <repo> --repository-type tfsgit \
  --branch main --yml-path azure-pipelines.yml --skip-first-run true
PIPELINE_ID=$(az pipelines show --name verify --query id -o tsv)
```

### Branch policies on `main` (Azure's branch protection)

Azure enforces protection through **branch policies**, not a single toggle:

```bash
# Require ≥1 approving review (and reset approvals when new commits are pushed)
az repos policy approver-count create \
  --branch main --repository-id "$REPO_ID" \
  --blocking true --enabled true \
  --minimum-approver-count 1 --creator-vote-counts false --reset-on-source-push true

# Require the "verify" pipeline to pass (build validation = the required check)
az repos policy build create \
  --branch main --repository-id "$REPO_ID" \
  --blocking true --enabled true \
  --build-definition-id "$PIPELINE_ID" --display-name verify \
  --queue-on-source-update-only true --manual-queue-only false --valid-duration 0
```

With these two policies, `main` requires a PR, a review, and green CI — direct pushes are rejected.

## CI conventions (Azure Pipelines)

Pipeline lives in `azure-pipelines.yml` at the repo root:

```yaml
trigger: none                    # PR builds come from the branch policy, not push triggers
pr:
  branches: { include: [main] }
pool: { vmImage: ubuntu-latest }
steps:
  - task: NodeTool@0             # swap for your stack
    inputs: { versionSpec: '22.x' }
  - script: npm ci
    displayName: install
  - script: npm run lint && npm run typecheck && npm test && npm run build
    displayName: verify
```

- Secrets: pipeline variables marked secret, **variable groups**, or Azure Key Vault — never in YAML plaintext.
  `az pipelines variable create --name NAME --value V --secret true --pipeline-name verify`
- Caching: the `Cache@2` task keyed on your lockfile.
- Artifacts: `PublishBuildArtifacts@1` / `PublishPipelineArtifact@1`.

## Phase B — PR flow

```bash
git switch -c feat/<slug>
# ...implement + verify locally...
git push -u origin feat/<slug>

az repos pr create \
  --repository <repo> \
  --source-branch feat/<slug> --target-branch main \
  --title "feat: <summary>" \
  --description "Implements PLAN.md item «<item>»." --description "Acceptance: <criteria>." \
  --query pullRequestId -o tsv          # prints the PR id
```

(Repeat `--description` for multi-line bodies. Add `--auto-complete true` to merge automatically once policies pass — only if the human approves in advance.)

### Watch CI to green (poll — no native watch)

```bash
# Find the PR's build run for the source branch, then poll until it finishes
az pipelines runs list --branch refs/heads/feat/<slug> \
  --query "reverse(sort_by([].{id:id,status:status,result:result}, &id))[0]" -o json

# Poll one run until status == completed, then check result (succeeded/failed/canceled)
az pipelines runs show --id <run-id> --query "{status:status,result:result}" -o json

# On failure, inspect logs:
az pipelines runs show --id <run-id> --query "logs.url" -o tsv     # or open the run in the portal
```

Loop the `runs show` call every ~20–30 s in the background until `status` is `completed`; treat any `result` other than `succeeded` as a failure — fetch logs, fix, push, re-poll.

### Complete (merge) — only after human approval

```bash
az repos pr show --id <pr-id> --query "{status:status,reviewers:reviewers[].vote}" -o json  # confirm approval + green
az repos pr update --id <pr-id> --status completed \
  --squash true --delete-source-branch true \
  --merge-commit-message "feat: <summary> (PR #<pr-id>)"
```

The agent never votes to approve its own PR (`az repos pr set-vote --vote approve` is the human's action).

## Useful commands

```bash
az repos pr list --status active                       # open PRs
az repos pr show --id <n>                               # PR detail + reviewer votes
az repos pr reviewer list --id <n>
az pipelines runs list --branch refs/heads/<branch>     # CI runs for a branch
az boards work-item show --id <n>                        # optional; PLAN.md is the source of truth here
```
