export const SCHEMA_VERSION = 1
export const ORPHAN_AFTER_SECONDS = 90

export type Mode = 'full' | 'checkpoints' | 'guided'
export type Risk = 'low' | 'high' | 'unknown'
export type Lang = 'es' | 'en'
export type BudgetName = 'design_reversals' | 'ci_fix_attempts' | 'run_minutes'
// Hashes of what a gate approved: the run's spec, mockup and plan files, and the worktree's committed tree. null where there
// was none; mockup is missing in runs from before it.
export type Snapshot = { spec: string | null; mockup?: string | null; plan: string | null; tree: string | null }

export type StageId = 'context' | 'definition' | 'mockup' | 'gate_a' | 'plan' | 'implement' | 'evidence' | 'gate_b' | 'pr'

export const STAGES: ReadonlyArray<{
  id: StageId
  isGate: boolean
  label: Record<Lang, string>
}> = [
  { id: 'context', isGate: false, label: { es: 'Contexto', en: 'Context' } },
  {
    id: 'definition',
    isGate: false,
    label: { es: 'Definición', en: 'Definition' },
  },
  { id: 'mockup', isGate: false, label: { es: 'Mockup', en: 'Mockup' } },
  { id: 'gate_a', isGate: true, label: { es: 'Aprobar spec', en: 'Approve spec' } },
  { id: 'plan', isGate: false, label: { es: 'Plan', en: 'Plan' } },
  {
    id: 'implement',
    isGate: false,
    label: { es: 'Implementación', en: 'Implementation' },
  },
  { id: 'evidence', isGate: false, label: { es: 'Evidencia', en: 'Evidence' } },
  { id: 'gate_b', isGate: true, label: { es: 'Aprobar PR', en: 'Approve PR' } },
  { id: 'pr', isGate: false, label: { es: 'PR', en: 'PR' } },
]

export type Status =
  | 'running'
  | 'waiting_user'
  | 'waiting_permission'
  | 'waiting_agents'
  | 'waiting_ci'
  | 'waiting_tests'
  | 'blocked'
  | 'stalled'
  | 'pausing'
  | 'paused'
  | 'in_review'
  | 'orphaned'
  | 'done'
  | 'failed'
  | 'cancelled'

export type Outcome = 'done' | 'failed' | 'cancelled'

export const EVENT_TYPES = [
  'run.started',
  'owner.changed',
  'branch.renamed',
  'base.changed',
  'slot.changed',
  'instance.used',
  'risk.set',
  'stage.entered',
  'stage.completed',
  'gate.requested',
  'gate.resolved',
  'question.asked',
  'question.answered',
  'permission.asked',
  'permission.resolved',
  'agent.started',
  'agent.finished',
  'task.started',
  'task.finished',
  'plan.ready',
  'item.started',
  'item.verified',
  'item.reviewed',
  'item.committed',
  'change.verified',
  'final_review',
  'debate.turn',
  'assumption',
  'decision',
  'corrected',
  'doing',
  'blocked',
  'unblocked',
  'stalled',
  'pause.requested',
  'paused',
  'resumed',
  'ci.updated',
  'pr.opened',
  'pr.ready',
  'review.waiting',
  'pr.merged',
  'pr.closed',
  'pr.commented',
  'pr.merge_state',
  'pr.review_state',
  'pr.findings_triaged',
  'pr.merge_requested',
  'pr.merge_failed',
  'signing.deferred',
  'signing.done',
  'github.published',
  'adapter.ran',
  'adapter.started',
  'screenshot.saved',
  'mockup.published',
  'usage',
  'time',
  'run.finished',
] as const

export type EventType = (typeof EVENT_TYPES)[number]

export const MODEL_EVENTS: ReadonlySet<EventType> = new Set<EventType>([
  'base.changed',
  'instance.used',
  'risk.set',
  'stage.entered',
  'stage.completed',
  'gate.requested',
  'gate.resolved',
  'plan.ready',
  'item.started',
  'item.verified',
  'item.reviewed',
  'item.committed',
  'change.verified',
  'final_review',
  'debate.turn',
  'assumption',
  'decision',
  'corrected',
  'doing',
  'blocked',
  'unblocked',
  'ci.updated',
  'pr.opened',
  'pr.ready',
  'review.waiting',
  'signing.deferred',
  'signing.done',
  'paused',
  'screenshot.saved',
  'mockup.published',
  'run.finished',
])

export type RunEvent = {
  v: number
  seq: number
  ts: number
  run: string
  type: EventType
  data: Record<string, unknown>
}

export type Source = {
  kind: 'github_issue' | 'text' | 'file'
  ref: string
  url: string | null
}

export type Project = {
  key: string
  path: string
  worktree: string | null
  branch: string | null
  base: string | null
}

export type AgentEntry = {
  id: string
  role: string
  description: string
  model: string | null
  status: 'running' | 'idle' | 'completed' | 'failed' | 'killed'
  started_at: number
  finished_at: number | null
}

export type TaskEntry = {
  id: string
  label: string
  kind: 'ci' | 'tests' | 'external' | 'server' | 'other'
  started_at: number
  finished_at: number | null
  status: string | null
  // The subagent that started it, when one did: its notification goes to that agent, never to the orchestrator, so it closes with it.
  agent?: string | null
  // The port a server listens on, when its command named one, and a short name for it; the pane falls back to the label for both.
  port?: number | null
  name?: string | null
}

export type Tokens = { input: number; output: number; cache_read: number; cache_write: number }

export type StageUsage = Tokens & { usd: number; roles: Record<string, { usd: number; tokens: number }> }

// ci: waiting on the PR's checks on GitHub, which is no work of the run's own and never counts against budgets.run_minutes.
export type TimeKind = 'work' | 'agents' | 'tests' | 'ci' | 'you' | 'paused' | 'review'

export const TIME_KINDS: readonly TimeKind[] = ['work', 'agents', 'tests', 'ci', 'you', 'paused', 'review']

// The mod ticks every second while the machine is awake: a gap between ticks longer than this is the machine asleep (the lid closed),
// when nothing of the run moves but the clock does.
export const ASLEEP_AFTER_SECONDS = 30

// Up to when a stretch of time from since to at counts: all of it, unless the ticks stopped for longer than ASLEEP_AFTER_SECONDS in
// between, and then only up to the last tick before the machine slept.
export function awakeUntil(since: number, at: number, lastTick: number | null): number {
  if (lastTick === null || at - lastTick <= ASLEEP_AFTER_SECONDS) return at
  return Math.max(since, Math.min(lastTick, at))
}

export type StageTime = Partial<Record<TimeKind, number>> & { roles: Record<string, number> }

export function timeKind(status: Status): TimeKind | null {
  switch (status) {
    case 'running':
    case 'pausing':
      return 'work'
    case 'waiting_agents':
      return 'agents'
    case 'waiting_tests':
      return 'tests'
    case 'waiting_ci':
      return 'ci'
    case 'waiting_user':
    case 'waiting_permission':
    case 'blocked':
    case 'stalled':
      return 'you'
    case 'paused':
      return 'paused'
    case 'in_review':
      return 'review'
    default:
      return null
  }
}

function addTime(r: Run, stage: StageId, change: (was: StageTime) => StageTime) {
  r.time = { ...(r.time ?? {}), [stage]: change(r.time?.[stage] ?? { roles: {} }) }
}

export function tokenTotal(t: Tokens): number {
  return t.input + t.output + t.cache_read + t.cache_write
}

export type ItemEntry = {
  n: number
  title: string
  state: 'pending' | 'active' | 'failing' | 'done'
  sha: string | null
  // The current attempt's checks: when it last passed verification and on which tree, and when it was reviewed after that.
  verified?: { at: number; tree: string | null } | null
  reviewed_at?: number | null
}

export type StageEntry = {
  id: StageId
  started_at: number
  finished_at: number | null
}

export type Waiting = {
  on: 'user' | 'permission'
  question: string
  since: number
}

export type AdapterJob = { point: string; step: number; cmd: string; job: string; pid: number; known: Record<string, string>; wait: string; since: number }

