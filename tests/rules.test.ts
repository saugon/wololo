import { expect, test } from 'claude-code/testing'

import { type RunEvent, deriveStatus, rebuild } from '../hooks/model'
import { changedSinceApproval, checkEvent, runMinutesFor, stageForFile } from '../hooks/rules'

function runAt(mode: string, extra: Array<[RunEvent['type'], Record<string, unknown>, number]> = []) {
  const list: Array<[RunEvent['type'], Record<string, unknown>, number]> = [
    ['run.started', { title: 't', source: { kind: 'text', ref: 'x', url: null }, mode }, 1],
    ['stage.entered', { stage: 'context' }, 2],
    ...extra,
  ]
  return rebuild(
    'r1',
    list.map(([type, data, ts], i) => ({ v: 1, seq: i + 1, ts, run: 'r1', type, data })),
  )
}

test('stages cannot be skipped', async () => {
  expect(checkEvent(runAt('checkpoints'), 'stage.entered', { stage: 'definition' })).toBe(null)
  expect(checkEvent(runAt('checkpoints'), 'stage.entered', { stage: 'plan' })).toMatch(/definition/)
})

test('outside full mode a gate needs an answer given after it was requested', async () => {
  const atGate = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
  ])
  expect(checkEvent(atGate, 'stage.entered', { stage: 'plan' })).toMatch(/gate_a is not resolved/)
  expect(checkEvent(atGate, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toMatch(/AskUserQuestion/)
  expect(checkEvent(atGate, 'gate.resolved', { gate: 'gate_a', by: 'auto' })).toMatch(/full-autonomy/)
  const answered = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Aprobar (Recomendado)' }], answered: true }, 5],
  ])
  expect(checkEvent(answered, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toBe(null)
})

function atGateA(answer: Record<string, unknown>) {
  return runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
    ['question.answered', answer, 5],
  ])
}

