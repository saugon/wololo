import type { Lang, Mode } from './model'

export type RoleName = 'explorer' | 'architect' | 'critic' | 'implementer' | 'verifier' | 'reviewer'

export type StartCommand = {
  name: string
  cmd: string
  port: string
  env: Record<string, string>
  ready_path?: string
}

export type TouchedCommand = { match: string; cmd: string }

// Where a run hands a step to another tool, such as a project's own delivery runner.
export const ADAPTER_POINTS = ['definition', 'gate_a', 'plan', 'item', 'pr', 'poll'] as const
export type AdapterPoint = (typeof ADAPTER_POINTS)[number]
export type AdapterStep = {
  // A shell command, run in the work tree with config.env; {name} takes a run variable or one captured before.
  cmd: string
  // name: a dotted path into the command's JSON answer, or /regex/ whose first group is taken from its output.
  capture?: Record<string, string>
  // Refusals the step expects, by the answer's code: they do not block the run.
  accept_codes?: string[]
  // States the step expects the tool to leave its own run in while it waits on a person (exit 2), such as verified: they do not block the run.
  accept_states?: string[]
  // Run the step only when the variable was (not) captured before this point started.
  if_missing?: string
  if_present?: string
  // The command may outlast the ten minutes a step is given: it runs in the background, and the point goes on from it once it ends.
  background?: boolean
  // While a background step runs, a short command whose JSON answer says what the tool is doing; it fills the card.
  status?: string
}
export type Adapter = { replaces?: boolean; steps: AdapterStep[] }

export type TestsConfig = {
  follow: 'wololo' | 'project'
  rules_from: string[]
  patterns: string[]
  touched: TouchedCommand[]
  suite: string[]
  e2e: string[]
  suite_runs: 'local' | 'ci'
  e2e_runs: 'local' | 'ci' | 'off'
  background: boolean
}

// The project's cheap checks (format, lint, typecheck, a migration check): item runs on what is not committed yet, before each item's
// commit; branch on the whole branch, once the change is complete. {files} takes the changed files (a command with it and no file to
// give is skipped). base_setup prepares the project for the base's code, before the tests run against it and after the branch is back
// (a test database reset to the schema in the tree).
export type GatesConfig = { item: string[]; branch: string[]; base_setup: string[] }