export type Run = {
  schema_version: number
  id: string
  title: string
  source: Source
  project: Project
  mode: Mode
  // Values the run's adapters captured, for the commands of later steps.
  adapter_vars?: Record<string, string>
  // The adapter step running in the background: its point and index, the files it writes (job + .out .err .code), its pid, what was
  // known when the point started, and the command that waits for it.
  adapter_job?: AdapterJob | null
  // Where this run's change is approved: at Aprobar PR (local) or on the PR (pr). Runs from before it are local.
  review?: 'local' | 'pr'
  // Config paths this run's launch flags set, over the project's config.
  overrides?: Record<string, unknown>
  // The goal node Wololo launched the run from (--node), so a run without an issue still finds its node.
  node?: { goal: string; id: string }
  risk: Risk
  lang: Lang
  slot: number
  // The instance the person asked the run to use in place of the one the project gave its work tree: while set, the slot stays on it.
  instance_used?: { slot: number; reason: string } | null
  stage: { id: StageId; index: number; total: number; since: number } | null
  stages: StageEntry[]
  gates: Partial<
    Record<
      StageId,
      {
        requested_at: number
        resolved_at: number | null
        outcome: string | null
        by: string | null
        // What the gate approved, as file and tree hashes: a later change to any of them needs the gate again.
        snapshot?: Snapshot
      }
    >
  >
  status: Status
  waiting: Waiting | null
  blocked: { reason: string; since: number } | null
  // When the latest block started, kept after the person's answer lifts it, so that answer can still extend a budget, once.
  block_since?: number | null
  agents: AgentEntry[]
  tasks: TaskEntry[]
  items: {
    done: number
    total: number
    current: { n: number; title: string; since?: number } | null
    list?: ItemEntry[]
  }
  counts: {
    assumptions: number
    decisions: number
    corrections: number
    debate_turns: number
    attempts: number
    reversals: number
    nudges: number
    unsigned: number
    // Toward the budgets: reversals per item, CI runs that failed, how many times the person extended each budget by a whole budget
    // more (runs from before extensions said how much), and what they added to each, in the budget's unit.
    reversals_by_item?: Record<number, number>
    ci_failures?: number
    budget_extensions?: Partial<Record<BudgetName, number>>
    budget_added?: Partial<Record<BudgetName, number>>
  }
  pr: {
    url: string
    number: number | null
    state: 'draft' | 'ready' | 'merged' | 'closed'
    ci: 'pending' | 'passing' | 'failing' | null
    // Whether it conflicts with its base, and its place in the merge queue (GitHub's state: QUEUED, AWAITING_CHECKS,
    // MERGEABLE, UNMERGEABLE, LOCKED) while it is in one. Missing until the mod first looked.
    conflicts?: boolean
    queue?: { position: number | null; state: string } | null
    // Where its review stands, from GitHub while it is open: missing until the mod first looked.
    review?: PrReview | null
    // How the run answered the latest round of the project's review check (config.review.gate): the commit that round saw,
    // how many findings it fixed and how many it argued, and the commit with the fixes.
    triage?: PrTriage | null
    // Since when the person's /wololo approve is approving and merging it: until it is in the merge queue or merged,
    // or the approval or the merge failed.
    merging?: { at: number } | null
  } | null
  screenshots: Array<{ file: string; caption: string }>
  // The UI mockup the mockup stage made: its files in run_dir/mockup, and its page on claude.ai when it was published there.
  mockup?: { url: string | null; files: string[]; at: number } | null
  owner: { session_id: string; cwd: string; heartbeat_at: number }
  last_seq: number
  last_user_at: number | null
  last_answer_at: number | null
  // The last question the person answered, with each header and the option they chose: what a gate is resolved on.
  last_answer: { at: number; pairs: Array<{ header: string; answer: string }> } | null
  created_at: number
  updated_at: number
  finished_at: number | null
  outcome: Outcome | null
  summary: string | null
  doing?: { text: string; since: number } | null
  // The latest check of the complete change: the branch's gates passed, and each acceptance criterion's test failed against the base's
  // code (or says why it cannot), on the committed tree it saw.
  change_verified?: { tree: string | null; criteria: number; at: number } | null
  // The latest review of the whole change (config.review.reviewer, and config.review.final's skill unless the change is small): its
  // verdict, findings, and the committed tree it saw.
  final_review?: { verdict: 'pass' | 'fail'; findings: number; tree: string | null; at: number } | null
  usage?: Partial<Record<StageId, StageUsage>>
  time?: Partial<Record<StageId, StageTime>>
  pause_requested_at?: number | null
  paused?: { note: string; since: number } | null
  // Since when the PR waits on its reviewers: the run stays open until it merges or the person ends it.
  pr_review?: { since: number } | null
  // Changes asked for once the PR is open (in review, or a comment while CI runs), being made back in implement and
  // evidence: Aprobar PR's approval stands for them, and entering pr again ends it.
  rework?: { since: number; reason: string } | null
  // The PR's comments the run was last told about: up to which one (GitHub's time, ISO), how many and by whom.
  pr_comments?: { seen: string; count: number; authors: string[]; at: number } | null
}

export type Live = {
  isTurnRunning: boolean
  question: string | null
  permission: string | null
}

const TERMINAL: ReadonlySet<Status> = new Set<Status>(['done', 'failed', 'cancelled'])

export function isTerminal(status: Status): boolean {
  return TERMINAL.has(status)
}

// The run's own minutes: working, running agents and tests, but not waiting for the person or paused.
// The run's own work, which budgets.run_minutes measures: its turns, its agents and its tests, not the wait on the PR's CI.
export function activeMinutes(run: Run): number {
  let seconds = 0
  for (const time of Object.values(run.time ?? {})) seconds += (time?.work ?? 0) + (time?.agents ?? 0) + (time?.tests ?? 0)
  return seconds / 60
}

export function stageIndex(id: StageId): number {
  return STAGES.findIndex(s => s.id === id)
}

function str(value: unknown, fallback = ''): string {
  return typeof value === 'string' ? value : fallback
}

function num(value: unknown, fallback = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback
}

export function emptyRun(id: string, ts: number): Run {
  return {
    schema_version: SCHEMA_VERSION,
    id,
    title: '',
    source: { kind: 'text', ref: '', url: null },
    project: { key: '', path: '', worktree: null, branch: null, base: null },
    mode: 'checkpoints',
    risk: 'unknown',
    lang: 'es',
    slot: 0,
    stage: null,
    stages: [],
    gates: {},
    status: 'running',
    waiting: null,
    blocked: null,
    agents: [],
    tasks: [],
    items: { done: 0, total: 0, current: null, list: [] },
    counts: {
      assumptions: 0,
      decisions: 0,
      corrections: 0,
      debate_turns: 0,
      attempts: 0,
      reversals: 0,
      nudges: 0,
      unsigned: 0,
    },
    pr: null,
    screenshots: [],
    owner: { session_id: '', cwd: '', heartbeat_at: ts },
    last_seq: 0,
    last_user_at: null,
    last_answer_at: null,
    last_answer: null,
    created_at: ts,
    updated_at: ts,
    finished_at: null,
    outcome: null,
    summary: null,
    doing: null,
    pause_requested_at: null,
    paused: null,
    pr_review: null,
    rework: null,
  }
}

function setItem(run: Run, n: number, title: string, change: Partial<ItemEntry>) {
  if (n <= 0) return
  const list = run.items.list ?? []
  const found = list.find(item => item.n === n)
  const known = title || (run.items.current?.n === n ? run.items.current.title : '')
  if (found) Object.assign(found, change, found.title ? {} : { title: known })
  else list.push({ n, title: known, state: 'pending', sha: null, ...change })
  list.sort((a, b) => a.n - b.n)
  run.items.list = list
}

