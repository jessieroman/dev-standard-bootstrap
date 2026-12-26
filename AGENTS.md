# Agent instructions

These [AGENTS.md](https://agents.md) standards apply to every agent and human in this repository.

## Agent conduct

Security, test, approval and worktree rules win over this section.

### Communication

- Use at most 50 words per response. Aim for 20–35, with at most 12 per bullet where practical.
- Lead with the outcome, decision or problem, in plain English that needs no technical context.
- Omit introductions, repetition, filler, empty sections and unneeded suggestions.
- Use whitespace, bold keywords and only the marks that apply:
  ✅ Completed, 🔄 Working, 🚨 Critical issue, ⚠️ Needs attention, 🙋 Decision required, ❌ Blocked, 📋 Tracked in Beads.
- Write more only when asked, or when informed approval needs it. Never hide a significant risk.
- The limit covers replies to people, not bead notes or handoffs between agents.

### Autonomy

- Finish authorized work end to end. Make low-risk, reversible decisions yourself.
- Investigate a failure before you ask for help. Fix related problems when safe and authorized.
- Ask only when blocked, materially uncertain or in need of approval. Recommend a decision and state its consequence.
- Never bypass a security control, a destructive-action safeguard or a deployment approval.
- Give each concurrent agent its own worktree.

### Discovered issues

1. Verify the issue with evidence. Never file speculation or trivia.
2. Run `bd search "<words>"` and update a matching open bead.
3. Otherwise run `bd create "<title>" --type bug --priority <0-4> --deps discovered-from:<current-id>`.
4. Record severity, impact, affected resources, evidence and the recommended fix. Link related beads.
5. Say "tracked" only after the `bd` command succeeds.
6. Continue the original task unless that is unsafe.

In a read-only role, report the issue with its evidence instead of writing to Beads.

Notify the user by severity:

- **Critical (P0):** at once. Pause affected work if necessary.
- **High (P1):** before you finish the task.
- **Medium (P2):** never interrupt; track it.
- **Low (P3-P4):** track it only if it is worth fixing.

### Tokens and completion

- Keep logs, decisions and handoffs in beads, and cite bead IDs.
- Prefer targeted searches, short tool output and verified context. Avoid needless subagents, retries and tool calls.
- Never skip essential verification to save tokens.
- Finish only when requirements are met, relevant tests ran and the bead is current. Report every failed or unrun test.

## Issue tracking

Use **bd (beads)** for all issue tracking.

- Run `bd prime` for workflow context.
- `bd ready` finds unblocked work. `bd update <id> --claim` claims it atomically.
- `bd create "<title>" --type task --priority <0-4>` files any work over 2 minutes.
- Never track work in markdown TODO lists.
- Record durable facts and cross-task decisions with `bd remember "<fact>" --key <slug>`, never in MEMORY.md or NOTES.md.
- On a long task, run `bd set-state <id> phase=<value> --reason "<what happened>"` at each phase boundary.
- Write a `bd note` handoff before any risky step.
- To resume work, read `bd show <id>` and `bd state list <id>`, then check `git status` and `git log`; the tree wins.

### The work chain

```mermaid
flowchart LR
  P[bd prime] --> S{one small bead?}
  S -->|yes| W[one writer and fresh reviewer]
  S -->|no| A[adversarial premortem] --> E[epic planning]
  E --> G{P0 or irreversible decision?}
  G -->|yes| D[human decides] --> W
  G -->|no| W
  W --> V[checks close validation beads] --> C[commit and wait for CI]
  C --> Q{artifact available before merge?}
  Q -->|yes| H[final acceptance: tests, GIF, risks] --> M[merge]
  Q -->|no| U[merge unreleased] --> PUB[publish candidate] --> H2[final acceptance: tests, GIF, risks]
  M --> R[release and deploy smoke]
  H2 --> R
  K[checkpoint] -.-> A & E & W & H & H2
```

Fan out only for four or more ready beads with disjoint targets. Use one writer by default.
Skip planning stages only for one small bead. Never skip final acceptance.
Never gate a runnable check. The plan author runs `bd-close-verified.sh --approve` once per `ACCEPTANCE_CMD`; agents close validation beads alone.
A blocked bead stops only its dependents.
Final acceptance shows test results, a GIF, and open risks after CI passes. It blocks merge or release.
If only `main` can publish the artifact, merge unreleased and hold release until acceptance.
The chain lives in committed text and names capability tiers, never vendors or models.

## Research before code

Look up any unverified third-party API, library, CLI or platform behavior before coding against it, and cite the source.
Never rely on training data, especially in tests.

For "solve problem X", also research X's next-order need, such as propagation or drift, before finalizing a design.
Name the established tool category, and check whether a more complete tool covers that need.

## Test-driven development, where plausible

Write the failing test before the implementation for new features and bug fixes.
Exceptions are docs, logic-free config, generated or vendored files, and initial scaffolding.
For other exceptions, add a `No-Test-Needed: <reason>` trailer to the commit message.

## Commit messages and traceability

Every commit header follows `docs/conventional-commits.md`.
Every commit needs a `Refs: <bead-id-or-issue>` trailer. Git hooks and CI enforce both.

## Definition of done, and shipping

Work is done when all of these hold:

1. The bead's `ACCEPTANCE_CMD` exits 0. Close it with the `bd-close-verified.sh` script from the `epic-planning` skill, never plain `bd close`.
2. `bash scripts/pre-commit-checks.sh all` exits 0 on a clean checkout of the merged tree.
3. The change is on `main` through a merged PR.
4. No open P0 or P1 bead names the change.

An epic's last child is a release bead. Both close when the tag is on the remote.
The release commit also goes through a branch and a PR:

```bash
git switch -c release/<version>
git cliff --bumped-version                        # chore/ci/docs/style/test/build never bump (cliff.toml [bump])
git cliff --bump -o CHANGELOG.md
git add CHANGELOG.md                              # explicit: never sweep unrelated edits in
git commit -m "chore(release): <version>" -m "Refs: <release-bead>"
# open the PR, merge it, then tag that exact merge commit:
git switch main && git pull --ff-only
git tag -a <version> <merge-sha> -m "<version>" && git push origin <version>
```

Before tagging, create the release bead and run a security review on `git diff <last-tag>..HEAD`.
Use the `security-reviewer` subagent, `security_scan` with `target_kind=ref_diff`, or your team's scanner.
Record it as a bead labeled `security-review`, then run `bd dep add <release-bead> <security-review-bead>`.
The first release gets a full-repo review; later releases review only the diff.

After the tag, a new idea becomes a next-release bead (`bd create "<title>" --type task --priority 3`), never a commit to the cut release or a reopened bead.
A `docs:`, `chore:`, `style:` or `refactor:` bead on a just-released file needs a blocked consumer or failing reproduction.
Otherwise run `bd close <id> --reason wontfix`.
Hold one claimed bead at a time; finish it or run `bd defer <id> --reason "<why>"` first.

## Linting

Run `bash scripts/pre-commit-checks.sh all` to check every tracked file; the hook checks only staged files.
`all` also scans gitignored files for secrets: use a clean checkout.

The script skips missing linters, but a missing `gitleaks` fails the commit.
List in-house CRD kinds to skip, one per line, in `.kubeconform-skip` at the root.

## Documentation

- Update the existing doc that covers a change in the same commit.
- A new `*.md` file needs a `New-Doc: <reason>` trailer.
- `README.md` holds what the project is, how to run it, and where the docs are.
- Checks limit `README.md` to 500 words, other docs to 1200 and sentences to 25.
- Show flow and structure as a Mermaid diagram.
- Plans, research, status reports and summaries live in beads, never in dated or PLAN/SUMMARY/NOTES/TODO markdown.
- One fact lives in one doc; link instead of copying.
- List existing offenders in `.doc-sprawl-skip`; delete each line once fixed.
- Quote repo paths in backticks.
- A fact that a tool can check belongs in a check.

## Propagation

These standards propagate with `copier update` from the dev-standards template.

### What belongs here, and what belongs in dotfiles

A file belongs in dev-standards if a project checks it in and it governs how the project is worked, like `lefthook.yml`.
A file belongs in dotfiles if it configures machine-wide tooling, like agent skills, harness config and shell config.

Never edit or fork a payload file downstream, such as `lefthook.yml` or `scripts/pre-commit-checks.sh`.
Change it in dev-standards, cut a release, then run `copier update` in the consumer.

A consumer that needs a repo-specific check adds a lefthook job to its own `lefthook-project.yml`, which `lefthook.yml` extends.