export type Config = {
  schema_version: number
  autonomy: Mode
  paths: { context: string[]; definition: string[]; implementation: string[] }
  debate: {
    depth: 'by_risk' | 'light' | 'deep'
    risk_signals: string[]
    critic: 'claude' | 'external'
    external_cmd: string[]
  }
  // approval: where the change is approved, at Aprobar PR in the session (local) or on the PR itself once CI is green (pr).
  // final: a skill that reviews the whole change before the implement stage ends ('' for none), and its arguments ({base} {branch}).
  // gate: the project's own review of the PR, which the card follows to say when it is safe to approve. check: the check it leaves on
  // the head commit ('' for none); rerun: the comment that asks for it again ('/review'); approve: the comment that approves the PR
  // for its author ('/approve'; '' approves with gh pr review); merge: how /wololo approve merges it, into the merge queue or with a method.
  review: {
    reviewer: 'claude' | 'external' | 'both'
    approval: 'local' | 'pr'
    final: { skill: string; args: string }
    // A change under this many changed lines outside tests, touching no risk_paths, is small: the final skill does not run on it.
    small_lines: number
    gate: { check: string; rerun: string; approve: string; merge: 'queue' | 'squash' | 'merge' | 'rebase' }
  }
  isolation: 'worktree' | 'branch'
  worktree_dir: string
  branch: string
  tests: TestsConfig
  gates: GatesConfig
  commands: {
    // Run once per run, in the work tree, before its servers start the first time: dependencies, the instance's database.
    prepare: string[]
    start: StartCommand[]
    app_url: string
    login: string | null
  }
  screenshots: { enabled: boolean; max: number }
  // When the mockup stage makes a UI mockup to adjust before the plan: when the definition finds screens to decide (auto),
  // whenever the change has UI (always), or never.
  mockup: { when: 'auto' | 'always' | 'never' }
  pr: { enabled: boolean; draft: boolean; wait_ci: boolean; base: string }
  spec: { to_github: boolean; create_issue_from_text: boolean; template: string }
  languages: { chat: Lang; spec: string; issue: string; pr: string }
  models: Partial<Record<RoleName, { model?: string; effort?: string }>>
  project_agents: Partial<Record<RoleName, string>>
  budgets: {
    design_reversals: number
    debate_rounds: number
    ci_fix_attempts: number
    run_minutes: number
    // Minutes each plan item adds to the run's budget, over a fixed 90 for the rest: the run gets the larger of that and run_minutes.
    // 0 keeps run_minutes as it is.
    minutes_per_item: number
  }
  permissions: { auto_allow: boolean }
  // While a run is active and the machine has caffeinate (macOS), keep it from sleeping, so an unattended run goes on.
  keep_awake: boolean
  // compact_at: the context, in tokens, past which the run compacts its session at a safe point (between stages, at a gate, while the
  // PR waits), so every later turn re-reads less; 0 never.
  context: { compact_at: number }
  adapters: Partial<Record<AdapterPoint, Adapter>>
  // Runs another tool drives without a session, shown in /wololo status: the command that lists them, and the one that says where one stands ({run}).
  mirror: { list: string; run: string }
  // The instance the project itself gives each worktree, when it keeps its own registry: read prints its number, run in the work
  // tree, and the run's slot follows it (so the ports are that instance's); databases names that instance's ({slot}); release gives
  // it back when the run finishes, run in the work tree once its servers are down.
  instance: { read: string; databases: string[]; release: string }
  // Paths whose change makes a run high risk, whatever risk it was given.
  risk_paths: string[]
  // Variables every project command runs with (set) or without (unset), so the session's own environment does not leak in.
  env: { set: Record<string, string>; unset: string[] }
  view: {
    header: boolean
    band: boolean
    pane: 'auto' | 'command' | 'off'
    statusline: boolean
    // Whether wololo's own tool calls (event, get, ...) show in the transcript; hidden, an error still shows, and ctrl+o shows all.
    tool_calls: boolean
    notify: string[]
    colors: { working: string; waiting: string; blocked: string; done: string }
  }
}

export const DEFAULT_CONFIG: Config = {
  schema_version: 1,
  autonomy: 'checkpoints',
  paths: { context: [], definition: [], implementation: [] },
  debate: {
    depth: 'by_risk',
    risk_signals: [],
    critic: 'claude',
    external_cmd: ['codex', 'exec', '--sandbox', 'read-only', '-'],
  },
  review: { reviewer: 'claude', approval: 'local', final: { skill: '', args: '' }, small_lines: 200, gate: { check: '', rerun: '', approve: '', merge: 'squash' } },
  isolation: 'worktree',
  worktree_dir: '.claude/worktrees/wololo-{run}',
  branch: 'feat/{ref}-{slug}',
  tests: {
    follow: 'wololo',
    rules_from: [],
    patterns: ['**/*_test.*', '**/*.test.*', '**/*.spec.*', '**/test_*.py', '**/*_spec.rb'],
    touched: [],
    suite: [],
    e2e: [],
    suite_runs: 'local',
    e2e_runs: 'local',
    background: true,
  },
  gates: { item: [], branch: [], base_setup: [] },
  commands: {
    prepare: [],
    start: [],
    app_url: '',
    login: null,
  },
  screenshots: { enabled: true, max: 5 },
  mockup: { when: 'auto' },
  pr: { enabled: true, draft: true, wait_ci: true, base: 'main' },
  spec: { to_github: true, create_issue_from_text: false, template: '' },
  languages: { chat: 'es', spec: 'es', issue: 'es', pr: 'en' },
  models: {},
  project_agents: {},
  budgets: {
    design_reversals: 2,
    debate_rounds: 2,
    ci_fix_attempts: 2,
    run_minutes: 240,
    minutes_per_item: 20,
  },
  permissions: { auto_allow: true },
  keep_awake: false,
  context: { compact_at: 400_000 },
  adapters: {},
  mirror: { list: '', run: '' },
  instance: { read: '', databases: [], release: '' },
  risk_paths: [],
  env: { set: {}, unset: [] },
  view: {
    header: true,
    band: true,
    pane: 'auto',
    statusline: false,
    tool_calls: false,
    notify: ['waiting_user', 'waiting_permission', 'blocked', 'stalled', 'paused', 'done', 'failed'],
    colors: { working: 'claude', waiting: 'warning', blocked: 'error', done: 'success' },
  },
}