export function apply(run: Run, ev: RunEvent): Run {
  const r: Run = structuredClone(run)
  const d = ev.data
  r.last_seq = Math.max(r.last_seq, ev.seq)
  r.updated_at = ev.ts
  if (ev.type !== 'stalled' && MODEL_EVENTS.has(ev.type)) r.counts.nudges = 0

  switch (ev.type) {
    case 'run.started': {
      r.title = str(d.title)
      r.source = (d.source as Source) ?? r.source
      r.project = (d.project as Project) ?? r.project
      r.mode = (d.mode as Mode) ?? r.mode
      if (d.review === 'pr' || d.review === 'local') r.review = d.review
      if (d.overrides && typeof d.overrides === 'object' && Object.keys(d.overrides).length > 0) r.overrides = d.overrides as Record<string, unknown>
      const node = d.node as { goal?: unknown; id?: unknown } | undefined
      if (node && typeof node.goal === 'string' && node.goal && typeof node.id === 'string' && node.id) r.node = { goal: node.goal, id: node.id }
      r.risk = (d.risk as Risk) ?? r.risk
      r.lang = (d.lang as Lang) ?? r.lang
      r.slot = num(d.slot)
      r.owner = {
        session_id: str(d.session_id),
        cwd: str(d.cwd),
        heartbeat_at: ev.ts,
      }
      r.created_at = ev.ts
      break
    }
    case 'owner.changed':
      r.owner = {
        session_id: str(d.session_id),
        cwd: str(d.cwd, r.owner.cwd),
        heartbeat_at: ev.ts,
      }
      if (typeof d.worktree === 'string') r.project.worktree = d.worktree
      if (typeof d.branch === 'string') r.project.branch = d.branch
      for (const task of r.tasks) {
        if (task.finished_at !== null) continue
        task.finished_at = ev.ts
        task.status = 'gone'
      }
      break
    case 'branch.renamed':
      if (typeof d.to === 'string' && d.to) r.project.branch = d.to
      break
    case 'base.changed':
      if (typeof d.to === 'string' && d.to) r.project.base = d.to
      break
    case 'slot.changed':
      if (typeof d.to === 'number' && Number.isInteger(d.to) && d.to >= 0) r.slot = d.to
      break
    case 'instance.used':
      if (typeof d.slot === 'number' && Number.isInteger(d.slot) && d.slot >= 0) {
        r.slot = d.slot
        r.instance_used = { slot: d.slot, reason: str(d.reason) }
      } else if (d.slot === null) r.instance_used = null
      break
    case 'risk.set':
      r.risk = (d.risk as Risk) ?? r.risk
      break
    case 'stage.entered': {
      const id = d.stage as StageId
      const index = stageIndex(id)
      if (index < 0) break
      const open = r.stages.find(s => s.finished_at === null && s.id !== id)
      if (open) open.finished_at = ev.ts
      const isOpenPr = !!r.pr && r.pr.state !== 'merged' && r.pr.state !== 'closed'
      if (r.stage && index <= r.stage.index && isOpenPr && (id === 'implement' || id === 'evidence')) {
        // Changes on an open PR: Aprobar PR's approval stands for them, as it did before they went back.
        r.rework = r.rework ?? { since: ev.ts, reason: typeof d.reason === 'string' ? d.reason : '' }
      } else if (r.stage && index <= r.stage.index) {
        // Going back to a stage before a gate reopens that gate: what it approved is being redone.
        for (const gate of STAGES.filter(stage => stage.isGate && stageIndex(stage.id) > index)) delete r.gates[gate.id]
        r.rework = null
      }
      if (id === 'pr') r.rework = null
      r.stage = { id, index, total: STAGES.length, since: ev.ts }
      r.doing = null
      r.stages.push({ id, started_at: ev.ts, finished_at: null })
      if (STAGES[index]?.isGate && !r.gates[id])
        r.gates[id] = {
          requested_at: ev.ts,
          resolved_at: null,
          outcome: null,
          by: null,
        }
      break
    }
    case 'stage.completed': {
      const id = d.stage as StageId
      for (const s of r.stages) if (s.id === id && s.finished_at === null) s.finished_at = ev.ts
      break
    }
    case 'gate.requested': {
      const id = d.gate as StageId
      r.gates[id] = {
        requested_at: ev.ts,
        resolved_at: null,
        outcome: null,
        by: null,
      }
      break
    }
    case 'gate.resolved': {
      const id = d.gate as StageId
      const gate = r.gates[id] ?? {
        requested_at: ev.ts,
        resolved_at: null,
        outcome: null,
        by: null,
      }
      const outcome = str(d.outcome, 'approved')
      // Only an approval passes a gate: after changes or a rejection it is pending again, and needs a new answer.
      r.gates[id] = {
        ...gate,
        resolved_at: outcome === 'approved' ? ev.ts : null,
        outcome,
        by: str(d.by, 'user'),
        ...(outcome === 'approved' && d.snapshot && typeof d.snapshot === 'object' ? { snapshot: d.snapshot as Snapshot } : {}),
      }
      for (const s of r.stages) if (s.id === id && s.finished_at === null) s.finished_at = ev.ts
      break
    }
    case 'question.asked':
      r.waiting = { on: 'user', question: str(d.question), since: ev.ts }
      break
    case 'question.answered':
      if (r.waiting?.on === 'user') r.waiting = null
      // A dialog the person cancelled or dismissed is no answer. Events from before `answered` existed count as one.
      if (d.answered !== false) {
        r.last_answer_at = ev.ts
        const pairs = Array.isArray(d.pairs) ? d.pairs : []
        r.last_answer = { at: ev.ts, pairs: pairs.map(pair => ({ header: str(pair?.header), answer: str(pair?.answer) })) }
      }
      break
    case 'permission.asked':
      if (r.waiting?.on !== 'user') r.waiting = { on: 'permission', question: [str(d.tool), str(d.what)].filter(Boolean).join(' · '), since: ev.ts }
      break
    case 'permission.resolved':
      if (r.waiting?.on === 'permission') r.waiting = null
      break
    case 'agent.started': {
      const id = str(d.id)
      if (!id) break
      // An agent the session sent a message to after it finished works again, under the same id: it is live from here,
      // and its time counts again from now.
      const known = r.agents.find(a => a.id === id)
      if (known) {
        if (known.finished_at !== null && d.resumed === true) {
          known.status = 'running'
          known.started_at = ev.ts
          known.finished_at = null
        }
        break
      }
      r.agents.push({
        id,
        role: str(d.role, 'agent'),
        description: str(d.description),
        model: typeof d.model === 'string' ? d.model : null,
        status: 'running',
        started_at: ev.ts,
        finished_at: null,
      })
      r.agents = r.agents.slice(-40)
      break
    }
    case 'agent.finished': {
      const agent = r.agents.find(a => a.id === str(d.id))
      if (agent && agent.finished_at === null) {
        agent.status = (d.status as AgentEntry['status']) ?? 'completed'
        agent.finished_at = ev.ts
        const took = ev.ts - agent.started_at
        if (r.stage && took > 0) addTime(r, r.stage.id, was => ({ ...was, roles: { ...was.roles, [agent.role]: (was.roles[agent.role] ?? 0) + took } }))
        // An agent that ends its turn waiting on a background shell of its own is not done: the shell's notification resumes it, and
        // until then the shell is the run's work going on. Only an agent that was stopped or failed takes its shells with it.
        const isStopped = agent.status !== 'completed'
        for (const task of r.tasks.filter(t => isStopped && t.agent === agent.id && t.finished_at === null)) {
          task.finished_at = ev.ts
          task.status = 'gone'
        }
      }
      break
    }
    case 'task.started': {
      const id = str(d.id)
      if (!id || r.tasks.some(t => t.id === id)) break
      r.tasks.push({
        id,
        label: str(d.label),
        kind: (d.kind as TaskEntry['kind']) ?? 'other',
        started_at: ev.ts,
        finished_at: null,
        status: null,
        agent: typeof d.agent === 'string' ? d.agent : null,
        ...(typeof d.port === 'number' ? { port: d.port } : {}),
        ...(typeof d.name === 'string' && d.name ? { name: d.name } : {}),
      })
      r.tasks = r.tasks.slice(-40)
      break
    }
    case 'task.finished': {
      const task = r.tasks.find(t => t.id === str(d.id))
      if (task && task.finished_at === null) {
        task.finished_at = ev.ts
        task.status = str(d.status, 'completed')
      }
      break
    }
    case 'plan.ready':
      r.items.total = Array.isArray(d.items) ? d.items.length : num(d.total, r.items.total)
      if (Array.isArray(d.items)) {
        r.items.list = d.items.map((title, index) => ({ n: index + 1, title: str(title, String(title)), state: 'pending', sha: null }))
      }
      break
    case 'item.started':
      r.items.current = { n: num(d.n), title: str(d.title), since: ev.ts }
      // An item past the plan (the review leftovers) grows it.
      r.items.total = Math.max(r.items.total, num(d.n))
      setItem(r, num(d.n), str(d.title), { state: 'active', verified: null, reviewed_at: null })
      r.counts.attempts += 1
      if (d.reversal === true) {
        r.counts.reversals += 1
        r.counts.reversals_by_item = { ...(r.counts.reversals_by_item ?? {}), [num(d.n)]: (r.counts.reversals_by_item?.[num(d.n)] ?? 0) + 1 }
      }
      break
    case 'item.verified':
      if (d.result === 'fail') setItem(r, num(d.n), '', { state: 'failing', verified: null })
      else setItem(r, num(d.n), '', { verified: { at: ev.ts, tree: typeof d.worktree_tree === 'string' ? d.worktree_tree : null } })
      break
    case 'item.reviewed':
      setItem(r, num(d.n), '', { reviewed_at: ev.ts })
      break
    case 'item.committed':
      r.items.done = Math.min(Math.max(r.items.done, num(d.n)), Math.max(r.items.total, num(d.n)))
      if (r.items.current?.n === num(d.n)) r.items.current = null
      setItem(r, num(d.n), str(d.title), { state: 'done', sha: typeof d.sha === 'string' ? d.sha : null })
      break
    case 'debate.turn':
      r.counts.debate_turns += 1
      break
    case 'assumption':
      r.counts.assumptions += 1
      break
    case 'decision':
      r.counts.decisions += 1
      break
    case 'doing':
      r.doing = typeof d.text === 'string' && d.text.trim() ? { text: d.text.trim(), since: ev.ts } : null
      break
    case 'corrected':
      r.counts.corrections += 1
      break
    case 'signing.deferred':
      r.counts.unsigned = (r.counts.unsigned ?? 0) + 1
      break
    case 'signing.done':
      r.counts.unsigned = 0
      break
    case 'change.verified':
      r.change_verified = {
        tree: typeof d.tree === 'string' ? d.tree : null,
        criteria: Array.isArray(d.criteria) ? d.criteria.length : 0,
        at: ev.ts,
      }
      break
    case 'final_review':
      r.final_review = {
        verdict: d.verdict === 'pass' ? 'pass' : 'fail',
        findings: typeof d.findings === 'number' ? d.findings : 0,
        tree: typeof d.tree === 'string' ? d.tree : null,
        at: ev.ts,
      }
      break
    case 'adapter.ran':
      if (d.captured && typeof d.captured === 'object') r.adapter_vars = { ...(r.adapter_vars ?? {}), ...(d.captured as Record<string, string>) }
      if (r.adapter_job && r.adapter_job.point === d.point) r.adapter_job = null
      break
    case 'adapter.started':
      r.adapter_job = {
        point: str(d.point),
        step: num(d.step),
        cmd: str(d.cmd),
        job: str(d.job),
        pid: num(d.pid),
        known: (d.known as Record<string, string>) ?? {},
        wait: str(d.wait),
        since: ev.ts,
      }
      break
    case 'blocked':
      r.blocked = { reason: str(d.reason), since: ev.ts }
      r.block_since = ev.ts
      break
    case 'pause.requested':
      r.pause_requested_at = ev.ts
      break
    case 'paused':
      r.paused = { note: str(d.note), since: ev.ts }
      r.pause_requested_at = null
      r.doing = null
      break
    case 'resumed':
      r.paused = null
      r.pause_requested_at = null
      break
    case 'unblocked':
      r.blocked = null
      if (typeof d.budget === 'string') {
        const name = d.budget as BudgetName
        if (typeof d.amount === 'number') r.counts.budget_added = { ...(r.counts.budget_added ?? {}), [name]: (r.counts.budget_added?.[name] ?? 0) + d.amount }
        else r.counts.budget_extensions = { ...(r.counts.budget_extensions ?? {}), [name]: (r.counts.budget_extensions?.[name] ?? 0) + 1 }
        r.block_since = null
      }
      break
    case 'stalled':
      r.counts.nudges += 1
      break
    case 'ci.updated':
      if (r.pr) r.pr.ci = (d.state as 'pending' | 'passing' | 'failing') ?? r.pr.ci
      if (d.state === 'failing') r.counts.ci_failures = (r.counts.ci_failures ?? 0) + 1
      break
    case 'pr.opened':
      r.pr = {
        url: str(d.url),
        number: typeof d.number === 'number' ? d.number : null,
        state: d.draft === false ? 'ready' : 'draft',
        ci: null,
      }
      break
    case 'pr.ready':
      if (r.pr) r.pr.state = 'ready'
      break
    case 'review.waiting':
      r.doing = null
      r.pr_review = { since: ev.ts }
      break
    case 'pr.merged':
      if (r.pr) {
        r.pr.state = 'merged'
        r.pr.merging = null
      }
      break
    case 'pr.merge_requested':
      if (r.pr) r.pr.merging = { at: ev.ts }
      break
    case 'pr.merge_failed':
      if (r.pr) r.pr.merging = null
      break
    case 'pr.closed': {
      if (r.pr) r.pr.state = 'closed'
      const es = r.lang === 'es'
      const pr = r.pr?.number ? `#${r.pr.number}` : ''
      r.waiting = {
        on: 'user',
        question: es ? `El PR ${pr} se cerró sin mergear: ¿lo doy por cancelado?` : `PR ${pr} was closed without merging: cancel the run?`,
        since: ev.ts,
      }
      break
    }
    case 'pr.merge_state':
      if (r.pr) {
        if (typeof d.conflicts === 'boolean') r.pr.conflicts = d.conflicts
        const q = d.queue as { position?: unknown; state?: unknown } | null | undefined
        if (q === null) r.pr.queue = null
        else if (q && typeof q.state === 'string')
          r.pr.queue = { position: typeof q.position === 'number' ? q.position : null, state: q.state }
        if (r.pr.queue) r.pr.merging = null
      }
      break
    case 'pr.review_state':
      if (r.pr && isPrReview(d.review)) r.pr.review = d.review
      break
    case 'pr.findings_triaged':
      if (r.pr && typeof d.reviewed === 'string' && d.reviewed) {
        r.pr.triage = {
          reviewed: d.reviewed.slice(0, 7),
          fixed: num(d.fixed),
          justified: num(d.justified),
          commit: typeof d.commit === 'string' && d.commit ? d.commit.slice(0, 7) : null,
          at: ev.ts,
        }
      }
      break
    case 'pr.commented':
      if (typeof d.latest === 'string' && d.latest) {
        r.pr_comments = {
          seen: d.latest,
          count: num(d.count),
          authors: Array.isArray(d.authors) ? d.authors.filter((a): a is string => typeof a === 'string') : [],
          at: ev.ts,
        }
      }
      break
    case 'mockup.published':
      r.mockup = {
        url: typeof d.url === 'string' && d.url ? d.url : null,
        files: Array.isArray(d.files) ? d.files.filter((f): f is string => typeof f === 'string') : [],
        at: ev.ts,
      }
      break
    case 'screenshot.saved':
      r.screenshots.push({ file: str(d.file), caption: str(d.caption) })
      break
    case 'time': {
      const stage = d.stage as StageId
      const kind = d.kind as TimeKind
      const seconds = num(d.seconds)
      if (stageIndex(stage) < 0 || !TIME_KINDS.includes(kind) || seconds <= 0) break
      addTime(r, stage, was => ({ ...was, [kind]: (was[kind] ?? 0) + seconds }))
      break
    }
    case 'usage': {
      const stage = d.stage as StageId
      if (stageIndex(stage) < 0) break
      const usage = { ...(r.usage ?? {}) }
      const was = usage[stage] ?? { input: 0, output: 0, cache_read: 0, cache_write: 0, usd: 0, roles: {} }
      const add: Tokens = { input: num(d.input), output: num(d.output), cache_read: num(d.cache_read), cache_write: num(d.cache_write) }
      const usd = typeof d.usd === 'number' && d.usd > 0 ? d.usd : 0
      const role = str(d.role, 'main')
      const roleWas = was.roles[role] ?? { usd: 0, tokens: 0 }
      usage[stage] = {
        input: was.input + add.input,
        output: was.output + add.output,
        cache_read: was.cache_read + add.cache_read,
        cache_write: was.cache_write + add.cache_write,
        usd: was.usd + usd,
        roles: { ...was.roles, [role]: { usd: roleWas.usd + usd, tokens: roleWas.tokens + tokenTotal(add) } },
      }
      r.usage = usage
      break
    }
    case 'run.finished': {
      r.doing = null
      r.outcome = (d.outcome as Outcome) ?? 'done'
      r.summary = typeof d.summary === 'string' ? d.summary : null
      r.finished_at = ev.ts
      r.waiting = null
      for (const s of r.stages) if (s.finished_at === null) s.finished_at = ev.ts
      break
    }
    default:
      break
  }
  return r
}

