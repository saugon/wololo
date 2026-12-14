# Init: the project's config

Goal: a project config at `project_config_path` (from `get` scope `config`), outside the repository. The config holds only the keys that differ from the defaults.

1. `get` scope `config`. Keep `effective`, `defaults`, `project_config_path` and `project_config_exists`.
2. **Detect, from the repository:**
   - **Commands**: Makefile targets, `package.json` scripts, `mix.exs`, `pyproject.toml`, `Cargo.toml`, `go.mod`.
   - **Instructions**: every CLAUDE.md (root and nested). Look for the test commands, the commands that run the app, its ports, whether several instances can run side by side (an instance or port variable), demo credentials, and the rules for commits and PRs.
   - **Agents**: the repository's own, in `.claude/agents/*.md`.
   - **Base branch**: `git symbolic-ref refs/remotes/origin/HEAD`, or `gh repo view --json defaultBranchRef`.
   - **PR template**: `.github/pull_request_template.md`.
   - **A review of the PR**: a workflow in `.github/workflows/` that reviews each PR (an AI review) and leaves a check on its head commit, the comment that runs it again (`/review`), and a workflow that approves a PR for its author on a comment (`/approve`). Also whether the base branch has a merge queue (`gh api graphql` on `repository.mergeQueue(branch:)`).
   - **A delivery runner**: a tool of the project's that already takes an issue to a PR (plans, verifies, publishes, follows CI), such as `make agent.*` targets or an agent runner script. Read the docs the instructions point to (a how-we-work guide links its runner's doc), not only the CLAUDE.md files. It is one wololo can hand points to when it speaks wololo's protocol: a JSON answer `{ok, state, waiting_on, unblock, code, message, data}` (often behind `JSON=1` or `--json`) and exit codes 0 (done), 1 (refused), 2 (waits on a person), 3 (goes on by itself). Note which of its commands plan, adopt or verify a branch, publish, and step or report a run, which values one command gives the next (a confirm hash, a run id), which take longer than ten minutes, and the states in which it waits on a reviewer or a merger. Read; never run it during init.
3. **Propose a JSON** holding only what differs from `defaults`:
   - `gates`, the project's cheap static checks, the ones its CI or its contributing guide runs before the tests (a `make lint`/`make gates` target, `package.json` scripts such as `lint`, `typecheck` or `format:check`, `mix format --check-formatted` and `mix credo`, `ruff check` and `ruff format --check`, `cargo fmt --check` and `cargo clippy`, `go vet`, a migration check):
     - `item`: what each item runs on its own files before its commit; use `{files}` where the tool takes files (`npx eslint {files}`), and leave whole-project checks without it only when they are fast (a typecheck);
     - `branch`: what runs once on the whole branch when the change is complete (the same checks on every changed file, or the project's targeted target);
     - `base_setup`: what prepares the project for other code before its tests run against the base, and again after (a test database reset to the schema in the tree); empty when the tests need nothing;
   - `tests`:
     - `touched`: one entry per kind of test file, `{match: <glob>, cmd: <command with {files}>}`, the project's way to run some test files (for example `{match: "backend/**/*_test.exs", cmd: "cd backend && mix test {files}"}`);
     - `patterns`: only when the project names its test files differently from the defaults;
     - `suite`: the full suite;
     - `e2e`: the end-to-end suite, if there is one;
     - `suite_runs` and `e2e_runs`: `local` or `ci`. When the project says the full suites belong to CI, use `ci`.
     - `follow`: `project` when the project documents its own testing rules (when tests are required, which ones to run, where), with those files in `rules_from`; otherwise leave `wololo`.
   - `commands.start`:
     - each entry has a `name`, a `cmd`, a `port` and an `env`;
     - when the project supports several instances, use `{slot}` in `port` and `env` (for example `"port": "4000+10*{slot}", "env": {"INST": "{slot}"}`), so parallel runs do not collide;
     - when it does not, warn that two runs in this project will share ports;
   - `commands.app_url`, with `{port}` in it;
   - `commands.login`: how to log in for screenshots, using the demo credentials;
   - `paths.context`: the docs that matter for defining work, such as a how-we-work guide or specs;
   - `pr.base`;
   - `review.gate`, when the project has a review of the PR: `check` (the check's name), `rerun` (the comment that runs it again), `approve` (the comment that self-approves, empty when there is none), `merge` (`queue` with a merge queue, else the method the repository allows);
   - `project_agents`: a role mapped to a repository agent;
   - `debate.risk_signals`: the risky domain words the project uses.
   - `adapters`, only when a runner that speaks the protocol was found: one entry per point it takes (`plan`, `item`, `pr` with `replaces: true` when it publishes, `poll` while it follows the PR on its own), built from its documented commands as in README.md's **Adapters** section, with `capture` for the values one command passes the next, `background` with a `status` command for the long ones, and `accept_states` for the states that wait on a person. Alongside it: `spec.to_github: false` when the runner owns the issue's spec, `env.unset` for the variables the runner sets per instance itself, and `mirror` when it can list the runs it drives on its own. Take each command and field from the runner's doc; when the doc leaves one unclear, leave that point out and say so in one line rather than guess.
4. **Let the person review it**: call `mcp__wololo__review_config {proposal}` with the JSON, then end your turn. The mod opens the pane as soon as the person types the `/wololo` that leads to init (opened for their command, it is drawn at any width), showing that the repository is being read while you detect; `review_config` fills it. The pane shows what was detected, asks the first-time questions below one after another (each with the current value picked), then offers to save, adjust more by section, or cancel, and saves the file itself. Their save or cancel reaches you as a message: on save, run `get` scope `config` and fix whatever `errors` lists; on cancel, ask them how to go on.
   - When init runs inside a `full` run, skip the review: Write the JSON at `project_config_path` yourself and record an `assumption`.
   - If `review_config` answers with an error (the pane could not be shown: a narrow terminal, or none to draw on), never tell the person a pane is open. Say in one line that the run needs a config for this project before it starts, and list what was detected in plain words. Then ask the same first-time questions with AskUserQuestion (two calls: the first four, then the rest), the current value first, labelled "(Recomendado)". Add the answers that differ from the defaults to the JSON, show it in a code block, ask **Guardar (Recomendado)** / **Ajustar** / **Cancelar**, and Write it at `project_config_path` on a yes.

   The first-time questions (`INIT_QUESTIONS` in `hooks/configui.ts`):

   | Question | Choices | Keys |
   |---|---|---|
   | ¿Quién entrega el cambio? (only when the proposal has `adapters`) | el runner del proyecto · wololo | `adapters`, `mirror` |
   | ¿Cuánto te pregunta el run? | checkpoints · guided · full | `autonomy` |
   | ¿Dónde trabaja cada run? | un worktree por run · una rama en el checkout | `isolation` |
   | ¿Dónde aprobás el cambio? | en la sesión (Aprobar PR) · en el PR, con CI en verde | `review.approval` |
   | ¿Cómo abre el PR? | como draft · listo para revisar · sin PR | `pr.enabled`, `pr.draft` |
   | ¿Dónde corre la suite completa? (only with a `tests.suite`) | local · en CI | `tests.suite_runs` |
   | ¿Publica el spec en el issue? | sí · no | `spec.to_github` |

Never write the config into the repository.