type Json = null | boolean | number | string | Json[] | { [key: string]: Json }

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export function merge<T>(base: T, over: unknown): T {
  if (!isObject(base) || !isObject(over)) return over === undefined ? base : (over as T)
  const out: Record<string, unknown> = { ...base }
  for (const [key, value] of Object.entries(over)) {
    out[key] = isObject(out[key]) && isObject(value) ? merge(out[key], value) : value
  }
  return out as T
}

const ENUMS: Record<string, readonly string[]> = {
  autonomy: ['full', 'checkpoints', 'guided'],
  'debate.depth': ['by_risk', 'light', 'deep'],
  'debate.critic': ['claude', 'external'],
  'review.reviewer': ['claude', 'external', 'both'],
  'review.approval': ['local', 'pr'],
  'review.gate.merge': ['queue', 'squash', 'merge', 'rebase'],
  isolation: ['worktree', 'branch'],
  'languages.chat': ['es', 'en'],
  'view.pane': ['auto', 'command', 'off'],
  'tests.follow': ['wololo', 'project'],
  'tests.suite_runs': ['local', 'ci'],
  'tests.e2e_runs': ['local', 'ci', 'off'],
  'mockup.when': ['auto', 'always', 'never'],
}

function at(value: unknown, path: string): unknown {
  return path.split('.').reduce<unknown>((v, key) => (isObject(v) ? v[key] : undefined), value)
}

function typeOf(value: unknown): string {
  if (Array.isArray(value)) return 'array'
  if (value === null) return 'null'
  return typeof value
}

const OPEN_MAPS = ['models', 'project_agents', 'env.set', 'adapters']

function walkTypes(expected: unknown, actual: unknown, path: string, errors: string[]) {
  if (actual === undefined) return
  if (isObject(expected)) {
    if (!isObject(actual)) {
      errors.push(`${path || '(root)'}: expected an object, got ${typeOf(actual)}`)
      return
    }
    if (OPEN_MAPS.includes(path)) return
    for (const key of Object.keys(actual)) {
      const child = path ? `${path}.${key}` : key
      if (!(key in expected)) errors.push(`${child}: unknown key`)
      else walkTypes(expected[key], actual[key], child, errors)
    }
    return
  }
  const want = typeOf(expected)
  const got = typeOf(actual)
  if (want === 'null') return
  if (want !== got) errors.push(`${path}: expected ${want}, got ${got}`)
}

export function validate(candidate: unknown): string[] {
  const errors: string[] = []
  walkTypes(DEFAULT_CONFIG, candidate, '', errors)
  for (const [path, allowed] of Object.entries(ENUMS)) {
    const value = at(candidate, path)
    if (value !== undefined && !allowed.includes(String(value))) errors.push(`${path}: must be one of ${allowed.join(', ')}`)
  }
  return errors
}

// Keys a config written by an earlier wololo may still hold, carried to where they live now.
function migrate(candidate: unknown): unknown {
  if (!isObject(candidate) || !isObject(candidate.debate) || !('max_rounds' in candidate.debate)) return candidate
  const { max_rounds, ...debate } = candidate.debate
  const budgets = isObject(candidate.budgets) ? candidate.budgets : {}
  return { ...candidate, debate, budgets: 'debate_rounds' in budgets ? budgets : { ...budgets, debate_rounds: max_rounds } }
}

export function resolve(global: unknown, project: unknown): { config: Config; errors: string[] } {
  global = migrate(global)
  project = migrate(project)
  const errors = [...validate(global).map(e => `global ${e}`), ...validate(project).map(e => `project ${e}`)]
  const config = merge(merge(DEFAULT_CONFIG, global ?? {}), project ?? {})
  return { config, errors }
}

// What a run's launch flags change: config paths set for that run only. `{}` for adapters turns them all off.
export type Overrides = Record<string, Json>

