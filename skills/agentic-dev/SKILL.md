---
name: agentic-dev
description: Autonomous, PR-based development loop against any Git provider (GitHub, Azure DevOps, or Gitea). Refine goals into a signed-off PLAN.md, then work autonomously in small PR-sized increments, watch CI to green after every push, and hand each PR to a human reviewer. Use when starting or executing any solution that should be built with the agentic PR workflow.
---

# Agentic Development Loop

A repeatable, provider-agnostic workflow for building software autonomously with an AI agent. The human sets direction and reviews PRs; the agent does the implementation in small, reviewable increments and never merges its own unreviewed work. The Git repository is the single source of truth — for the code, the plan, and the progress.

This skill is deliberately generic. Provider-specific command details (create repo, open PR, watch CI, merge, protect the main branch) live in `references/<provider>.md`. Read the one that matches the target provider **once** at the start of a session and reuse it.

## Operating principles

1. **Definition first, then autonomy.** Before touching code, turn the request into a signed-off `PLAN.md` (goals, non-goals, constraints, architecture, phased work-item checklist, acceptance criteria). After sign-off, execute autonomously — don't re-ask permission for steps the plan already covers.
2. **Everything goes through PRs.** Never commit to `main` directly. `main` is protected: PR + human review + passing required checks before merge.
3. **The human reviews; the agent iterates.** After CI is green, hand the PR over. Address review feedback with new commits on the same branch. Merge only after explicit approval. The agent never approves its own PR.
4. **CI is watched, not assumed.** After every push, poll the pipeline until it concludes. On failure: fetch logs, diagnose, fix, push, re-watch. Never call a PR ready with red or unknown CI.
5. **Small increments.** One coherent change per PR — a plan step, a feature, a fix. Big-bang PRs are hard to review and defeat the workflow.
6. **Verify before you push.** Reproduce the acceptance criteria locally (build, lint, tests, and — when there's a runnable surface — the actual behavior) before opening or updating a PR. CI is the gate, not the first place you discover breakage.

## Choosing the provider

Determine the provider once, at the start:

- If the repo already exists, detect it from the remote: `git remote -v` → `github.com` = GitHub, `dev.azure.com`/`visualstudio.com` = Azure DevOps, otherwise likely Gitea/self-hosted.
- If it's a new solution, ask the user which provider and org/project to use.

Then read the matching reference and use its commands throughout:

| Provider     | CLI            | Reference file                  |
|--------------|----------------|---------------------------------|
| GitHub       | `gh`           | `references/github.md`          |
| Azure DevOps | `az` (+ `azure-devops` ext) | `references/azure-devops.md` |
| Gitea        | `tea` + REST   | `references/gitea.md`           |

Verify the CLI is installed and authenticated before starting (each reference lists the check). If it isn't, ask the user to run the interactive login — don't try to script credentials.

## Phase 0 — Planning & goals refinement (once per solution)

The quality of everything downstream depends on this phase. Do not skip it.

1. **Interview for intent.** Extract, and where ambiguous ask about: the problem being solved, who it's for, hard constraints (stack, infra, deadlines, compliance), explicit non-goals, and what "done" looks like. Ask only the questions whose answers change the plan; fill the rest with sensible, stated defaults.
2. **Draft `PLAN.md`** from `templates/PLAN.template.md`. It must contain:
   - **Problem & goals** — what and why, in a few sentences.
   - **Non-goals** — what this explicitly won't do (prevents scope creep).
   - **Constraints & assumptions** — stack, infra, integrations, anything you assumed.
   - **Architecture sketch** — key components and how they fit; a diagram if it helps.
   - **Work-item roadmap** — an ordered, checkbox list of PR-sized increments. Each item is one PR. Keep them small and independently reviewable.
   - **Acceptance criteria** — per item and overall, how it will be verified.
3. **Get explicit sign-off** on `PLAN.md` before writing code. Refine until the user agrees. This is the last mandatory approval gate before autonomous execution.

`PLAN.md` is living: check items off as PRs merge, and amend it (in a PR) when scope changes. It travels in the repo so the plan and the code stay in sync and reviewable.

## Phase A — Repo bootstrap (once per solution)

1. **Create or confirm the repo** (see the provider reference). Prefer private unless told otherwise.
2. **Push the initial scaffold on `main` _before_ enabling protection:** `README.md`, `PLAN.md`, a `.gitignore`, a license if appropriate, and the CI workflow file(s). This first push is the only direct-to-`main` write allowed.
3. **Enable branch protection on `main`** (provider reference has the exact command): require a PR, ≥1 approving review, and the required status check (the `verify` pipeline) to pass. Disallow direct pushes.
4. **Establish CI conventions:**
   - A **`verify` pipeline** that runs on every PR and is the required check: lint + typecheck + tests + build. Keep it fast; it runs on every push.
   - **Pinned, reproducible toolchains** (container images or pinned action/tool versions) so builds are deterministic. Rebuild toolchain images only when the toolchain changes.
   - **Dependency caching** keyed on lockfiles to keep the loop tight.
   - **Secrets via the provider's secret store**, never hardcoded in workflows or code.
   - **Build artifacts** published to the provider (CI artifacts for builds, releases for tagged versions).

## Phase B — The development loop (repeat per work item)

```
pick the next unchecked PLAN.md item
  → git switch -c feat/<slug>        (or fix/, chore/, docs/)
  → implement the change
  → verify locally: build + lint + tests; drive the behavior if there's a runnable surface
  → commit (conventional-commits style) and push the branch
  → open a PR (base main), body referencing the PLAN.md item + acceptance criteria
  → WATCH CI until it concludes:
        green → continue
        red   → fetch logs, diagnose, fix, push, re-watch (loop)
  → tell the user the PR is ready: number, link, one-paragraph summary,
    what CI verified, and anything reviewers should focus on
  → address review comments with follow-up commits on the same branch (re-watch CI each push)
  → after explicit approval: merge (respect the repo's merge style; default squash)
  → git switch main && git pull
  → check the item off in PLAN.md (in the next PR, or a small docs PR)
```

### Watching CI in real time

After every push, poll the pipeline for the pushed branch/commit until it leaves the running/queued state. Use a background poll loop at a sensible interval (~20–30 s; most builds run minutes). On failure, fetch the failing job's logs, diagnose the root cause, fix, push, and re-watch. The exact commands (`gh run watch` / `gh pr checks --watch`, `az pipelines runs`, Gitea REST) are in each provider reference.

Never report a PR as ready, or a work item as done, without a concluded **green** run you actually observed.

## Verification & testing

- **Local gate before every push:** run the project's own test/lint/build. If the repo has a verification convention (a `verify` script, a `Makefile` target, the Claude Code `/verify` skill), use it.
- **Exercise the change, not just the tests.** When a change has a runnable surface (an endpoint, a CLI, a screen), drive that flow and observe the real behavior — tests passing is necessary, not sufficient.
- **CI mirrors local.** The `verify` pipeline should run the same checks so a green local run predicts a green CI run. If they diverge, fix the pipeline.
- **Tie tests to acceptance criteria.** Each PLAN.md item's acceptance criteria should map to something automated (a test) or clearly demonstrated in the PR description.

## Reporting to the user

- **PR ready:** number + link, one-paragraph summary, what CI verified, focus areas for the reviewer.
- **Blocked:** state exactly what's blocking (unfixable red CI, missing secret/runner, ambiguous requirement) and what you need to proceed. Don't spin silently.
- **Keep a visible trail:** PR descriptions reference the PLAN.md item; PLAN.md checkboxes track overall progress. Anyone can open the repo and see where things stand.

## Anti-patterns

- Pushing to `main`, self-approving, or merging without explicit human approval.
- Declaring work done without an observed, concluded, green pipeline run.
- One giant PR for an entire phase.
- Skipping Phase 0 and coding straight from a one-line request.
- Hardcoding secrets in workflows or code — use the provider's secret store.
- Rebuilding toolchain images on every run instead of pulling a pinned tag.
- Reporting CI as "should be fine" instead of watching it.
