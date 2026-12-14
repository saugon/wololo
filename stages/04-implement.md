# Stage 4: implement

Goal: every plan item implemented, past its gates and its tests, and committed on the run's branch, with its record in `run_dir/log.md`; then the complete change verified once, against the base, and reviewed once.

Each item is cheap: implement, the project's gates and the item's own tests, commit. No verifier or reviewer runs per item: the change is checked once it is complete (**The complete change**, below), which is where a reviewer sees the whole of it and a test is shown to fail without it.

`event stage.entered {stage: "implement"}`. Then, for each item `n`, in order:

1. **Start it.** `event item.started {n, title}`. When this attempt throws away the previous attempt's design, add `reversal: true`.
2. **Implement.** Spawn `config.project_agents.implementer`, or `wololo:implementer`. Give it:
   - the item;
   - the paths to `spec.md` and `plan.md`;
   - for an item that builds a screen, the path of the mockup file it follows: the screen matches it (layout, states, texts), with the project's real components;
   - the failures of the previous attempt, if any;
   - the work-tree preamble from SKILL.md, and the reminder that it does not commit.

   **Another attempt at the same item** (failing gates or tests) goes to the same implementer: continue it with `SendMessage` and the failures **verbatim**, instead of spawning a new one that reads every file again. Spawn a new one only when that agent is gone or the attempt throws its design away (`reversal: true`).
3. **Gates and tests.** Call `mcp__wololo__tests {scope: "item"}`. It returns:
   - `gates`: the project's cheap checks (`config.gates.item`: format, lint, typecheck, a migration check) on the files not committed yet;
   - the test files this item created or changed, the ones not committed yet, and the `commands` that run them;
   - the files no configured command covers (`unmatched`).

   Run them yourself, no agent: each command exactly as written, from the work tree, in the foreground with its output redirected to a file in `logs_dir` (a command piped into `tail` or `grep` can stall), the gates first, and stop at the first failure. Run the `unmatched` files the way the project documents, and record an `assumption` for each. Never widen them: a whole directory or package in place of the files is the suite, which runs once at the end.
   - **No test file at all:** the item is not done. Back to step 2: a behaviour change without a test fails.
   - **`config.tests.follow` is `project`:** read `config.tests.rules_from` too; the project's rules win wherever they differ from these steps.
   - **A gate fails** (format, lint, typecheck): fix it in place, yourself or through the same implementer, and run the gates again. It is not a new attempt: no `item.started`, and it spends nothing of the budget.
   - **A test fails**: back to step 2 with the failure, as a new attempt (`item.started {n, title}` again).
   - When everything passed, record `item.verified {n, result: "pass"}`: the run records the tree that passed, the one `git add -A` would commit now. After a failed test, `item.verified {n, result: "fail"}`.
4. **Commit.** `git add -A && git commit -m "<message in the repository's style>"`, with no trailers. Record `item.committed {n, sha, title}`. The run refuses it when the commit's tree is not the one that passed: something changed after, so run the gates and tests again.
   - **If the commit fails because it cannot be signed** (gpg, ssh-keygen or 1Password errors: the person is away or the key is locked), never stop the run and never retry in a loop:
     1. Commit the same thing unsigned with `mcp__wololo__commit_unsigned {message: "<the same message>"}`: the mod makes the commit. Never run `git -c commit.gpgsign=false` yourself.
     2. Record `item.committed {n, sha, title}`, then `signing.deferred {n, sha}`.
     3. Keep going. The commits get signed before the push (`stages/06-pr.md`).
   - Any other commit failure (a pre-commit hook, a conflict) is a real failure: fix it as in step 3.
   - When `config.adapters.item` exists, call `mcp__wololo__run_adapter {point: "item"}` after recording the commit: the project's tool checks the item too. If it blocks the run with findings, they are the item's next attempt (`item.started {n, title}` again).
5. **Log.** Append to `log.md`:

   ```
   ## item N: <title>                                   <short sha>
   attempts: <passes>, <design reversals> reversals
   gates: <PASS|FAIL:<what>>  tree:<short hash>
   decisions: <what the person ruled, and which way>
   corrected: <any plan or spec sentence that turned out false, and who found it>
   left out: <what was deliberately not done, and why>
   ```

   `corrected:` matters most: a false sentence left uncorrected gets believed again.

**Stop with `blocked`** (see SKILL.md) when:
- two attempts on one item each reversed its design;
- a test looks wrong rather than the code;
- `git diff --diff-filter=D --name-only origin/<base>...` lists a test file whose code still exists;
- a check fails only sometimes.

Never edit a test into passing. Never re-run a flaky check until it turns green.

## The complete change