test('a gate is answered by its own question, and a cancelled dialog answers nothing', async () => {
  const cancelled = atGateA({ pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: '' }], answered: false })
  expect(checkEvent(cancelled, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toMatch(/cancelled dialog/)
  const elsewhere = atGateA({ pairs: [{ header: 'Commit', question: '¿Cómo sigo?', answer: 'Aprobar' }], answered: true })
  expect(checkEvent(elsewhere, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toMatch(/Aprobar spec/)
  const english = atGateA({ pairs: [{ header: 'Approve spec', question: 'Approve?', answer: 'Approve (Recommended)' }], answered: true })
  expect(checkEvent(english, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toBe(null)
})

test('only an approving answer approves a gate, and changes leave it pending until asked again', async () => {
  const adjust = atGateA({ pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Ajustar' }], answered: true })
  expect(checkEvent(adjust, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toMatch(/not an approval/)
  expect(checkEvent(adjust, 'gate.resolved', { gate: 'gate_a', outcome: 'changes' })).toBe(null)
  const changed = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Ajustar' }], answered: true }, 5],
    ['gate.resolved', { gate: 'gate_a', outcome: 'changes', by: 'user' }, 6],
  ])
  expect(checkEvent(changed, 'stage.entered', { stage: 'plan' })).toMatch(/gate_a is not resolved/)
  const approved = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Ajustar' }], answered: true }, 5],
    ['gate.resolved', { gate: 'gate_a', outcome: 'changes', by: 'user' }, 6],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Aprobar (Recomendado)' }], answered: true }, 7],
    ['gate.resolved', { gate: 'gate_a', outcome: 'approved', by: 'user' }, 8],
  ])
  expect(checkEvent(approved, 'stage.entered', { stage: 'plan' })).toBe(null)
})

test('a full run may skip gates and resolve them by itself', async () => {
  const full = runAt('full', [['stage.entered', { stage: 'mockup' }, 3]])
  expect(checkEvent(full, 'stage.entered', { stage: 'plan' })).toBe(null)
  expect(checkEvent(runAt('full', [['stage.entered', { stage: 'definition' }, 3]]), 'stage.entered', { stage: 'plan' })).toMatch(/Enter mockup before plan/)
  expect(checkEvent(full, 'gate.resolved', { gate: 'gate_a', by: 'auto' })).toBe(null)
})

test('events carry the fields the dashboard needs', async () => {
  const run = runAt('checkpoints')
  expect(checkEvent(run, 'assumption', {})).toMatch(/text/)
  expect(checkEvent(run, 'item.committed', { n: 'one' })).toMatch(/n/)
  expect(checkEvent(run, 'run.finished', { outcome: 'ok' })).toMatch(/outcome/)
  expect(checkEvent(run, 'question.asked', {})).toMatch(/Unknown event type/)
})

test('going back needs a reason', async () => {
  const run = runAt('checkpoints', [['stage.entered', { stage: 'definition' }, 3]])
  expect(checkEvent(run, 'stage.entered', { stage: 'context' })).toMatch(/reason/)
  expect(checkEvent(run, 'stage.entered', { stage: 'context', reason: 'the spec contradicts the code' })).toBe(null)
})

test('stage files map back to stages, the shared gates file does not', async () => {
  expect(stageForFile('03-plan.md')).toBe('plan')
  expect(stageForFile('gates.md')).toBe(null)
})

test('a deferred signature names the item and the commit', async () => {
  const run = runAt('checkpoints')
  expect(checkEvent(run, 'signing.deferred', { n: 1 })).toMatch(/sha/)
  expect(checkEvent(run, 'signing.deferred', { n: 1, sha: 'abc123' })).toBe(null)
  expect(checkEvent(run, 'signing.done', { count: 3 })).toBe(null)
})

const approvedSpec = { spec: 'aaa', plan: null, tree: 't1' }

function pastGateA() {
  return runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Aprobar' }], answered: true }, 5],
    ['gate.resolved', { gate: 'gate_a', outcome: 'approved', by: 'user', snapshot: approvedSpec }, 6],
    ['stage.entered', { stage: 'plan' }, 7],
  ])
}

test('moving on after a gate needs what it approved unchanged', async () => {
  const run = pastGateA()
  expect(changedSinceApproval(run, 'stage.entered', { stage: 'implement' }, { spec: 'aaa', plan: 'p1', tree: 't2' })).toBe(null)
  expect(changedSinceApproval(run, 'stage.entered', { stage: 'implement' }, { spec: 'bbb', plan: 'p1', tree: 't2' })).toMatch(
    /spec\.md changed after Aprobar spec approved it: go back with stage\.entered \{stage: "definition"/,
  )
  // Going back is how to redo it, and is never refused for it.
  expect(changedSinceApproval(run, 'stage.entered', { stage: 'definition', reason: 'x' }, { spec: 'bbb', plan: null, tree: 't1' })).toBe(null)
})

test('opening the PR needs the code, spec and plan Aprobar PR saw', async () => {
  const run = runAt('full', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['gate.resolved', { gate: 'gate_a', by: 'auto', snapshot: approvedSpec }, 4],
    ['gate.resolved', { gate: 'gate_b', by: 'auto', snapshot: { spec: 'aaa', plan: 'p1', tree: 't9' } }, 5],
  ])
  expect(changedSinceApproval(run, 'pr.opened', { url: 'u' }, { spec: 'aaa', plan: 'p1', tree: 't9' })).toBe(null)
  expect(changedSinceApproval(run, 'pr.opened', { url: 'u' }, { spec: 'aaa', plan: 'p1', tree: 't10' })).toMatch(/the committed code changed after Aprobar PR.*"implement"/)
})

test('going back before a gate reopens it, so it is asked again', async () => {
  const back = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'gate_a' }, 4],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Aprobar' }], answered: true }, 5],
    ['gate.resolved', { gate: 'gate_a', outcome: 'approved', by: 'user', snapshot: approvedSpec }, 6],
    ['stage.entered', { stage: 'plan' }, 7],
    ['stage.entered', { stage: 'definition', reason: 'the spec changed' }, 8],
    ['stage.entered', { stage: 'gate_a' }, 9],
  ])
  expect(back.gates.gate_a?.resolved_at).toBe(null)
  expect(checkEvent(back, 'stage.entered', { stage: 'plan' })).toMatch(/gate_a is not resolved/)
  // The answer given before going back no longer counts.
  expect(checkEvent(back, 'gate.resolved', { gate: 'gate_a', outcome: 'approved' })).toMatch(/its own question/)
})

