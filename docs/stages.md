# Stages

```
context → definition → mockup → approve spec → plan → implement → evidence → approve PR → pr
```

| Stage | What happens |
|---|---|
| context | Reads the issue and explores the code with parallel explorers; estimates the risk. |
| definition | Writes the spec (outcome, scope, non-goals, acceptance scenarios, assumptions) and debates it: self-critique for low risk, an adversarial critic (Claude or an external model such as Codex) for high risk. |
| mockup | When the change has screens to decide (`mockup.when`: `auto` by default, `always` or `never`), a mockup of them in the project's look, with its states and invented data, published as a private claude.ai Artifact you open in the browser. You adjust it until it is right; in `full` it is made without asking. Skipped with a note otherwise. |
| approve spec (`gate_a`) | You approve the spec, and the mockup with it. With `spec.to_github`, a short version goes into the issue body, or a summary when it is longer than GitHub accepts. |
| plan | Architects propose small, verifiable items; the plan is debated the same way. |
| implement | Per item: implementer → the project's gates (format, lint, typecheck) and the tests the item touched → commit, with a log of every decision and correction. Once the change is complete, a single verification: the branch's gates and touched tests, each acceptance criterion's test run against the base's code to show it fails without the change (the mod puts the base's code in place and brings the branch back), and one review of the whole change (`review.reviewer`, and `review.final`'s skill unless the change is small). The stage ends only after both, on the code as committed. Then the full suite (locally, or left to CI). |
| evidence | Up to 5 screenshots of what changed. Starts the servers it needs on the run's own ports, and stops them afterwards. |
| approve PR (`gate_b`) | You approve opening the PR. **Probar localmente** starts the app on the run's ports first, so you try the change before approving. |
| pr | Pushes the run branch, opens a draft PR, watches CI, fixes failures within a budget, marks it ready when green. From the moment the PR opens, also while CI runs, it checks the PR's comments every 5 minutes (people's and bots' such as Codex) and fixes or answers each one. The same check reads where the review stands and shows the one thing before the merge, with who has to move: conflicts with the base, the merge queue (and its place there), CI failing, changes requested, comments left unanswered (open review threads whose last word is not yours, a reviewing bot's too, and the PR's conversation when its last word, bots aside, is not yours), CI running; then, with `config.review.gate`, the project's own review check (an AI review that leaves a check on the head commit): running or asked for, behind the head commit (commits after it, not re-reviewed: the person's call, approve anyway or ask again with `/wololo review`), or up to date; waiting on the reviewers asked; or ready to approve (nobody else asked, the person approves it themselves) or to merge; and whether the branch is behind its base. The run never asks the review to look again by itself: each run costs. `/wololo approve` approves the PR (the project's self-approve comment, or gh) and merges it into the merge queue or with the configured method; both commands work only when the person types them. When the run answers the review's findings it records how many it fixed and how many it argued (`pr.findings_triaged`). The card, the pane, the history and the app show it, and the app orders its review column by who has to move, you first. Then the run stays **in review**: changes the review asks for take the run back to implement (and evidence, which takes screenshots again only when the UI changed) and then to pr again, without asking Aprobar PR again, and the run ends when the PR merges (checked every 5 minutes while a session holds it), when the person ends it with `/wololo done`, or, if the PR is closed without merging, as the person decides. |

**Autonomy** is per project, and per run with `--full`, `--checkpoints` or `--guided`:

- **full** never asks, except for a blocking condition: something destructive, the spec contradicting the code, a test that would be deleted, an exhausted budget.
- **checkpoints** (the default) stops at the two gates.
- **guided** also asks at every relevant ambiguity.

What it decides on its own is recorded as an assumption, shown at the gates and in the PR.