const SWITCHES: Record<string, Overrides> = {
  '--awake': { keep_awake: true },
  '--no-awake': { keep_awake: false },
  '--no-adapters': { adapters: {} },
  '--worktree': { isolation: 'worktree' },
  '--in-place': { isolation: 'branch' },
  '--no-pr': { 'pr.enabled': false },
  '--draft': { 'pr.draft': true },
  '--ready': { 'pr.draft': false },
  '--no-wait-ci': { 'pr.wait_ci': false },
  '--no-screenshots': { 'screenshots.enabled': false },
  '--mockup': { 'mockup.when': 'always' },
  '--no-mockup': { 'mockup.when': 'never' },
  '--no-time-limit': { 'budgets.run_minutes': 0 },
  '--github-spec': { 'spec.to_github': true },
  '--no-github-spec': { 'spec.to_github': false },
  '--no-final-review': { 'review.final.skill': '' },
}

const VALUED: Record<string, string> = {
  '--base': 'pr.base',
  '--debate': 'debate.depth',
  '--critic': 'debate.critic',
  '--reviewer': 'review.reviewer',
  '--final-review': 'review.final.skill',
  '--final-review-args': 'review.final.args',
  '--suite': 'tests.suite_runs',
  '--e2e': 'tests.e2e_runs',
}

const MODES: Record<string, Mode> = { '--full': 'full', '--checkpoints': 'checkpoints', '--guided': 'guided' }
const REVIEWS: Record<string, 'local' | 'pr'> = { '--review-pr': 'pr', '--review-local': 'local' }

export const LAUNCH_FLAGS = [...Object.keys(MODES), ...Object.keys(REVIEWS), ...Object.keys(SWITCHES), ...Object.keys(VALUED).map(flag => `${flag}=`), '--node=']

export type NodeLink = { goal: string; id: string }
type ParsedFlags = { mode?: Mode; review?: 'local' | 'pr'; node?: NodeLink; overrides: Overrides; errors: string[] }

export function parseFlags(flags: readonly string[]): ParsedFlags {
  const out: ParsedFlags = { overrides: {}, errors: [] }
  for (const flag of flags) {
    const [name = '', value] = flag.split(/=(.*)/s)
    // --node=<goal>/<node>: the goal node Wololo launched the run from. It ties the run to it, and changes no config.
    if (name === '--node') {
      const match = /^([^/\s]+)\/([^/\s]+)$/.exec(value ?? '')
      if (match) out.node = { goal: match[1]!, id: match[2]! }
      else out.errors.push('--node needs a goal and a node: --node=<goal>/<node>')
    } else if (MODES[flag]) out.mode = MODES[flag]
    else if (REVIEWS[flag]) out.review = REVIEWS[flag]
    else if (SWITCHES[flag]) Object.assign(out.overrides, SWITCHES[flag])
    else if (VALUED[name] && value) out.overrides[VALUED[name]] = value
    else out.errors.push(VALUED[name] ? `${name} needs a value: ${name}=<value>` : `unknown flag ${flag}`)
  }
  const errors = validate(Object.entries(out.overrides).reduce<Record<string, unknown>>((tree, [path, value]) => setAt(tree, path, value), {}))
  out.errors.push(...errors.map(error => `${error} (from a flag)`))
  return out
}

function setAt<T>(target: T, path: string, value: unknown): T {
  const keys = path.split('.')
  const out = { ...(target as Record<string, unknown>) }
  const [head = '', ...rest] = keys
  out[head] = rest.length === 0 ? value : setAt(isObject(out[head]) ? out[head] : {}, rest.join('.'), value)
  return out as T
}

export function withOverrides(config: Config, overrides: Overrides | undefined): Config {
  return Object.entries(overrides ?? {}).reduce((out, [path, value]) => setAt(out, path, value), config)
}

export function parseJson(text: string | undefined): {
  value: Json | undefined
  error: string | null
} {
  if (text === undefined) return { value: undefined, error: null }
  try {
    return { value: JSON.parse(text) as Json, error: null }
  } catch (error) {
    return {
      value: undefined,
      error: error instanceof Error ? error.message : String(error),
    }
  }
}

export function fnv1a(text: string): string {
  let hash = 0x811c9dc5
  for (let i = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i)
    hash = Math.imul(hash, 0x01000193) >>> 0
  }
  return hash.toString(16).padStart(8, '0')
}