const budgets = { design_reversals: 2, ci_fix_attempts: 2, run_minutes: 240 }

function implementing(extra: Array<[RunEvent['type'], Record<string, unknown>, number]> = []) {
  return runAt('full', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'plan' }, 4],
    ['stage.entered', { stage: 'implement' }, 5],
    ...extra,
  ])
}

test('an item gets as many design reversals as the budget allows, then the person decides', async () => {
  const twice = implementing([
    ['item.started', { n: 1, title: 'a' }, 6],
    ['item.started', { n: 1, title: 'a', reversal: true }, 7],
    ['item.started', { n: 1, title: 'a', reversal: true }, 8],
  ])
  expect(checkEvent(twice, 'item.started', { n: 1, title: 'a', reversal: true }, budgets)).toMatch(/budgets\.design_reversals.*record blocked/)
  expect(checkEvent(twice, 'item.started', { n: 2, title: 'b', reversal: true }, budgets)).toBe(null)
  // The person cannot be skipped: unblocking needs their answer after the block.
  const blocked = implementing([
    ['item.started', { n: 1, title: 'a', reversal: true }, 7],
    ['item.started', { n: 1, title: 'a', reversal: true }, 8],
    ['blocked', { reason: 'budget' }, 9],
  ])
  expect(checkEvent(blocked, 'unblocked', { budget: 'design_reversals', amount: 1 })).toMatch(/needs the person/)
  const extended = implementing([
    ['item.started', { n: 1, title: 'a', reversal: true }, 7],
    ['item.started', { n: 1, title: 'a', reversal: true }, 8],
    ['blocked', { reason: 'budget' }, 9],
    ['question.answered', { pairs: [{ header: 'Presupuesto', question: '¿Sigo?', answer: 'Sí' }], answered: true }, 10],
  ])
  expect(checkEvent(extended, 'unblocked', { budget: 'design_reversals' })).toMatch(/data\.amount is required/)
  expect(checkEvent(extended, 'unblocked', { budget: 'design_reversals', amount: 0 })).toMatch(/data\.amount is required/)
  expect(checkEvent(extended, 'unblocked', { budget: 'design_reversals', amount: 1 })).toBe(null)
  const after = implementing([
    ['item.started', { n: 1, title: 'a', reversal: true }, 7],
    ['item.started', { n: 1, title: 'a', reversal: true }, 8],
    ['blocked', { reason: 'budget' }, 9],
    ['question.answered', { pairs: [{ header: 'Presupuesto', question: '¿Sigo?', answer: 'Sí' }], answered: true }, 10],
    ['unblocked', { budget: 'design_reversals', amount: 1 }, 11],
  ])
  expect(checkEvent(after, 'item.started', { n: 1, title: 'a', reversal: true }, budgets)).toBe(null)
})

test('CI gets as many fixes as the budget allows', async () => {
  const pr = runAt('full', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'pr' }, 4],
    ['pr.opened', { url: 'u', number: 1 }, 5],
    ['ci.updated', { state: 'failing' }, 6],
    ['ci.updated', { state: 'failing' }, 7],
  ])
  expect(checkEvent(pr, 'item.started', { n: 9, title: 'fix CI' }, budgets)).toBe(null)
  const spent = runAt('full', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'pr' }, 4],
    ['pr.opened', { url: 'u', number: 1 }, 5],
    ['ci.updated', { state: 'failing' }, 6],
    ['ci.updated', { state: 'failing' }, 7],
    ['ci.updated', { state: 'failing' }, 8],
  ])
  expect(checkEvent(spent, 'item.started', { n: 9, title: 'fix CI' }, budgets)).toMatch(/budgets\.ci_fix_attempts/)
})