export function rebuild(id: string, events: readonly RunEvent[]): Run {
  const sorted = [...events].sort((a, b) => a.seq - b.seq)
  return sorted.reduce(apply, emptyRun(id, sorted[0]?.ts ?? 0))
}

export function liveAgents(run: Run): AgentEntry[] {
  return run.agents.filter(a => a.finished_at === null)
}

export function liveTasks(run: Run): TaskEntry[] {
  return run.tasks.filter(t => t.finished_at === null)
}

// How long a background shell of a subagent that ended its turn is still taken for the work it waits on. Its notification resumes the
// agent, which closes it; one that never comes (the agent was done and the shell's end went nowhere) would keep the run working forever.
export const ORPHAN_TASK_SECONDS = 20 * 60

// The live shells of subagents that are no longer waiting on them: their agent ended its turn more than ORPHAN_TASK_SECONDS ago and was
// not resumed, or it is no longer among the run's agents at all.
export function orphanedTasks(run: Run, nowSeconds: number): TaskEntry[] {
  return liveTasks(run).filter(task => {
    if (!task.agent) return false
    const agent = run.agents.find(a => a.id === task.agent)
    if (!agent) return true
    return agent.finished_at !== null && nowSeconds - agent.finished_at > ORPHAN_TASK_SECONDS
  })
}