After the last item, the change is verified once, now that it is whole, against the plan's criteria: the spec's acceptance scenarios, and the plan sentence each item exists to satisfy. Judge against the sentence: a change that has every listed thing and solves a different problem is the most expensive failure here. The mod completes the implement stage only after `change.verified` and a passing `final_review`, both on the code as committed then.

1. **The branch's gates and tests.** `event doing {text}`, then call `mcp__wololo__tests {scope: "touched"}` and run, as in step 3 of an item, its `gates` (`config.gates.branch`, on every file the branch changed) and its `commands` (every test the run wrote or changed). Each item's checks saw only what was not committed then; this is the one run that sees them together. A failure is fixed through the same loop as an item (`item.started` with the next number and a title like `Arreglos de la verificación` / `Verification fixes`, implementer, its gates and tests, commit).
2. **Each criterion has a test that fails without the change.** Name the test that proves each acceptance scenario. Then run them against the base's code:
   1. `mcp__wololo__against_base {action: "start"}`, with every item committed: it puts every path the branch changed outside its tests back as the base has it, and returns the `setup` commands and the `commands` that run the branch's tests.
   2. Run each `setup` command, then each test command, as in step 3, with output to a file.
   3. `mcp__wololo__against_base {action: "finish"}`, **always**, even when a command failed or the turn is about to end: it brings the branch back as committed. Then run the `setup` commands it returns again.

   Each criterion's test must fail there. One that passes against the base proves nothing: make it fail there (through the loop, as in step 1), or say why it cannot (a refactor with no change in behaviour). Record `change.verified {criteria: [{scenario, tests: [files], failed_on_base: true|false, why?}]}`; a change with no behaviour to test (only docs) records `criteria: []` with a `note`. The mod keeps the committed tree it saw.
3. **One review of the whole change.** `tests {scope: "touched"}` also returned `change`: the lines it changes outside tests, the `risk_paths` it touches, whether it is `small`, and whether `final_skill` runs.
   1. The reviewer, as `config.review.reviewer` says, on `git diff origin/<base>...HEAD` with the spec and the plan:
      - `claude`: `config.project_agents.reviewer` or `wololo:reviewer`;
      - `external`: `external_turn {role: "reviewer"}`, with a prompt holding the body of `roles/reviewer.md`, the spec's acceptance scenarios, the plan, and the diff;
      - `both`: both.
   2. When `change.final_skill` is true, also `config.review.final.skill`: invoke it with the Skill tool, `args` being `config.review.final.args` with `{base}` and `{branch}` filled in. Tell it the change is the run's branch against `origin/<base>`, in the work tree, and that it must not commit, push or publish anything. When it can fix what it finds itself (a `--fix` mode), let it, and treat its edits as fixes.
   3. A finding is a claim: it counts once a test or a command reproduces it, and that test stays as its regression test. For each one, fix it or accept it with a reason; an accepted finding goes into the PR's risks and notes. A minor one that is cosmetic or the reviewer's preference is accepted, never a round of its own. In `guided`, ask the person about the ones you would accept.
   4. With something to fix: record `final_review {verdict: "fail", findings}`, fix it through the same loop as an item, then steps 1 and 2 again on the fixed code (the mod refuses a `change.verified` older than the code), and review again.
   5. With nothing left to fix: record `final_review {verdict: "pass", findings}`, with `findings` the number reported.
   6. After two rounds that each still had something to fix, record `blocked` and ask the person whether to go on, accept what is left, or stop.

Then **the full suite**:

1. Call `mcp__wololo__tests {scope: "suite"}`.
2. When `suite_runs` is `local`, run every `suite` command; when `e2e_runs` is `local`, also every `e2e` command.
   - With `e2e_needs_servers`, start the servers exactly as `stages/05-evidence.md` says, on the run's ports, and stop them afterwards.
   - When `background` is true, run each one as a background Bash command, from the work tree, writing its output to `logs_dir/<name>-<n>.log`:

     ```
     cd <work tree> && <command> > <logs_dir>/<name>-<n>.log 2>&1; echo "exit=$?" >> <logs_dir>/<name>-<n>.log
     ```

     Then end the turn. The mod shows "corriendo tests". When the notification arrives, read the tail of the log.
   - Record the tree hash when it starts. A suite that ran on a tree that changed since is stale.
3. Fix any failure through the same loop (implementer, its gates and tests, a commit), then run the suite again. A fix changes the code: `change.verified` and `final_review` go again on it, as in **The complete change**.
4. When a suite is left to CI (`ci`), record an `assumption` saying so; the pr stage watches it.
5. `event stage.completed {stage: "implement"}`.
6. Go to `stages/05-evidence.md`.