test("a run that spent its minutes stops moving on until the person extends them", async () => {
  const long = implementing()
  long.time = { implement: { work: 200 * 60, agents: 50 * 60, tests: 0, you: 600 * 60, roles: {} } }
  expect(checkEvent(long, 'item.started', { n: 1, title: 'a' }, budgets)).toMatch(/budgets\.run_minutes/)
  expect(checkEvent(long, 'stage.entered', { stage: 'evidence' }, budgets)).toMatch(/budgets\.run_minutes/)
  // 0 minutes, as --no-time-limit sets, is no limit.
  expect(checkEvent(long, 'item.started', { n: 1, title: 'a' }, { ...budgets, run_minutes: 0 })).toBe(null)
  expect(checkEvent(long, 'stage.entered', { stage: 'evidence' }, { ...budgets, run_minutes: 0 })).toBe(null)
  // Waiting for the person does not count.
  long.time = { implement: { work: 100 * 60, agents: 50 * 60, tests: 0, you: 600 * 60, roles: {} } }
  expect(checkEvent(long, 'item.started', { n: 1, title: 'a' }, budgets)).toBe(null)
})

test('the answer that lifts a budget block can still extend it, by the amount the person chose, and only once', async () => {
  const time = { implement: { work: 25 * 60, agents: 226 * 60, tests: 0, you: 0, roles: {} } }
  // What run #4734 went through: the answer lifts the block by itself, before the orchestrator records the extension.
  const answered = implementing([
    ['blocked', { reason: 'run_minutes agotado (251 de 240)' }, 9],
    ['question.answered', { pairs: [{ header: 'Presupuesto', question: '¿Cómo sigo?', answer: 'Extender 120 min' }], answered: true }, 10],
    ['unblocked', { auto: true, by: 'answer' }, 10],
  ])
  answered.time = time
  expect(answered.blocked).toBe(null)
  expect(checkEvent(answered, 'unblocked', { budget: 'run_minutes', amount: 120 })).toBe(null)
  const extended = implementing([
    ['blocked', { reason: 'run_minutes agotado (251 de 240)' }, 9],
    ['question.answered', { pairs: [{ header: 'Presupuesto', question: '¿Cómo sigo?', answer: 'Extender 120 min' }], answered: true }, 10],
    ['unblocked', { auto: true, by: 'answer' }, 10],
    ['unblocked', { budget: 'run_minutes', amount: 120 }, 11],
  ])
  extended.time = time
  expect(extended.counts.budget_added).toEqual({ run_minutes: 120 })
  expect(checkEvent(extended, 'item.started', { n: 13, title: 'm' }, budgets)).toBe(null)
  // The same answer does not extend twice.
  expect(checkEvent(extended, 'unblocked', { budget: 'run_minutes', amount: 120 })).toMatch(/needs the person/)
  // 120 more is 360 in all: past that, it stops again, and says how many it allowed.
  extended.time = { implement: { work: 25 * 60, agents: 340 * 60, tests: 0, you: 0, roles: {} } }
  expect(checkEvent(extended, 'item.started', { n: 14, title: 'n' }, budgets)).toMatch(/^360 minutes .*amount/)
})

test('an item commits once its gates and tests passed, on the tree that passed them, with no review of its own', async () => {
  const started = implementing([['item.started', { n: 1, title: 'a' }, 6]])
  expect(checkEvent(started, 'item.committed', { n: 1, sha: 's', commit_tree: 'tA' })).toMatch(/gates and tests/)
  const verified = implementing([
    ['item.started', { n: 1, title: 'a' }, 6],
    ['item.verified', { n: 1, result: 'pass', worktree_tree: 'tA' }, 7],
  ])
  expect(checkEvent(verified, 'item.committed', { n: 1, sha: 's', commit_tree: 'tA' })).toBe(null)
  expect(checkEvent(verified, 'item.committed', { n: 1, sha: 's', commit_tree: 'tB' })).toMatch(/not the tree that passed/)
  // A review of the item is still taken, though none is asked for.
  expect(checkEvent(verified, 'item.reviewed', { n: 1, findings: 0, verdict: 'ok' })).toBe(null)
  // A failed check, or a new attempt, needs them again.
  const failedAgain = implementing([
    ['item.started', { n: 1, title: 'a' }, 6],
    ['item.verified', { n: 1, result: 'pass', worktree_tree: 'tA' }, 7],
    ['item.verified', { n: 1, result: 'fail' }, 8],
  ])
  expect(checkEvent(failedAgain, 'item.committed', { n: 1, sha: 's', commit_tree: 'tA' })).toMatch(/gates and tests/)
  const retried = implementing([
    ['item.started', { n: 1, title: 'a' }, 6],
    ['item.verified', { n: 1, result: 'pass', worktree_tree: 'tA' }, 7],
    ['item.started', { n: 1, title: 'a', reversal: true }, 8],
  ])
  expect(checkEvent(retried, 'item.committed', { n: 1, sha: 's', commit_tree: 'tA' })).toMatch(/gates and tests/)
})