// The live tasks that are work going on: a server stays up on its own, and is no work; while the PR waits on its reviewers, only CI
// and tests are, since the rest is what was left running. Back at work on the PR (rework), any of them is.
export function busyTasks(run: Run): TaskEntry[] {
  return liveTasks(run).filter(t => t.kind !== 'server' && (!run.pr_review || !!run.rework || t.kind === 'ci' || t.kind === 'tests'))
}

export function deriveStatus(run: Run, live: Live): Status {
  if (run.outcome) return run.outcome
  if (live.question || run.waiting?.on === 'user') return 'waiting_user'
  if (run.blocked) return 'blocked'
  if (live.permission || run.waiting?.on === 'permission') return 'waiting_permission'
  if (run.paused) return 'paused'
  const isBusy = live.isTurnRunning || busyTasks(run).length > 0 || liveAgents(run).length > 0
  if (run.pause_requested_at) return isBusy ? 'pausing' : 'paused'
  if (live.isTurnRunning) return 'running'
  const tasks = busyTasks(run)
  if (tasks.some(t => t.kind === 'ci')) return 'waiting_ci'
  if (tasks.some(t => t.kind === 'tests')) return 'waiting_tests'
  if (tasks.length > 0 || liveAgents(run).length > 0) return 'waiting_agents'
  // Nothing of the run's own is going on while its PR waits on reviewers: in review, not stalled.
  if (run.pr_review && !run.rework) return 'in_review'
  return 'stalled'
}

// A run in review waits on its reviewers, not on its session: closing the session does not orphan it.
export function effectiveStatus(run: Run, nowSeconds: number): Status {
  if (isTerminal(run.status) || run.status === 'paused' || run.status === 'in_review') return run.status
  return nowSeconds - run.owner.heartbeat_at > ORPHAN_AFTER_SECONDS ? 'orphaned' : run.status
}

export function isWaitingOnPerson(status: Status): boolean {
  return status === 'waiting_user' || status === 'waiting_permission' || status === 'blocked' || status === 'stalled'
}

export function duration(seconds: number): string {
  const s = Math.max(0, Math.round(seconds))
  if (s < 60) return `${s}s`
  const m = Math.floor(s / 60)
  if (m < 60) return `${m}m`
  const h = Math.floor(m / 60)
  return `${h}h${String(m % 60).padStart(2, '0')}`
}

// The same, rounded up to the unit it shows: what a table of spent time adds up with, so no part reads as less than it took.
export function durationUp(seconds: number): string {
  const s = Math.max(0, Math.ceil(seconds))
  return s < 60 ? `${s}s` : duration(Math.ceil(s / 60) * 60)
}


const TEXT: Record<Lang, Record<string, string>> = {
  es: {
    waitsYou: 'TE ESPERA',
    permission: 'PERMISO',
    blocked: 'BLOQUEADO',
    stalled: 'DETENIDO sin pendientes',
    orphaned: 'sesión cerrada · /wololo resume',
    agents: 'agentes',
    agent: 'agente',
    tasks: 'tareas',
    ci: 'esperando CI',
    tests: 'corriendo tests',
    done: 'terminado',
    failed: 'falló',
    cancelled: 'cancelado',
    ago: 'hace',
    working: 'trabajando',
    items: 'ítems',
    noStage: 'arrancando',
    stage: 'etapa',
  },
  en: {
    waitsYou: 'WAITING FOR YOU',
    permission: 'PERMISSION',
    blocked: 'BLOCKED',
    stalled: 'STOPPED with nothing pending',
    orphaned: 'session closed · /wololo resume',
    agents: 'agents',
    agent: 'agent',
    tasks: 'tasks',
    ci: 'waiting for CI',
    tests: 'running tests',
    done: 'done',
    failed: 'failed',
    cancelled: 'cancelled',
    ago: '',
    working: 'working',
    items: 'items',
    noStage: 'starting',
    stage: 'stage',
  },
}

export function t(lang: Lang, key: string): string {
  return TEXT[lang][key] ?? key
}

const ROLE_NAMES: Record<Lang, Record<string, [string, string]>> = {
  es: {
    explorer: ['explorador', 'exploradores'],
    architect: ['arquitecto', 'arquitectos'],
    critic: ['crítico', 'críticos'],
    implementer: ['implementador', 'implementadores'],
    verifier: ['verificador', 'verificadores'],
    reviewer: ['revisor', 'revisores'],
    main: ['orquestador', 'orquestadores'],
    other: ['otro agente', 'otros agentes'],
  },
  en: {
    explorer: ['explorer', 'explorers'],
    architect: ['architect', 'architects'],
    critic: ['critic', 'critics'],
    implementer: ['implementer', 'implementers'],
    verifier: ['verifier', 'verifiers'],
    reviewer: ['reviewer', 'reviewers'],
    main: ['orchestrator', 'orchestrators'],
    other: ['other agent', 'other agents'],
  },
}

export function roleName(lang: Lang, role: string, count: number): string {
  const names = ROLE_NAMES[lang][role]
  if (names) return count === 1 ? names[0] : names[1]
  return count === 1 ? role : `${role} ×${count}`
}

const ROLE_MARKS: Record<string, { icon: string; color: string }> = {
  explorer: { icon: '⌕', color: 'suggestion' },
  architect: { icon: '◫', color: 'planMode' },
  critic: { icon: '✗', color: 'warning' },
  implementer: { icon: '✎', color: 'claude' },
  verifier: { icon: '✓', color: 'success' },
  reviewer: { icon: '◉', color: 'merged' },
}

export function roleMark(role: string): { icon: string; color: string } {
  return ROLE_MARKS[role] ?? { icon: '•', color: 'text' }
}

export function shortModel(model: string | null): string {
  if (!model) return ''
  const family = /(opus|sonnet|haiku|fable)/i.exec(model)
  return family?.[1] ? family[1].toLowerCase() : model.replace(/^claude-/, '').replace(/\[.*\]$/, '')
}

export function agentScope(run: Run): { since: number; label: string } | null {
  const es = run.lang === 'es'
  const item = run.items.current
  if (item?.since !== undefined && run.stage?.id === 'implement') return { since: item.since, label: `${es ? 'el ítem' : 'item'} ${item.n}` }
  if (!run.stage) return null
  const stage = STAGES[run.stage.index]?.label[run.lang] ?? run.stage.id
  return { since: run.stage.since, label: es ? `la etapa ${stage}` : `stage ${stage}` }
}

export function finishedAgents(run: Run): AgentEntry[] {
  const scope = agentScope(run)
  if (!scope) return []
  return run.agents.filter(a => a.finished_at !== null && a.started_at >= scope.since)
}

