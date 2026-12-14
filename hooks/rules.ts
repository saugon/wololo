import { type BudgetName, type EventType, MODEL_EVENTS, type Run, STAGES, type Snapshot, type StageId, activeMinutes, stageIndex } from './model'

export const STAGE_FILES: Record<StageId, string> = {
  context: '01-context.md',
  definition: '02-definition.md',
  mockup: 'mockup.md',
  gate_a: 'gates.md',
  plan: '03-plan.md',
  implement: '04-implement.md',
  evidence: '05-evidence.md',
  gate_b: 'gates.md',
  pr: '06-pr.md',
}

export function stageForFile(name: string): StageId | null {
  const match = Object.entries(STAGE_FILES).find(([, file]) => file === name && file !== 'gates.md')
  return match ? (match[0] as StageId) : null
}

function text(value: unknown): boolean {
  return typeof value === 'string' && value.trim().length > 0
}

function isGate(id: StageId): boolean {
  return STAGES[stageIndex(id)]?.isGate === true
}

// The AskUserQuestion header each gate is asked under, as stages/gates.md names it to the person.
const GATE_HEADERS: Partial<Record<StageId, readonly string[]>> = {
  gate_a: ['Aprobar spec', 'Approve spec'],
  gate_b: ['Aprobar PR', 'Approve PR'],
}
const APPROVAL = /^\s*(aprobar|approve)\b/i

// A gate the run passes by itself: every gate in full mode, and Aprobar PR when the change is approved on the PR.
function selfResolved(run: Run, id: StageId): boolean {
  return run.mode === 'full' || (id === 'gate_b' && run.review === 'pr')
}

function gateResolved(run: Run, id: StageId): boolean {
  return run.gates[id]?.resolved_at != null
}

// minutes_per_item scales budgets.run_minutes to the plan: see runMinutesFor.
export type Budgets = Record<BudgetName, number> & { minutes_per_item?: number }

// What a run of the plan's size takes besides its items: context, definition, plan, evidence and the PR.
export const RUN_OVERHEAD_MINUTES = 90

// The run's minutes before any extension: budgets.run_minutes, or more when the plan needs it, the overhead plus minutes_per_item for
// each item in it (an item the review adds grows it; a retry of the same item does not). The limit is then for what nobody planned:
// an item that will not pass, retries that do not end.
export function runMinutesFor(run: Run, budgets: Budgets): number {
  const perItem = budgets.minutes_per_item ?? 0
  if (budgets.run_minutes <= 0 || perItem <= 0 || run.items.total === 0) return budgets.run_minutes
  return Math.max(budgets.run_minutes, RUN_OVERHEAD_MINUTES + perItem * run.items.total)
}

const BUDGET_WHAT: Record<BudgetName, string> = {
  design_reversals: 'design reversals for one item',
  ci_fix_attempts: 'CI fixes',
  run_minutes: "minutes of the run's own work",
}

// A spent budget stops the run in every mode: the person decides whether it goes on.
function overBudget(run: Run, type: string, data: Record<string, unknown>, budgets: Budgets): string | null {
  const base = (name: BudgetName) => (name === 'run_minutes' ? runMinutesFor(run, budgets) : budgets[name])
  const allowed = (name: BudgetName) => base(name) * (1 + (run.counts.budget_extensions?.[name] ?? 0)) + (run.counts.budget_added?.[name] ?? 0)
  const spent = (name: BudgetName, used: number) =>
    `${Math.round(allowed(name))} ${BUDGET_WHAT[name]} (budgets.${name}${name === 'run_minutes' ? ', scaled to the plan,' : ''} and its extensions) are spent, ${Math.round(used)} used: record blocked, ask the person how much to add (offer amounts), and record unblocked {budget: "${name}", amount} with what they chose.`
  if (type === 'item.started' && data.reversal === true) {
    const used = run.counts.reversals_by_item?.[Number(data.n)] ?? 0
    if (used >= allowed('design_reversals')) return spent('design_reversals', used)
  }
  if (type === 'item.started' && run.stage?.id === 'pr') {
    const failures = run.counts.ci_failures ?? 0
    if (failures > allowed('ci_fix_attempts')) return spent('ci_fix_attempts', failures - 1)
  }
  const forward = type === 'stage.entered' && stageIndex(data.stage as StageId) > (run.stage?.index ?? -1)
  // budgets.run_minutes 0 (or --no-time-limit) is no limit on the run's minutes.
  if ((forward || type === 'item.started') && budgets.run_minutes > 0) {
    const minutes = activeMinutes(run)
    if (minutes > allowed('run_minutes')) return spent('run_minutes', minutes)
  }
  return null
}