test('a run approved on the PR passes Aprobar PR by itself, and still asks Aprobar spec', async () => {
  const onPr = runAt('checkpoints', [])
  onPr.review = 'pr'
  expect(checkEvent(onPr, 'gate.resolved', { gate: 'gate_b', outcome: 'approved', by: 'auto' })).toBe(null)
  expect(checkEvent(onPr, 'gate.resolved', { gate: 'gate_a', outcome: 'approved', by: 'auto' })).toMatch(/full-autonomy/)
  const local = runAt('checkpoints', [])
  expect(checkEvent(local, 'gate.resolved', { gate: 'gate_b', outcome: 'approved', by: 'auto' })).toMatch(/full-autonomy/)
  const started = rebuild('r1', [
    { v: 1, seq: 1, ts: 1, run: 'r1', type: 'run.started', data: { title: 't', source: { kind: 'text', ref: 'x', url: null }, mode: 'guided', review: 'pr' } },
  ])
  expect(started.review).toBe('pr')
})

test('a changed base needs the branch it moves to', async () => {
  expect(checkEvent(runAt('checkpoints'), 'base.changed', { to: 'main' })).toBe(null)
  expect(checkEvent(runAt('checkpoints'), 'base.changed', {})).toMatch(/data.to/)
})

test('review.waiting needs the pr stage and an open PR', async () => {
  expect(checkEvent(runAt('checkpoints'), 'review.waiting', {})).toMatch(/pr stage/)
  expect(checkEvent(runAt('checkpoints', [['stage.entered', { stage: 'pr' }, 3]]), 'review.waiting', {})).toMatch(/pr.opened/)
  const opened = runAt('checkpoints', [
    ['stage.entered', { stage: 'pr' }, 3],
    ['pr.opened', { url: 'https://github.com/acme/shop/pull/7', number: 7, draft: false }, 4],
  ])
  expect(checkEvent(opened, 'review.waiting', {})).toBe(null)
  expect(checkEvent(opened, 'pr.merged', {})).toMatch(/Unknown event type/)
})

test('the implement stage ends only after the change was verified as a whole and reviewed, both on the code as committed', async () => {
  const implementing = (extra: Array<[RunEvent['type'], Record<string, unknown>, number]> = []) =>
    runAt('full', [
      ['stage.entered', { stage: 'implement' }, 3],
      ...extra,
    ])
  const done = { stage: 'implement', head_tree: 'tree2' }
  const criteria = [{ scenario: 'pays part', tests: ['a.test.ts'], failed_on_base: true }]
  expect(checkEvent(implementing(), 'stage.completed', done)).toBe(null)
  expect(checkEvent(implementing(), 'stage.completed', done, undefined, { finalChecks: true })).toMatch(/verified as a whole/)
  const verifiedBefore = implementing([['change.verified', { criteria, tree: 'tree1' }, 4]])
  expect(checkEvent(verifiedBefore, 'stage.completed', done, undefined, { finalChecks: true })).toMatch(/changed after change.verified/)
  const verified = (more: Array<[RunEvent['type'], Record<string, unknown>, number]> = []) =>
    implementing([['change.verified', { criteria, tree: 'tree2' }, 4], ...more])
  expect(checkEvent(verified(), 'stage.completed', done, undefined, { finalChecks: true })).toMatch(/after the final review/)
  const failed = verified([['final_review', { verdict: 'fail', findings: 3, tree: 'tree1' }, 5]])
  expect(checkEvent(failed, 'stage.completed', done, undefined, { finalChecks: true })).toMatch(/found 3 to fix/)
  const passedBefore = verified([['final_review', { verdict: 'pass', findings: 1, tree: 'tree1' }, 5]])
  expect(checkEvent(passedBefore, 'stage.completed', done, undefined, { finalChecks: true })).toMatch(/changed after the final review/)
  const passed = verified([['final_review', { verdict: 'pass', findings: 1, tree: 'tree2' }, 5]])
  expect(checkEvent(passed, 'stage.completed', done, undefined, { finalChecks: true })).toBe(null)

  expect(checkEvent(runAt('full'), 'final_review', { verdict: 'pass', findings: 0 })).toMatch(/implement stage/)
  expect(checkEvent(implementing(), 'final_review', { verdict: 'ok', findings: 0 })).toMatch(/verdict/)
  expect(checkEvent(implementing(), 'final_review', { verdict: 'pass' })).toMatch(/findings/)
})