export function projectKey(remoteUrl: string, commonDir: string): string {
  const match = /[:/]([^/:]+)\/([^/]+?)(?:\.git)?\/?$/.exec(remoteUrl.trim())
  if (remoteUrl.trim() && match?.[1] && match[2]) return `${match[1]}__${match[2]}`.toLowerCase()
  const name =
    commonDir
      .replace(/\/\.git\/?$/, '')
      .split('/')
      .filter(Boolean)
      .pop() ?? 'repo'
  return `local__${name}-${fnv1a(commonDir)}`.toLowerCase()
}

export function slugify(text: string, max = 40): string {
  const slug = text
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
  return slug.slice(0, max).replace(/-+$/g, '') || 'run'
}

function arithmetic(expression: string): number | null {
  if (!/^[\d\s+*()-]+$/.test(expression)) return null
  const tokens = expression.match(/\d+|[+*()-]/g) ?? []
  let i = 0
  const peek = () => tokens[i]
  const factor = (): number => {
    const token = tokens[i++]
    if (token === '(') {
      const value = sum()
      i++
      return value
    }
    if (token === '-') return -factor()
    return Number(token)
  }
  const product = (): number => {
    let value = factor()
    while (peek() === '*') {
      i++
      value *= factor()
    }
    return value
  }
  const sum = (): number => {
    let value = product()
    while (peek() === '+' || peek() === '-') {
      const op = tokens[i++]
      value = op === '+' ? value + product() : value - product()
    }
    return value
  }
  const value = sum()
  return Number.isFinite(value) && i === tokens.length ? value : null
}

export function expand(template: string, vars: Record<string, string | number>): string {
  const filled = template.replace(/\{(\w+)\}/g, (whole, key: string) => (key in vars ? String(vars[key]) : whole))
  const computed = arithmetic(filled)
  return computed === null ? filled : String(computed)
}

export function ports(
  config: Config,
  slot: number,
): Array<{
  name: string
  port: number | null
  cmd: string
  env: Record<string, string>
}> {
  return config.commands.start.map(command => {
    const port = Number(expand(command.port, { slot }))
    const vars = { slot, port: Number.isFinite(port) ? port : '' }
    const env = Object.fromEntries(Object.entries(command.env ?? {}).map(([k, v]) => [k, expand(v, vars)]))
    return {
      name: command.name,
      port: Number.isFinite(port) ? port : null,
      cmd: expand(command.cmd, vars),
      env,
    }
  })
}

// A branch from config.branch. A text source has no ref: the branch goes without it, not with a placeholder, and the separators
// the empty ref leaves behind are dropped.
export function branchName(template: string, vars: { repo: string; run: string; ref: string; slug: string }): string {
  return expand(template, vars)
    .replace(/\/-+/g, '/')
    .replace(/-+\//g, '/')
    .replace(/-{2,}/g, '-')
    .replace(/\/{2,}/g, '/')
    .replace(/^[-/]+|[-/]+$/g, '')
}

// The ref a source gives a branch: an issue's number, a plan file's name, nothing for free text.
export function branchRef(source: { kind: string; ref: string }): string {
  if (source.kind === 'github_issue') return source.ref.replace(/^#/, '')
  if (source.kind === 'file') return slugify(source.ref.split('/').pop() ?? 'plan', 16)
  return ''
}

// The databases of the instance in the slot, from config.instance.databases.
export function databaseNames(config: Config, slot: number): string[] {
  return config.instance.databases.map(name => expand(name, { slot })).filter(Boolean)
}

export function globToRegExp(glob: string): RegExp {
  let out = ''
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i] ?? ''
    if (c === '*' && glob[i + 1] === '*') {
      const slash = glob[i + 2] === '/'
      out += slash ? '(?:.*/)?' : '.*'
      i += slash ? 2 : 1
    } else if (c === '*') out += '[^/]*'
    else if (c === '?') out += '[^/]'
    else if (c === '{' && glob.indexOf('}', i) > i) {
      // {ts,tsx}: one of the alternatives, each matched literally.
      const end = glob.indexOf('}', i)
      out += `(?:${glob.slice(i + 1, end).split(',').map(part => part.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|')})`
      i = end
    }
    else out += c.replace(/[.+^${}()|[\]\\]/g, '\\$&')
  }
  return new RegExp(`^${out}$`)
}