// The implement stage ends only once the complete change was checked and reviewed on the code as committed now (head_tree, which the
// mod adds): its gates and its tests against the base (change.verified), then its review (final_review).
function finalChecksMissing(run: Run, data: Record<string, unknown>): string | null {
  const verified = run.change_verified
  const check = 'run config.gates.branch and the touched tests (tests {scope: "touched"}), run the tests against the base (against_base), and record change.verified {criteria}'
  if (!verified) return `The implement stage ends after the change is verified as a whole: ${check}.`
  if (typeof data.head_tree === 'string' && verified.tree !== data.head_tree)
    return `The code changed after change.verified: ${check} again on what is committed now.`
  const review = run.final_review
  const how = 'review the whole change (config.review.reviewer, and config.review.final\'s skill when tests {scope: "touched"} says it runs), fix what it finds through the implement loop, and record final_review {verdict, findings}'
  if (!review) return `The implement stage ends after the final review: ${how}.`
  if (review.verdict !== 'pass') return `The last final review found ${review.findings} to fix: ${how} again once they are fixed.`
  if (typeof data.head_tree === 'string' && review.tree !== data.head_tree)
    return `The code changed after the final review passed: ${how} again on what is committed now.`
  return null
}

export function checkEvent(
  run: Run,
  type: string,
  data: Record<string, unknown>,
  budgets?: Budgets,
  options: { finalChecks?: boolean } = {},
): string | null {
  if (!MODEL_EVENTS.has(type as EventType)) return `Unknown event type "${type}". Allowed: ${[...MODEL_EVENTS].join(', ')}.`
  if (run.outcome) return `The run already finished (${run.outcome}). Start a new one with /wololo.`
  const budget = budgets ? overBudget(run, type, data, budgets) : null
  if (budget) return budget

  switch (type as EventType) {
    case 'stage.entered': {
      const target = data.stage as StageId
      const ti = stageIndex(target)
      if (ti < 0) return `Unknown stage "${String(data.stage)}". Stages: ${STAGES.map(s => s.id).join(', ')}.`
      const ci = run.stage?.index ?? -1
      if (ti <= ci) return text(data.reason) ? null : `Going back to ${target} needs data.reason.`
      const current = run.stage?.id
      if (current && isGate(current) && !gateResolved(run, current) && !selfResolved(run, current)) {
        return `${current} is not resolved. Ask the person with AskUserQuestion, then record gate.resolved.`
      }
      for (const skipped of STAGES.slice(ci + 1, ti)) {
        if (skipped.isGate && selfResolved(run, skipped.id)) continue
        if (skipped.isGate && !gateResolved(run, skipped.id)) return `${skipped.id} must be resolved before ${target}.`
        if (!skipped.isGate)
          return `Enter ${skipped.id} before ${target}; a stage that does not apply is entered and completed with a note.`
      }
      return null
    }
    case 'instance.used':
      if (data.slot === null) return null
      if (typeof data.slot !== 'number' || !Number.isInteger(data.slot) || data.slot < 0)
        return 'instance.used needs data.slot, the instance the person asked for (a whole number), or null to follow the work tree\'s again.'
      return text(data.reason) ? null : 'instance.used needs data.reason: why this instance and not the work tree\'s.'
    case 'base.changed':
      return text(data.to) ? null : 'base.changed needs data.to, the branch the run now builds on.'
    case 'stage.completed':
      if (stageIndex(data.stage as StageId) < 0) return `Unknown stage "${String(data.stage)}".`
      return data.stage === 'implement' && options.finalChecks ? finalChecksMissing(run, data) : null
    case 'mockup.published':
      if (run.stage?.id !== 'mockup') return 'mockup.published comes in the mockup stage; to change the mockup later, go back to it with stage.entered {stage: "mockup", reason}.'
      if (!Array.isArray(data.files) || data.files.length === 0 || !data.files.every(text))
        return 'data.files (the mockup\'s files, relative to run_dir/mockup) is required.'
      return data.url === undefined || data.url === null || text(data.url) ? null : 'data.url is the mockup\'s page on claude.ai, or null when it stayed a local file.'
    case 'change.verified': {
      if (run.stage?.id !== 'implement') return 'change.verified comes in the implement stage, after the last item.'
      if (!Array.isArray(data.criteria)) return 'data.criteria lists each acceptance criterion: {scenario, tests: [files], failed_on_base: true|false, why?}.'
      if (data.criteria.length === 0)
        return text(data.note) ? null : 'data.criteria is empty: say in data.note why no criterion has a test (no behaviour change, only docs).'
      const bad = data.criteria.find(
        (c: unknown) =>
          !c || typeof c !== 'object' || !text((c as Record<string, unknown>).scenario) || !((c as Record<string, unknown>).failed_on_base === true || text((c as Record<string, unknown>).why)),
      )
      return bad
        ? 'Each criterion needs scenario, the tests that prove it, and failed_on_base: true (its test failed against the base\'s code), or why: the reason it cannot fail there (a refactor with no change in behaviour). A test that passes against the base proves nothing: make it fail there first.'
        : null
    }
    case 'final_review':
      if (run.stage?.id !== 'implement') return 'final_review comes in the implement stage, after the last item.'
      if (!['pass', 'fail'].includes(String(data.verdict))) return 'data.verdict must be pass (nothing left to fix) or fail.'
      return typeof data.findings === 'number' ? null : 'data.findings (how many the review reported) is required.'
    case 'gate.requested':
    case 'gate.resolved': {
      const gate = data.gate as StageId
      if (stageIndex(gate) < 0 || !isGate(gate)) return `"${String(data.gate)}" is not a gate. Gates: gate_a, gate_b.`
      if (type === 'gate.requested') return null
      const by = data.by ?? 'user'
      if (by === 'auto')
        return selfResolved(run, gate) ? null : `Only a full-autonomy run, or Aprobar PR when the change is approved on the PR, resolves a gate by itself; this run is ${run.mode}.`
      const requested = run.gates[gate]?.requested_at
      if (requested === undefined) return `Enter ${gate} (or record gate.requested) before resolving it.`
      const outcome = String(data.outcome ?? 'approved')
      if (!['approved', 'changes', 'rejected'].includes(outcome)) return 'data.outcome must be approved, changes or rejected.'
      const headers = GATE_HEADERS[gate] ?? []
      const answer = run.last_answer && run.last_answer.at >= requested ? run.last_answer : null
      const pair = answer?.pairs.find(p => headers.some(header => header.toLowerCase() === p.header.trim().toLowerCase()))
      if (!pair) {
        return `${gate} needs the person's answer to its own question: ask with AskUserQuestion under the header "${headers[0] ?? gate}" after requesting it (a cancelled dialog is no answer), then record gate.resolved.`
      }
      if (outcome === 'approved' && !APPROVAL.test(pair.answer)) {
        return `The person answered "${pair.answer}", which is not an approval: apply it, ask again, and record the outcome they chose.`
      }
      return null
    }
    case 'review.waiting':
      if (run.stage?.id !== 'pr') return 'review.waiting comes in the pr stage, once the PR is open and ready.'
      return run.pr?.number ? null : 'review.waiting needs the PR: record pr.opened {url, number} first.'
    case 'risk.set':
      return ['low', 'high', 'unknown'].includes(String(data.risk)) ? null : 'data.risk must be low, high or unknown.'
    case 'plan.ready':
      return Array.isArray(data.items) && data.items.length > 0 ? null : 'data.items must list the plan items (titles).'
    case 'item.started':
    case 'item.verified':
      return typeof data.n === 'number' ? null : 'data.n (the item number) is required.'
    case 'item.reviewed':
    case 'item.committed': {
      if (typeof data.n !== 'number') return 'data.n (the item number) is required.'
      const item = run.items.list?.find(entry => entry.n === data.n)
      // Each item passes its gates and its tests before its commit; the review is of the whole change, once it is complete.
      if (!item?.verified) return `Item ${data.n} has not passed its gates and tests since it started: run them (tests {scope: "item"}) and record item.verified before ${type === 'item.reviewed' ? 'reviewing' : 'committing'} it.`
      if (type === 'item.reviewed') return null
      if (item.verified.tree && typeof data.commit_tree === 'string' && data.commit_tree !== item.verified.tree)
        return `The commit of item ${data.n} is not the tree that passed its gates and tests: something changed after. Run them again, then commit.`
      return null
    }
    case 'paused':
      return text(data.note) ? null : 'data.note is required: where the run stopped and what comes next.'
    case 'doing':
      return text(data.text) ? null : 'data.text is required: one plain sentence on what is being done and why.'
    case 'assumption':
    case 'decision':
    case 'corrected':
      return text(data.text) ? null : 'data.text is required.'
    case 'blocked':
      return text(data.reason) ? null : 'data.reason is required.'
    case 'unblocked': {
      if (data.budget === undefined) return null
      if (!['design_reversals', 'ci_fix_attempts', 'run_minutes'].includes(String(data.budget)))
        return 'data.budget must be design_reversals, ci_fix_attempts or run_minutes.'
      // Extending a budget is the person's call, in every mode. Their answer lifts the block by itself, so what counts is an answer
      // after the latest block, lifted or not, and each answer extends once.
      const since = run.blocked?.since ?? run.block_since ?? undefined
      if (since === undefined || !run.last_answer || run.last_answer.at < since)
        return 'Extending a budget needs the person: record blocked, ask with AskUserQuestion, then record unblocked {budget, amount}.'
      if (typeof data.amount !== 'number' || !Number.isInteger(data.amount) || data.amount <= 0)
        return `data.amount is required: how much the person added to ${String(data.budget)}, a whole number above 0 in its unit (minutes for run_minutes).`
      return null
    }
    case 'debate.turn':
      return text(data.role) ? null : 'data.role is required.'
    case 'signing.deferred':
      return typeof data.n === 'number' && text(data.sha) ? null : 'data.n (the item) and data.sha (the unsigned commit) are required.'
    case 'signing.done':
      return typeof data.count === 'number' ? null : 'data.count (how many commits were signed) is required.'
    case 'pr.opened':
      return text(data.url) ? null : 'data.url is required.'
    case 'ci.updated':
      return ['pending', 'passing', 'failing'].includes(String(data.state)) ? null : 'data.state must be pending, passing or failing.'
    case 'run.finished':
      return ['done', 'failed', 'cancelled'].includes(String(data.outcome)) ? null : 'data.outcome must be done, failed or cancelled.'
    default:
      return null
  }
}