test('change.verified names each criterion with a test that failed against the base, or why it cannot', async () => {
  const implementing = runAt('full', [['stage.entered', { stage: 'implement' }, 3]])
  expect(checkEvent(runAt('full'), 'change.verified', { criteria: [] })).toMatch(/implement stage/)
  expect(checkEvent(implementing, 'change.verified', {})).toMatch(/data.criteria lists/)
  expect(checkEvent(implementing, 'change.verified', { criteria: [] })).toMatch(/data.note/)
  expect(checkEvent(implementing, 'change.verified', { criteria: [], note: 'only docs' })).toBe(null)
  expect(checkEvent(implementing, 'change.verified', { criteria: [{ scenario: 'x', tests: ['a.test.ts'], failed_on_base: false }] })).toMatch(/proves nothing/)
  expect(checkEvent(implementing, 'change.verified', { criteria: [{ scenario: 'x', tests: [], failed_on_base: false, why: 'a refactor' }] })).toBe(null)
  expect(checkEvent(implementing, 'change.verified', { criteria: [{ scenario: 'x', tests: ['a.test.ts'], failed_on_base: true }] })).toBe(null)
})

test('a mockup is published in its stage, with its files', async () => {
  const atMockup = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'mockup' }, 4],
  ])
  expect(checkEvent(atMockup, 'mockup.published', { url: 'https://claude.ai/artifact/a', files: ['cart.html'] })).toBe(null)
  expect(checkEvent(atMockup, 'mockup.published', { url: null, files: ['cart.html'] })).toBe(null)
  expect(checkEvent(atMockup, 'mockup.published', { files: [] })).toMatch(/data\.files/)
  expect(checkEvent(atMockup, 'mockup.published', { url: 3, files: ['a.html'] })).toMatch(/data\.url/)
  expect(checkEvent(pastGateA(), 'mockup.published', { files: ['a.html'] })).toMatch(/go back to it/)
  expect(stageForFile('mockup.md')).toBe('mockup')
})

test('a mockup changed after Aprobar spec goes back to the mockup stage, and an approval from before mockups checks none', async () => {
  const run = runAt('checkpoints', [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'mockup' }, 4],
    ['stage.entered', { stage: 'gate_a' }, 5],
    ['question.answered', { pairs: [{ header: 'Aprobar spec', question: '¿Apruebo?', answer: 'Aprobar' }], answered: true }, 6],
    ['gate.resolved', { gate: 'gate_a', outcome: 'approved', by: 'user', snapshot: { spec: 'aaa', mockup: 'm1', plan: null, tree: 't1' } }, 7],
    ['stage.entered', { stage: 'plan' }, 8],
  ])
  expect(changedSinceApproval(run, 'stage.entered', { stage: 'implement' }, { spec: 'aaa', mockup: 'm1', plan: 'p1', tree: 't2' })).toBe(null)
  expect(changedSinceApproval(run, 'stage.entered', { stage: 'implement' }, { spec: 'aaa', mockup: 'm2', plan: 'p1', tree: 't2' })).toMatch(
    /the mockup changed after Aprobar spec approved it: go back with stage\.entered \{stage: "mockup"/,
  )
  expect(changedSinceApproval(run, 'stage.entered', { stage: 'implement' }, { spec: 'bbb', mockup: 'm2', plan: 'p1', tree: 't2' })).toMatch(
    /spec\.md and the mockup changed .* \{stage: "definition"/,
  )
  expect(changedSinceApproval(pastGateA(), 'stage.entered', { stage: 'implement' }, { spec: 'aaa', mockup: 'm9', plan: 'p1', tree: 't2' })).toBe(null)
})

