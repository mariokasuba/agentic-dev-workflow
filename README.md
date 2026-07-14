# Agentic Development Workflow

A reusable, provider-agnostic way to build software with an AI agent: refine goals
into a signed-off plan, then let the agent execute autonomously in small,
reviewable pull requests — watching CI to green after every push and handing each
PR to a human for review. The Git repository is the single source of truth for the
code, the plan, and the progress.

It works with **GitHub**, **Azure DevOps**, or **Gitea**. Distributed as a plain
[Claude Code skill](https://docs.claude.com/en/docs/claude-code/skills) you drop
into your skills directory — no plugin or marketplace required.

## What you get

- **Phase 0 — Planning & goals refinement.** The agent interviews for intent and
  produces a `PLAN.md` (goals, non-goals, constraints, architecture, a PR-sized
  work-item roadmap, acceptance criteria) that you sign off before any code.
- **Git-backed work items.** `PLAN.md` lives in the repo; each roadmap item is one
  PR, checked off as it merges. Plan and code stay in sync and reviewable.
- **Automatic PR management.** Branch → implement → verify → PR → merge, via the
  provider's CLI (`gh`, `az`, or `tea`).
- **Testing & verification.** Local build/lint/test gate before every push; a
  `verify` pipeline is the required check; the agent watches CI to green and never
  reports a PR ready on red or unknown CI.
- **Iterative development.** Small increments, human review as the single approval
  gate, follow-up commits to address feedback.

## Install

```bash
git clone <this-repo> agentic-dev-workflow
cd agentic-dev-workflow
./install.sh          # copies the skill into ~/.claude/skills/agentic-dev
# or:  ./install.sh --link   (symlink, so `git pull` updates the skill in place)
```

Or install manually — copy `skills/agentic-dev/` into `~/.claude/skills/`.

Verify it's picked up: start Claude Code and ask it to *"use the agentic-dev
workflow to build …"*, or type `/agentic-dev`.

## Prerequisites (per provider)

Install and authenticate the CLI for whichever provider you use — the skill checks
this before starting and asks you to log in interactively if needed:

| Provider     | CLI to install & authenticate                                        |
|--------------|----------------------------------------------------------------------|
| GitHub       | [`gh`](https://cli.github.com/) — `gh auth login`                    |
| Azure DevOps | `az` + `az extension add --name azure-devops` — `az login`           |
| Gitea        | [`tea`](https://gitea.com/gitea/tea) — `tea login add`               |

You'll also need permission to create repos and set branch protection / policies in
the target org or project.

## How to use it

1. Tell the agent what you want to build and which provider/org to use.
2. It drafts `PLAN.md` and refines it with you until you sign off.
3. It bootstraps the repo (scaffold + CI + branch protection) and then works the
   roadmap one PR at a time, watching CI after each push.
4. **You review PRs.** Approve to merge; leave comments to iterate. That's the only
   recurring human touchpoint.

## Repository layout

```
skills/agentic-dev/
  SKILL.md                 # the workflow: principles, phases, the PR loop
  references/
    github.md              # gh commands: repo, PR, watch CI, protection, merge
    azure-devops.md        # az repos/pipelines/policy equivalents
    gitea.md               # tea + REST, plus self-hosted gotchas
templates/
  PLAN.template.md         # the plan the agent fills in during Phase 0
install.sh                 # copy or symlink the skill into ~/.claude/skills
```

## Customizing for your team

- Fork and edit `SKILL.md` to encode team conventions (commit style, review rules,
  required checks, merge strategy).
- Add a provider reference or extend one with your org's CI/toolchain specifics.
- Adjust `PLAN.template.md` to match how your team scopes work.

## Notes

- The skill never merges or self-approves — a human approval is always required.
- Secrets always go through the provider's secret store, never into code or CI YAML.
- CLI flags drift between versions; the references tell the agent to fall back to
  `--help` when a flag is rejected.