export type AgentChip = { icon: string; color: string; text: string }

export function agentChips(run: Run, nowSeconds: number): AgentChip[] {
  const groups = new Map<string, AgentEntry[]>()
  for (const agent of liveAgents(run)) groups.set(agent.role, [...(groups.get(agent.role) ?? []), agent])
  const chips = [...groups].map(([role, agents]) => {
    const oldest = Math.min(...agents.map(a => a.started_at))
    const models = new Set(agents.map(a => shortModel(a.model)))
    const model = models.size === 1 ? [...models][0] : ''
    const count = agents.length > 1 ? `${agents.length} ` : ''
    return { ...roleMark(role), text: `${count}${roleName(run.lang, role, agents.length)}${model ? ` (${model})` : ''} ${duration(nowSeconds - oldest)}` }
  })
  const finished = finishedAgents(run)
  const failed = finished.filter(a => a.status === 'failed' || a.status === 'killed').length
  const es = run.lang === 'es'
  if (finished.length > failed) chips.push({ icon: '+', color: 'subtle', text: `${finished.length - failed} ${es ? (finished.length - failed === 1 ? 'listo' : 'listos') : 'done'}` })
  if (failed > 0) chips.push({ icon: '✕', color: 'error', text: `${failed} ${es ? (failed === 1 ? 'falló' : 'fallaron') : 'failed'}` })
  return chips
}

export function tokensText(n: number): string {
  if (n < 1000) return String(Math.round(n))
  if (n < 1_000_000) return `${Math.round(n / 1000)}k`
  return `${(n / 1_000_000).toFixed(1)}M`
}

export function usdText(usd: number): string {
  return `$${usd.toFixed(2)}`
}

export function clip(text: string, max: number): string {
  return text.length <= max ? text : `${text.slice(0, max - 1).trimEnd()}…`
}

function agentsSummary(run: Run, nowSeconds: number): string[] {
  const groups = new Map<string, AgentEntry[]>()
  for (const agent of liveAgents(run)) groups.set(agent.role, [...(groups.get(agent.role) ?? []), agent])
  return [...groups].map(([role, agents]) => {
    const oldest = Math.min(...agents.map(a => a.started_at))
    const count = agents.length > 1 ? `${agents.length} ` : ''
    return `${count}${roleName(run.lang, role, agents.length)} (${duration(nowSeconds - oldest)})`
  })
}

// The first live task names the rest; given a kind (what the run waits on), a task of that kind goes first.
function tasksSummary(run: Run, nowSeconds: number, firstKind?: TaskEntry['kind']): string[] {
  const busy = busyTasks(run)
  const live = [...busy, ...liveTasks(run).filter(t => !busy.includes(t))]
  const tasks = firstKind ? [...live.filter(t => t.kind === firstKind), ...live.filter(t => t.kind !== firstKind)] : live
  const first = tasks[0]
  if (!first) return []
  const more = tasks.length > 1 ? ` (+${tasks.length - 1})` : ''
  return [`${clip(first.label, 40)} (${duration(nowSeconds - first.started_at)})${more}`]
}

export function runLabel(run: Run, max = 40): string {
  if (run.source.kind === 'github_issue') return shortRef(run)
  return clip(run.title || shortRef(run), max)
}

export function shortRef(run: Run): string {
  if (run.source.kind === 'github_issue') return run.source.ref.startsWith('#') ? run.source.ref : `#${run.source.ref}`
  return run.id.split('-').slice(-1)[0] ?? run.id
}

export function stageLabel(run: Run): string {
  if (!run.stage) return t(run.lang, 'noStage')
  const label = STAGES[run.stage.index]?.label[run.lang] ?? run.stage.id
  return `${run.stage.index + 1}/${STAGES.length} ${label}`
}

export function activity(run: Run, status: Status, nowSeconds: number): string {
  const name = badge(run.lang, status).toLowerCase()
  const detail = statusDetail(run, status, nowSeconds)
  return detail ? `${name}: ${detail}` : name
}

const BADGES: Record<Lang, Record<Status, string>> = {
  es: {
    running: 'TRABAJANDO',
    waiting_user: 'TE ESPERA',
    waiting_permission: 'PIDE PERMISO',
    waiting_agents: 'AGENTES TRABAJANDO',
    waiting_ci: 'ESPERANDO CI',
    waiting_tests: 'CORRIENDO TESTS',
    blocked: 'BLOQUEADO',
    stalled: 'DETENIDO',
    pausing: 'PAUSANDO',
    paused: 'PAUSADO',
    in_review: 'EN REVISIÓN',
    orphaned: 'SESIÓN CERRADA',
    done: 'TERMINADO',
    failed: 'FALLÓ',
    cancelled: 'CANCELADO',
  },
  en: {
    running: 'WORKING',
    waiting_user: 'WAITING FOR YOU',
    waiting_permission: 'NEEDS PERMISSION',
    waiting_agents: 'AGENTS WORKING',
    waiting_ci: 'WAITING FOR CI',
    waiting_tests: 'RUNNING TESTS',
    blocked: 'BLOCKED',
    stalled: 'STOPPED',
    pausing: 'PAUSING',
    paused: 'PAUSED',
    in_review: 'IN REVIEW',
    orphaned: 'SESSION CLOSED',
    done: 'DONE',
    failed: 'FAILED',
    cancelled: 'CANCELLED',
  },
}

const ICONS: Record<Status, string> = {
  running: '⟳',
  waiting_agents: '⟳',
  waiting_tests: '⟳',
  waiting_ci: '⧗',
  waiting_user: '?',
  waiting_permission: '!',
  stalled: '‖',
  pausing: '⏸',
  paused: '⏸',
  in_review: '◎',
  orphaned: '○',
  blocked: '✕',
  failed: '✕',
  done: '✓',
  cancelled: '■',
}

export function badge(lang: Lang, status: Status): string {
  return `${ICONS[status]} ${BADGES[lang][status]}`
}

export function statusDetail(run: Run, status: Status, nowSeconds: number, withAgents = true): string {
  const lang = run.lang
  const es = lang === 'es'
  const ago = (at: number) => (es ? `hace ${duration(nowSeconds - at)}` : `${duration(nowSeconds - at)} ago`)
  const working = [...(withAgents ? agentsSummary(run, nowSeconds) : []), ...tasksSummary(run, nowSeconds)].join(', ')
  switch (status) {
    case 'waiting_user':
      return run.waiting ? `${run.waiting.question} · ${ago(run.waiting.since)}` : ''
    case 'waiting_permission':
      return run.waiting ? `${run.waiting.question} · ${ago(run.waiting.since)}` : ''
    case 'blocked':
      return run.blocked ? `${run.blocked.reason} · ${ago(run.blocked.since)}` : ''
    case 'stalled':
      return es ? 'terminó el turno sin nada pendiente' : 'the turn ended with nothing pending'
    case 'pausing':
      return [es ? 'termina el paso en curso y se pausa' : 'finishing the current step, then pausing', working].filter(Boolean).join(' · ')
    case 'paused': {
      const note = run.paused?.note ? `${run.paused.note} · ` : ''
      return `${note}${es ? 'podés cerrar la sesión · /wololo resume para seguir' : 'safe to close the session · /wololo resume to go on'}`
    }
    case 'orphaned':
      return '/wololo resume'
    case 'in_review': {
      const pr = run.pr?.number ? `PR #${run.pr.number}` : 'PR'
      const since = run.pr_review ? ` · ${ago(run.pr_review.since)}` : ''
      const review = run.pr ? reviewStatus(run.pr, es ? 'es' : 'en') : null
      if (review) return `${pr} ${review.text}${since}${reviewCommands(review)}`
      return es
        ? `${pr} esperando review; termina al mergearse o con /wololo done${since}`
        : `${pr} waiting on review; ends when it merges or with /wololo done${since}`
    }
    case 'waiting_ci':
    case 'waiting_tests': {
      // The wait names what it waits on first, and a note the orchestrator wrote before that wait began is about earlier work.
      const kind = status === 'waiting_ci' ? 'ci' : 'tests'
      const began = Math.min(...liveTasks(run).filter(t => t.kind === kind).map(t => t.started_at))
      const doing = run.doing && run.doing.since >= began ? run.doing.text : null
      const waits = [...(withAgents ? agentsSummary(run, nowSeconds) : []), ...tasksSummary(run, nowSeconds, kind)].join(', ')
      return [doing, waits].filter(Boolean).join(' · ')
    }
    case 'waiting_agents':
    case 'running':
      return [run.doing?.text, working].filter(Boolean).join(' · ')
    case 'done':
    case 'failed':
    case 'cancelled':
      return run.summary ?? ''
  }
}