test('changes asked for on an open PR go back to implement and out again under the approval the PR had', async () => {
  const toPr: Array<[RunEvent['type'], Record<string, unknown>, number]> = [
    ['stage.entered', { stage: 'definition' }, 3],
    ['stage.entered', { stage: 'mockup' }, 4],
    ['stage.entered', { stage: 'gate_a' }, 5],
    ['gate.resolved', { gate: 'gate_a', outcome: 'approved', by: 'auto' }, 6],
    ['stage.entered', { stage: 'plan' }, 7],
    ['stage.entered', { stage: 'implement' }, 8],
    ['stage.entered', { stage: 'evidence' }, 9],
    ['stage.entered', { stage: 'gate_b' }, 10],
    ['gate.resolved', { gate: 'gate_b', outcome: 'approved', by: 'auto', snapshot: { spec: 's', plan: 'p', tree: 't1' } }, 11],
    ['stage.entered', { stage: 'pr' }, 12],
    ['pr.opened', { url: 'https://github.com/a/b/pull/7', number: 7, draft: false }, 13],
    ['review.waiting', {}, 14],
  ]
  const idle = { isTurnRunning: false, question: null, permission: null }
  const inReview = runAt('full', toPr)
  expect(deriveStatus(inReview, idle)).toBe('in_review')
  expect(checkEvent(inReview, 'stage.entered', { stage: 'implement' })).toMatch(/needs data\.reason/)

  const back = runAt('full', [...toPr, ['stage.entered', { stage: 'implement', reason: 'ana asked for a rename' }, 15]])
  expect(back.rework).toEqual({ since: 15, reason: 'ana asked for a rename' })
  expect(back.gates.gate_b?.resolved_at).not.toBeNull()
  expect(deriveStatus(back, idle)).toBe('stalled')
  // The code changed since Aprobar PR saw it, and the run goes on without asking it again.
  expect(changedSinceApproval(back, 'stage.entered', { stage: 'evidence' }, { spec: 's', plan: 'p', tree: 't2' })).toBeNull()

  const evidence = runAt('full', [...toPr, ['stage.entered', { stage: 'implement', reason: 'rename' }, 15], ['stage.entered', { stage: 'evidence' }, 16]])
  expect(checkEvent(evidence, 'stage.entered', { stage: 'pr' })).toBeNull()
  const again = runAt('full', [...toPr, ['stage.entered', { stage: 'implement', reason: 'rename' }, 15], ['stage.entered', { stage: 'evidence' }, 16], ['stage.entered', { stage: 'pr' }, 17]])
  expect(again.rework).toBeNull()
  expect(deriveStatus(again, idle)).toBe('in_review')

  // Going back further, to the plan, redoes what Aprobar PR approved: it is asked again.
  const replan = runAt('full', [...toPr, ['stage.entered', { stage: 'plan', reason: 'the approach is wrong' }, 15]])
  expect(replan.rework).toBeNull()
  expect(replan.gates.gate_b).toBeUndefined()
})

test('the run minutes grow with the plan, and the wait on CI never counts', async () => {
  const big = implementing()
  big.items.total = 14
  const scaled = { ...budgets, minutes_per_item: 20 }
  // 90 + 14 × 20 = 370 minutes for a 14-item plan; a small plan keeps run_minutes.
  expect(runMinutesFor(big, scaled)).toBe(370)
  expect(runMinutesFor({ ...big, items: { ...big.items, total: 3 } }, scaled)).toBe(240)
  expect(runMinutesFor(big, budgets)).toBe(240)
  expect(runMinutesFor(big, { ...scaled, run_minutes: 0 })).toBe(0)
  big.time = { implement: { work: 200 * 60, agents: 100 * 60, tests: 30 * 60, you: 0, roles: {} } }
  expect(checkEvent(big, 'item.started', { n: 1, title: 'a' }, scaled)).toBe(null)
  expect(checkEvent(big, 'item.started', { n: 1, title: 'a' }, budgets)).toMatch(/budgets\.run_minutes/)
  big.time = { implement: { work: 200 * 60, agents: 100 * 60, tests: 0, you: 0, roles: {} }, pr: { ci: 600 * 60, roles: {} } }
  expect(checkEvent(big, 'item.started', { n: 1, title: 'a' }, scaled)).toBe(null)
})