export function riskyFiles(files: readonly string[], globs: readonly string[]): string[] {
  return files.filter(file => globs.some(glob => globToRegExp(glob).test(file)))
}

export function shellQuote(text: string): string {
  return /^[\w./@:+=-]+$/.test(text) ? text : `'${text.replace(/'/g, `'\\''`)}'`
}

// What goes before each project command so it runs with config.env: `env -u NAME ... NAME=value ...`, or nothing.
export function envPrefix(env: Config['env']): string {
  const parts = [...env.unset.map(name => `-u ${name}`), ...Object.entries(env.set).map(([name, value]) => `${name}=${shellQuote(value)}`)]
  return parts.length > 0 ? `env ${parts.join(' ')}` : ''
}

// The command with config.env applied to each of its steps; a `cd` changes nothing to apply it to.
export function withEnv(command: string, prefix: string): string {
  if (!prefix) return command
  return command
    .split(' && ')
    .map(step => (/^cd\s/.test(step.trim()) ? step : `${prefix} ${step.trim()}`))
    .join(' && ')
}

export function isTestFile(path: string, patterns: readonly string[]): boolean {
  return patterns.some(pattern => globToRegExp(pattern).test(path))
}

export type TestPlan = {
  files: string[]
  commands: Array<{ cmd: string; files: string[] }>
  unmatched: string[]
}

function quote(file: string): string {
  return /^[\w./@+-]+$/.test(file) ? file : `'${file.replace(/'/g, `'\\''`)}'`
}

export function planTouched(changed: readonly string[], tests: TestsConfig): TestPlan {
  const files = [...new Set(changed)].filter(file => isTestFile(file, tests.patterns)).sort()
  const groups = new Map<string, string[]>()
  const unmatched: string[] = []
  for (const file of files) {
    const rule = tests.touched.find(entry => globToRegExp(entry.match).test(file))
    if (!rule) {
      unmatched.push(file)
      continue
    }
    groups.set(rule.cmd, [...(groups.get(rule.cmd) ?? []), file])
  }
  const commands = [...groups].map(([template, list]) => ({ cmd: template.replace('{files}', list.map(quote).join(' ')), files: list }))
  return { files, commands, unmatched }
}

// The gates to run on these changed files: {files} takes them all, and a command that needs them is left out when there is none.
export function gateCommands(templates: readonly string[], changed: readonly string[]): string[] {
  const files = [...new Set(changed)].sort()
  return templates.flatMap(template => {
    if (!template.includes('{files}')) return [template]
    return files.length === 0 ? [] : [template.split('{files}').join(files.map(quote).join(' '))]
  })
}

// How big the change is, from `git diff --numstat` against the base: the lines it adds and removes outside its tests, and the files it
// changes in risk_paths. A change under small_lines that touches none of those is small.
export function changeSize(
  numstat: string,
  patterns: readonly string[],
  riskPaths: readonly string[],
  smallLines: number,
): { lines: number; risky: string[]; small: boolean } {
  let lines = 0
  const files: string[] = []
  for (const line of numstat.split('\n')) {
    const [added, removed, ...rest] = line.split('\t')
    const file = rest.join('\t')
    if (!file) continue
    files.push(file)
    if (isTestFile(file, patterns)) continue
    // A binary file shows "-": it counts as one line, so it never makes a change look smaller than it is.
    lines += (Number.parseInt(added ?? '', 10) || (added === '-' ? 1 : 0)) + (Number.parseInt(removed ?? '', 10) || 0)
  }
  const risky = riskyFiles(files, riskPaths)
  return { lines, risky, small: lines < smallLines && risky.length === 0 }
}

export function touchedPattern(template: string): RegExp {
  const [before, after] = template.split('{files}')
  const escape = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  if (after === undefined) return new RegExp(`^${escape(template)}$`)
  return new RegExp(`^${escape(before ?? '')}[\\w./@+-]+(?: [\\w./@+-]+)*${escape(after)}$`)
}