export function hintFor(type: string, data: Record<string, unknown>, root: string): string | null {
  if (type !== 'stage.entered') return null
  const file = STAGE_FILES[data.stage as StageId]
  return file ? `Read ${root}/stages/${file} before working on this stage.` : null
}

// What each gate approved, and where the run goes back to redo it when that changed since: the earliest stage that makes
// what changed.
const GUARDED: ReadonlyArray<{ gate: StageId; keys: ReadonlyArray<keyof Snapshot>; back: Partial<Record<keyof Snapshot, StageId>> }> = [
  { gate: 'gate_a', keys: ['spec', 'mockup'], back: { spec: 'definition', mockup: 'mockup' } },
  { gate: 'gate_b', keys: ['spec', 'plan', 'tree'], back: { spec: 'implement', plan: 'implement', tree: 'implement' } },
]
const WHAT: Record<keyof Snapshot, string> = { spec: 'spec.md', mockup: 'the mockup', plan: 'plan.md', tree: 'the committed code' }

// Moving forward, or opening the PR, on something other than what a gate approved: the gate has to see it again.
export function changedSinceApproval(run: Run, type: string, data: Record<string, unknown>, current: Snapshot): string | null {
  const forward = type === 'stage.entered' && stageIndex(data.stage as StageId) > (run.stage?.index ?? -1)
  if (!forward && type !== 'pr.opened') return null
  for (const { gate, keys, back } of GUARDED) {
    // Changes the review asked for on an open PR go out under the approval the PR already had.
    if (gate === 'gate_b' && run.rework) continue
    const approved = run.gates[gate]?.snapshot
    if (!approved || run.gates[gate]?.resolved_at == null) continue
    // A key the approval did not record (a run from before it) is not checked.
    const changed = keys.filter(key => key in approved && (approved[key] ?? null) !== (current[key] ?? null))
    if (changed.length > 0) {
      const name = gate === 'gate_a' ? 'Aprobar spec' : 'Aprobar PR'
      const to = changed.map(key => back[key] ?? 'implement').sort((a, b) => stageIndex(a) - stageIndex(b))[0]
      return `${changed.map(key => WHAT[key]).join(' and ')} changed after ${name} approved it: go back with stage.entered {stage: "${to}", reason}, and ask ${name} again.`
    }
  }
  return null
}
