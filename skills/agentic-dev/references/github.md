# Provider reference — GitHub

CLI: [`gh`](https://cli.github.com/). All commands below assume `gh` is installed and authenticated.
CLI flags evolve between versions — when a flag is rejected, check `gh <cmd> --help` rather than guessing.

## Prerequisites

```bash
gh auth status              # must show a logged-in account with repo + workflow scopes
gh auth login               # interactive — ask the user to run this if not logged in
```

Set the working repo so you can omit `--repo` (inside a clone this is automatic):

```bash
gh repo set-default <owner>/<repo>
```

## Phase A — Repo bootstrap

```bash
# Create (private) and clone in one step
gh repo create <owner>/<repo> --private --description "..." --clone
# ...or turn an existing local dir into a repo
gh repo create <owner>/<repo> --private --source=. --push
```

First push of the scaffold goes straight to `main` (README, PLAN.md, .gitignore, LICENSE, .github/workflows/verify.yml) — the only allowed direct-to-main write.

### Branch protection on `main`

Requires admin on the repo. Rulesets are the modern path; classic branch protection also works:

```bash
# Classic protection: require a PR, 1 review, and the "verify" status check
gh api -X PUT repos/<owner>/<repo>/branches/main/protection \
  -H "Accept: application/vnd.github+json" \
  -f 'required_pull_request_reviews[required_approving_review_count]=1' \
  -f 'required_status_checks[strict]=true' \
  -f 'required_status_checks[contexts][]=verify' \
  -f 'enforce_admins=true' \
  -F 'restrictions=null'
```

The `contexts` entry must match the **job name** shown in the Checks tab (here `verify`). Adjust to your workflow's job/check name.

## CI conventions (GitHub Actions)

Workflows live in `.github/workflows/`. The required PR check:

```yaml
# .github/workflows/verify.yml
name: verify
on:
  pull_request:
    branches: [main]
concurrency:
  group: verify-${{ github.ref }}
  cancel-in-progress: true
jobs:
  verify:                       # <- this job name is the required status check
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4        # swap for your stack's setup action
        with: { node-version: 22, cache: npm }
      - run: npm ci
      - run: npm run lint
      - run: npm run typecheck
      - run: npm test
      - run: npm run build
```

- Pin action versions (`@v4`, not `@main`); pin toolchain images by digest for full reproducibility.
- Use the built-in `cache:` inputs or `actions/cache@v4` keyed on lockfiles.
- Secrets: `Settings → Secrets and variables → Actions`, referenced as `${{ secrets.NAME }}`. Set via CLI: `gh secret set NAME`.
- Artifacts: `actions/upload-artifact@v4`; releases: `gh release create vX.Y.Z ./dist/*`.

## Phase B — PR flow

```bash
git switch -c feat/<slug>
# ...implement + verify locally...
git push -u origin feat/<slug>

gh pr create --base main --head feat/<slug> \
  --title "feat: <summary>" \
  --body "Implements PLAN.md item «<item>». Acceptance: <criteria>."
```

### Watch CI to green

```bash
gh pr checks <pr-number> --watch          # blocks until all checks conclude, non-zero exit on failure
# or, by run:
gh run list --branch feat/<slug> --limit 5
gh run watch <run-id> --exit-status       # streams; exits non-zero on failure
gh run view <run-id> --log-failed         # logs of only the failed steps
```

On failure: read `--log-failed`, fix, push, re-watch.

### Merge (only after human approval)

```bash
gh pr view <pr-number>                     # confirm APPROVED review + green checks
gh pr merge <pr-number> --squash --delete-branch
```

Never `gh pr review --approve` your own PR. The agent may `--comment` for status, never approve.

## Useful commands

```bash
gh pr list                       # open PRs
gh pr view <n> --comments        # read review feedback
gh pr checkout <n>               # check out a PR branch
gh issue list / gh issue create  # optional issue tracking (PLAN.md is the source of truth here)
gh release create vX.Y.Z         # publish a release
```