export function itemsText(run: Run): string {
  if (run.stage?.id !== 'implement' || run.items.total === 0) return ''
  const es = run.lang === 'es'
  const current = run.items.current
  if (current) return `${es ? 'ítem' : 'item'} ${current.n} ${es ? 'de' : 'of'} ${run.items.total}`
  return `${run.items.done}/${run.items.total} ${t(run.lang, 'items')}`
}

export function header(run: Run, status: Status, nowSeconds: number): string {
  const parts = [`wololo ${runLabel(run, 32)}`, stageLabel(run)]
  const items = itemsText(run)
  if (items) parts.push(items)
  parts.push(activity(run, status, nowSeconds))
  return `[${parts.join(' · ')}]`
}

export function statusLine(run: Run, status: Status, nowSeconds: number): string {
  const stage = run.stage ? `${t(run.lang, 'stage')} ${stageLabel(run)}` : t(run.lang, 'noStage')
  return `${runLabel(run)} · ${stage} · ${activity(run, status, nowSeconds)}`
}

const DIGEST_TYPES: ReadonlySet<EventType> = new Set<EventType>([
  'stage.completed',
  'gate.resolved',
  'assumption',
  'decision',
  'corrected',
  'blocked',
  'unblocked',
  'item.committed',
  'item.verified',
  'change.verified',
  'final_review',
  'pr.opened',
  'pr.ready',
  'pr.commented',
  'pr.merge_state',
  'pr.review_state',
  'pr.findings_triaged',
  'pr.merge_failed',
  'mockup.published',
  'ci.updated',
  'run.finished',
  'stalled',
  'github.published',
  'branch.renamed',
  'base.changed',
])

export function sinceLastSeen(run: Run, events: readonly RunEvent[], sinceSeconds: number | null): string[] {
  const since = sinceSeconds ?? run.created_at
  return events
    .filter(e => e.ts > since && DIGEST_TYPES.has(e.type))
    .map(e => {
      const d = e.data
      const text = typeof d.text === 'string' ? d.text : typeof d.summary === 'string' ? d.summary : ''
      switch (e.type) {
        case 'stage.completed':
          return `✓ ${String(d.stage)}`
        case 'gate.resolved':
          return `✓ ${String(d.gate)}: ${String(d.outcome ?? 'approved')} (${String(d.by ?? 'user')})`
        case 'item.committed':
          return `✓ item ${String(d.n)} ${typeof d.title === 'string' ? d.title : ''}`.trim()
        case 'item.verified':
          return d.result === 'pass' ? '' : `✗ item ${String(d.n)}: ${String(d.result)}`
        case 'change.verified':
          return `✓ cambio verificado: ${Array.isArray(d.criteria) ? d.criteria.length : 0} criterios contra la base`
        case 'ci.updated':
          return `CI: ${String(d.state)}`
        case 'pr.opened':
          return `PR: ${String(d.url)}`
        case 'mockup.published':
          return `Mockup: ${String(d.url ?? (Array.isArray(d.files) ? d.files.join(', ') : ''))}`
        case 'pr.merge_state':
          return `PR: ${mergeStateText(d, 'es')}`
        case 'pr.review_state': {
          const review = isPrReview(d.review) ? reviewStatus({ review: d.review }, 'es') : null
          return review ? `PR: ${review.text}` : ''
        }
        case 'pr.findings_triaged':
          return `PR: ${triageText(d, 'es')}`
        case 'pr.merge_failed':
          return `PR: no se pudo aprobar y mergear${typeof d.reason === 'string' && d.reason ? `: ${d.reason}` : ''}`
        case 'pr.commented':
          return `PR: ${String(d.count)} comentario(s) nuevo(s) de ${Array.isArray(d.authors) ? d.authors.join(', ') : '?'}`
        case 'base.changed':
          return `Base: ${String(d.from ?? '?')} → ${String(d.to)}`
        case 'github.published':
          return `GitHub ${String(d.kind)}${d.mode === 'summary' ? ' (resumen)' : ''}: ${String(d.url ?? '')}`.trim()
        case 'blocked':
          return `⛔ ${String(d.reason)}`
        default:
          return `${e.type}: ${text}`.trim()
      }
    })
    .filter(line => line.length > 0)
}

export function nextSeq(run: Run): number {
  return run.last_seq + 1
}

// How the run answered a round of the review check: "hallazgos del review de a730a57: 2 corregidos, 1 justificado (en dc5e5ec)".
export function triageText(d: Record<string, unknown>, lang: Lang): string {
  const es = lang === 'es'
  const n = (x: unknown) => (typeof x === 'number' ? x : 0)
  const of = typeof d.reviewed === 'string' ? d.reviewed.slice(0, 7) : '?'
  const fixed = n(d.fixed)
  const justified = n(d.justified)
  const parts = es
    ? [`${fixed} ${fixed === 1 ? 'corregido' : 'corregidos'}`, `${justified} ${justified === 1 ? 'justificado' : 'justificados'}`]
    : [`${fixed} fixed`, `${justified} argued`]
  const commit = typeof d.commit === 'string' && d.commit ? ` (${es ? 'en' : 'in'} ${d.commit.slice(0, 7)})` : ''
  return `${es ? `hallazgos del review de ${of}` : `findings of the review of ${of}`}: ${parts.join(', ')}${commit}`
}

// "en la merge queue (2.º)", or how it stands there when it is not just waiting its turn.
export function queueText(queue: { position: number | null; state: string }, lang: Lang): string {
  const es = lang === 'es'
  const at = queue.position != null ? (es ? ` (${queue.position}.º)` : ` (#${queue.position})`) : ''
  const how: Record<string, [string, string]> = {
    AWAITING_CHECKS: ['esperando los checks', 'awaiting checks'],
    UNMERGEABLE: ['no se puede mergear', 'cannot merge'],
    LOCKED: ['bloqueada', 'locked'],
  }
  const extra = how[queue.state]
  return `${es ? 'en la merge queue' : 'in the merge queue'}${at}${extra ? ` · ${es ? extra[0] : extra[1]}` : ''}`
}

// What a pr.merge_state event says: conflicts found or gone, and the merge queue entered or left.
export function mergeStateText(d: Record<string, unknown>, lang: Lang): string {
  const es = lang === 'es'
  const parts: string[] = []
  if (d.conflicts === true) parts.push(es ? 'tiene conflictos con la base' : 'conflicts with its base')
  if (d.conflicts === false && d.was_conflicting === true) parts.push(es ? 'ya no tiene conflictos' : 'no longer conflicts')
  const q = d.queue as { position?: unknown; state?: unknown } | null | undefined
  if (q && typeof q.state === 'string') parts.push(queueText({ position: typeof q.position === 'number' ? q.position : null, state: q.state }, lang))
  if (q === null && d.was_queued === true) parts.push(es ? 'salió de la merge queue' : 'left the merge queue')
  return parts.join(' · ')
}

// Where a PR's review stands, as the mod read it from GitHub. `unanswered` counts the conversations whose last word is
// not the person's (their gh login, which the run also writes as): open review threads, and the PR's own comments and
// reviews taken as one. `checks` is the latest commit's, `failing` how many of them failed; `behind` that the base moved on.
export type PrReview = {
  decision: 'approved' | 'changes_requested' | 'review_required' | null
  approved_by: string[]
  changes_by: string[]
  requested: string[]
  unanswered: number
  checks: 'pending' | 'passing' | 'failing' | null
  failing: number
  behind: boolean
  // The project's own review, a check on the head commit (config.review.gate.check): missing where none is configured.
  gate?: PrGate | null
}

// Where the project's review check stands on the PR's head commit:
// - fresh: it reviewed this very commit; stale: the head moved on after the commit it reviewed;
// - running: it is reviewing now; requested: the person asked for it (config.review.gate.rerun) and it has not started;
// - failed: its last run did not finish; missing: the head commit has no such check.
// `reviewed` and `head` are short shas, `verdict` the check's title ("2 Medium", "Not reviewed since a730a57 · last: 2 Medium"),
// `at` when the state began (ISO).
export type PrGate = {
  state: 'fresh' | 'stale' | 'running' | 'requested' | 'failed' | 'missing'
  reviewed: string | null
  head: string | null
  verdict: string | null
  at: string | null
}

export type PrTriage = { reviewed: string; fixed: number; justified: number; commit: string | null; at: number }

const GATE_STATES = ['fresh', 'stale', 'running', 'requested', 'failed', 'missing']

export function isPrGate(value: unknown): value is PrGate {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return false
  const v = value as Record<string, unknown>
  const text = (x: unknown) => x === null || typeof x === 'string'
  return GATE_STATES.includes(v.state as string) && text(v.reviewed) && text(v.head) && text(v.verdict) && text(v.at)
}

export function isPrReview(value: unknown): value is PrReview {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return false
  const v = value as Record<string, unknown>
  const names = (x: unknown) => Array.isArray(x) && x.every(n => typeof n === 'string')
  return (
    (v.decision === null || ['approved', 'changes_requested', 'review_required'].includes(v.decision as string)) &&
    names(v.approved_by) &&
    names(v.changes_by) &&
    names(v.requested) &&
    typeof v.unanswered === 'number' &&
    (v.checks === null || ['pending', 'passing', 'failing'].includes(v.checks as string)) &&
    typeof v.failing === 'number' &&
    typeof v.behind === 'boolean' &&
    (v.gate === undefined || v.gate === null || isPrGate(v.gate))
  )
}

// Who has to move for the PR to merge: the person (approve or merge it), Claude (conflicts, a failing CI, changes asked,
// comments to answer), a reviewer, GitHub (its merge queue), or nobody while CI runs.
export type ReviewBall = 'you' | 'claude' | 'reviewer' | 'github' | 'wait'

// What the person can do about it from the run: approve it and merge (/wololo approve), or ask the project's review check to
// look again (/wololo review). `label` is the few words a badge shows, `text` the sentence.
export type ReviewAction = 'approve' | 'review'

// The commands a review status offers, as the card's detail line ends with them: " · /wololo approve · /wololo review".
export function reviewCommands(review: Pick<ReviewStatus, 'actions'>): string {
  return review.actions.map(action => ` · /wololo ${action}`).join('')
}

export type ReviewStatus = {
  key: string
  label: string
  text: string
  ball: ReviewBall
  tone: 'error' | 'warning' | 'claude' | 'success' | 'merged' | 'subtle'
  actions: ReviewAction[]
}

function people(names: string[], lang: Lang): string {
  const shown = names.slice(0, 2).map(n => `@${n}`)
  const more = names.length - shown.length
  return more > 0 ? `${shown.join(', ')} ${lang === 'es' ? `y ${more} más` : `and ${more} more`}` : shown.join(', ')
}

// The one thing that stands between a PR and its merge, first what blocks it: conflicts, the merge queue it is in, a
// failing CI, changes asked, comments to answer, CI running; then the project's review check running, people asked to review it,
// and last what waits on the person: approving it with its review check behind the head commit (their call), or ready.
// A PR nobody was asked to review waits on the person, who approves it. Null when the mod knows nothing of it yet.
export function reviewStatus(
  pr: { conflicts?: boolean; queue?: { position: number | null; state: string } | null; review?: PrReview | null; merging?: { at: number } | null },
  lang: Lang,
): ReviewStatus | null {
  const es = lang === 'es'
  const r = pr.review ?? null
  const say = (key: string, label: string, text: string, ball: ReviewBall, tone: ReviewStatus['tone'], actions: ReviewAction[] = []): ReviewStatus => ({
    key,
    label,
    text,
    ball,
    tone,
    actions,
  })
  if (pr.conflicts) {
    const text = es ? 'tiene conflictos con la base' : 'conflicts with its base'
    return say('conflicts', es ? 'conflictos' : 'conflicts', text, 'claude', 'error')
  }
  if (pr.queue) return say('queue', es ? 'en la merge queue' : 'in the merge queue', queueText(pr.queue, lang), 'github', pr.queue.state === 'UNMERGEABLE' ? 'error' : 'merged')
  if (pr.merging) {
    const text =
      r?.decision === 'approved'
        ? es ? 'aprobado · entrando a la merge queue' : 'approved · entering the merge queue'
        : es ? 'aprobando, después entra a la merge queue' : 'approving, then into the merge queue'
    return say('merging', es ? 'aprobando y mergeando' : 'approving and merging', text, 'claude', 'claude')
  }
  if (!r) return null
  if (r.checks === 'failing') {
    const n = r.failing > 0 ? ` (${r.failing})` : ''
    return say('ci_failing', es ? `CI falla${n}` : `CI failing${n}`, es ? `CI falla${n}` : `CI failing${n}`, 'claude', 'error')
  }
  if (r.decision === 'changes_requested') {
    const by = r.changes_by.length > 0 ? ` ${es ? 'por' : 'by'} ${people(r.changes_by, lang)}` : ''
    return say('changes', es ? 'cambios pedidos' : 'changes requested', es ? `cambios pedidos${by}` : `changes requested${by}`, 'claude', 'warning')
  }
  if (r.unanswered > 0) {
    const n = r.unanswered
    const text = es ? `${n} ${n === 1 ? 'comentario' : 'comentarios'} sin responder` : `${n} unanswered ${n === 1 ? 'comment' : 'comments'}`
    return say('unanswered', es ? `${n} sin responder` : `${n} unanswered`, text, 'claude', 'warning')
  }
  if (r.checks === 'pending') return say('ci_pending', es ? 'CI corriendo' : 'CI running', es ? 'CI corriendo' : 'CI running', 'wait', 'claude')
  const behind = r.behind ? (es ? ' · atrasado con la base' : ' · behind its base') : ''
  const g = r.gate ?? null
  if (g && (g.state === 'running' || g.state === 'requested')) {
    const on = g.head ? ` ${es ? 'sobre' : 'of'} ${g.head}` : ''
    const text =
      g.state === 'running'
        ? es ? `re-review en curso${on}` : `re-review running${on}`
        : es ? `re-review pedido${on}, sin empezar` : `re-review asked for${on}, not started`
    return say('rereview', es ? 're-review en curso' : 're-review running', text + behind, 'wait', 'subtle', ['approve'])
  }
  if (r.requested.length > 0 && r.decision !== 'approved') {
    const who = people(r.requested, lang)
    return say('review', es ? `esperando a ${who}` : `waiting on ${who}`, (es ? `esperando review de ${who}` : `waiting on review from ${who}`) + behind, 'reviewer', 'subtle')
  }
  if (g && g.state !== 'fresh') {
    const text =
      g.state === 'stale'
        ? es
          ? `commits sin re-revisar: el review vio ${g.reviewed ?? '?'} y el PR está en ${g.head ?? '?'}`
          : `commits not re-reviewed: the review saw ${g.reviewed ?? '?'} and the PR is at ${g.head ?? '?'}`
        : g.state === 'failed'
          ? es ? 'el review no terminó' : 'the review did not finish'
          : es ? 'sin review de este commit' : 'no review of this commit'
    return say('your_call', es ? 'decidís vos' : 'your call', text + behind, 'you', 'warning', ['approve', 'review'])
  }
  const reviewed = g ? (es ? ` · review al día${g.verdict ? ` (${g.verdict})` : ''}` : ` · review up to date${g.verdict ? ` (${g.verdict})` : ''}`) : ''
  if (r.decision === 'approved') {
    const by = r.approved_by.length > 0 ? ` ${es ? 'por' : 'by'} ${people(r.approved_by, lang)}` : ''
    return say('ready', es ? 'listo para mergear' : 'ready to merge', (es ? `aprobado${by} · listo para mergear` : `approved${by} · ready to merge`) + reviewed + behind, 'you', 'success', ['approve'])
  }
  if (r.decision === null) return say('ready', es ? 'listo para mergear' : 'ready to merge', (es ? 'listo para mergear' : 'ready to merge') + reviewed + behind, 'you', 'success', ['approve'])
  return say('ready', es ? 'listo para aprobar' : 'ready to approve', (es ? 'listo para aprobar' : 'ready to approve') + reviewed + behind, 'you', 'success', ['approve'])
}
