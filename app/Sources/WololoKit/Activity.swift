import Foundation

/// What the run is doing now. `prefixed` names a permission request, a block or a pause ("Bloqueado: …"), for places
/// that do not show the status next to it, such as the widget; the card shows it on its own line and drops it.
public func activityLine(_ run: Run, now: TimeInterval, prefixed: Bool = true) -> String {
    let status = effectiveStatus(run, now: now)
    if status == .orphaned { return lostSessionLine(run, now: now) }
    // The mod's run.finished leaves blocked, paused and the current item behind, so they would be stale here.
    if status.isTerminal { return run.summary ?? "" }
    let es = run.lang == .es
    // In review the plan is done, so the last item would be stale; the run waits on its reviewers.
    if status == .inReview {
        // Where the review stands first: a note the run left while it answered comments can outlive them.
        if let badge = prReviewBadge(run) { return badge.title }
        if let text = run.doing?.text, !text.isEmpty { return text }
        return es ? "Esperando revisión del PR" : "Waiting for the PR's review"
    }
    // A bare dot in the widget does not tell a permission request, a block or a pause apart, so the line says it.
    let permission = run.waiting?.on == "permission" ? (es ? "Pide permiso" : "Needs permission") : nil
    let candidates: [(prefix: String?, text: String?)] = [
        (permission, run.waiting?.question),
        (es ? "Bloqueado" : "Blocked", run.blocked?.reason),
        (nil, run.doing?.text),
        (es ? "En pausa" : "Paused", run.paused?.note),
    ]
    for candidate in candidates {
        guard let text = candidate.text, !text.isEmpty else { continue }
        guard prefixed, let prefix = candidate.prefix else { return text }
        return "\(prefix): \(text)"
    }
    if let item = run.items.current {
        return "\(run.lang == .es ? "Ítem" : "Item") \(item.n): \(item.title)"
    }
    return ""
}

/// A run without its session: whether the session closed or only its mod went down (the Claude process still runs,
/// see `Run.hasLiveProcess`), and where the run was when it stopped, so the person knows what picking it up means.
func lostSessionLine(_ run: Run, now: TimeInterval) -> String {
    let es = run.lang == .es
    let silence = elapsed(now - run.owner.heartbeatAt, lang: run.lang)
    if run.hasLiveProcess {
        return es ? "El mod dejó de responder hace \(silence) en su sesión: reiniciala para seguir"
            : "The mod stopped responding \(silence) ago in its session: restart it to go on"
    }
    let head = es ? "La sesión se cerró hace \(silence)" : "The session closed \(silence) ago"
    let item = run.items.current.map { "\(es ? "ítem" : "item") \($0.n): \($0.title)" }
    let stage = run.stage.flatMap { Stage.index(of: $0.id) }.map { Stage.all[$0].label(run.lang).lowercased() }
    let place = [run.waiting?.question, run.blocked?.reason, run.doing?.text, item, stage]
        .compactMap { $0 }.first { !$0.isEmpty }
    guard let place else { return head }
    return es ? "\(head), en: \(place)" : "\(head), at: \(place)"
}

/// "hace 45s", "hace 12m", "hace 5h", "hace 3 d": one unit, compact enough for a card's corner.
public func ago(_ time: TimeInterval, now: TimeInterval, lang: Lang) -> String {
    let span = elapsed(now - time, lang: lang)
    return lang == .es ? "hace \(span)" : "\(span) ago"
}

/// "45s", "12m", "3 d": `ago` without the "hace", for the widget's rows, where the corner is narrower.
public func shortAgo(_ time: TimeInterval, now: TimeInterval, lang: Lang) -> String {
    elapsed(now - time, lang: lang)
}

/// The largest whole unit of a span: "45s", "12m", "5h", "3 d" ("3d" in English).
func elapsed(_ span: TimeInterval, lang: Lang) -> String {
    let seconds = span.isFinite ? Int(min(max(0, span.rounded()), Double(Int32.max))) : 0
    switch seconds {
    case ..<60: return "\(seconds)s"
    case ..<3600: return "\(seconds / 60)m"
    case ..<86400: return "\(seconds / 3600)h"
    default: return lang == .es ? "\(seconds / 86400) d" : "\(seconds / 86400)d"
    }
}

public struct MetaChip: Equatable, Sendable {
    public let text: String
    /// Full wording for the tooltip and the accessibility label.
    public let title: String
}

public func itemsChip(_ run: Run) -> MetaChip? {
    let items = run.items
    guard items.total > 0 else { return nil }
    let title = run.lang == .es
        ? "\(items.done) de \(items.total) ítems hechos"
        : "\(items.done) of \(items.total) items done"
    return MetaChip(text: "\(items.done)/\(items.total)", title: title)
}

/// Agents still running, as the mod's `liveAgents`: the ones without `finished_at`.
public func liveAgents(_ run: Run) -> [Run.Agent] {
    run.agents.filter { $0.finishedAt == nil }
}

/// Nil once the run ended or lost its session: nothing closes the agents it left open.
public func agentsChip(_ run: Run, now: TimeInterval) -> MetaChip? {
    let status = effectiveStatus(run, now: now)
    if status.isTerminal || status == .orphaned { return nil }
    let live = liveAgents(run)
    guard !live.isEmpty else { return nil }
    var roles: [String] = []
    var counts: [String: Int] = [:]
    for agent in live {
        if counts[agent.role] == nil { roles.append(agent.role) }
        counts[agent.role, default: 0] += 1
    }
    let names = roles.map { role in counts[role] == 1 ? role : "\(role) ×\(counts[role] ?? 0)" }
    return MetaChip(text: "\(live.count)", title: "\(agentsLabel(live.count, lang: run.lang) ?? ""): \(names.joined(separator: ", "))")
}

/// "1 agente", "2 agentes" ("agent", "agents"); nil for none.
public func agentsLabel(_ count: Int, lang: Lang) -> String? {
    guard count > 0 else { return nil }
    let noun = lang == .es ? (count == 1 ? "agente" : "agentes") : (count == 1 ? "agent" : "agents")
    return "\(count) \(noun)"
}

/// The card's "2 agentes": nil when no agent is running, or once the run ended or lost its session, as `agentsChip`.
public func agentsLabel(_ run: Run, now: TimeInterval) -> String? {
    agentsChip(run, now: now) == nil ? nil : agentsLabel(liveAgents(run).count, lang: run.lang)
}

public enum CIRole: String, Sendable {
    case pending
    case passing
    case failing
}

public func ciRole(_ run: Run) -> CIRole? {
    run.pr?.ci.flatMap(CIRole.init(rawValue:))
}

public func prChip(_ run: Run) -> MetaChip? {
    guard let pr = run.pr else { return nil }
    let number = prNumber(pr)
    let text = number.map { "#\($0)" } ?? "PR"
    let es = run.lang == .es
    var title = prLabel(run) ?? "PR"
    title += " " + prStateLabel(pr.state, lang: run.lang, short: true)
    switch ciRole(run) {
    case .pending: title += es ? ", CI pendiente" : ", CI pending"
    case .passing: title += es ? ", CI en verde" : ", CI passing"
    case .failing: title += es ? ", CI en rojo" : ", CI failing"
    case nil: break
    }
    return MetaChip(text: text, title: title)
}

/// Who has to move for the PR to merge: the person (approve or merge it), Claude (conflicts, a failing CI, changes
/// asked, comments to answer), a reviewer, GitHub (its merge queue), or nobody while CI runs.
public enum ReviewBall: Int, Equatable, Sendable, Comparable {
    case you, claude, reviewer, wait, github

    public static func < (lhs: ReviewBall, rhs: ReviewBall) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// How the badge is painted: a problem, something to do, CI running, ready for the person, the person's call, in the
/// queue, a re-review running (neutral), or waiting on people.
public enum ReviewTone: Equatable, Sendable {
    case problem, attention, running, ready, yourCall, queued, neutral, idle
}

/// Which of the review's states the badge is, as the mod's `ReviewStatus.key`.
public enum ReviewKey: String, Equatable, Sendable {
    case conflicts, queue, merging, rework
    case ciFailing = "ci_failing"
    case changes, unanswered
    case ciPending = "ci_pending"
    case rereview, review
    case yourCall = "your_call"
    case ready
}

/// What the person can do about it from the run: approve it and merge (`/wololo approve`), or ask the project's review
/// check to look again (`/wololo review`).
public enum ReviewAction: String, Equatable, Sendable {
    case approve, review

    /// The command typed in the run's session.
    public var command: String { "/wololo \(rawValue)" }
}

/// The one thing that stands between the PR and its merge, as the mod last saw it on GitHub. `text` is the short label
/// the card's pill and the rows' badges show, `title` the sentence.
public struct ReviewBadge: Equatable, Sendable {
    public let key: ReviewKey
    public let text: String
    public let title: String
    public let ball: ReviewBall
    public let tone: ReviewTone
    public let actions: [ReviewAction]

    public init(_ key: ReviewKey, text: String, title: String, ball: ReviewBall, tone: ReviewTone, actions: [ReviewAction] = []) {
        self.key = key
        self.text = text
        self.title = title
        self.ball = ball
        self.tone = tone
        self.actions = actions
    }

    /// `text` with a capital, as the pill and the badges show it: "Listo para aprobar".
    public var label: String { capitalized(text) }

    /// Whether it waits on the person to approve: ready, or their call on a review behind the head.
    public var waitsOnPerson: Bool { key == .ready || key == .yourCall }
}

private func capitalized(_ text: String) -> String {
    text.prefix(1).uppercased() + text.dropFirst()
}

/// Conflicts, the merge queue, a failing CI, changes asked, comments to answer, CI running, then the project's review
/// check running, people asked to review it, the person's call on a review behind the head, and ready: the first that
/// holds, as the mod's `reviewStatus`. Nil for a merged or closed PR, or one the mod has not looked at yet.
public func prReviewBadge(_ run: Run) -> ReviewBadge? {
    guard let pr = run.pr, pr.state != "merged", pr.state != "closed" else { return nil }
    let es = run.lang == .es
    if pr.conflicts == true {
        return ReviewBadge(.conflicts, text: es ? "conflictos" : "conflicts",
                           title: es ? "Tiene conflictos con la base" : "Conflicts with its base", ball: .claude, tone: .problem)
    }
    if let queue = pr.queue {
        let at = queue.position.map { es ? " · \($0).º" : " · #\($0)" } ?? ""
        let how: String
        switch queue.state {
        case "AWAITING_CHECKS": how = es ? ", esperando los checks" : ", awaiting checks"
        case "UNMERGEABLE": how = es ? ", no se puede mergear" : ", cannot merge"
        case "LOCKED": how = es ? ", bloqueada" : ", locked"
        default: how = ""
        }
        let place = queue.position.map { es ? " (\($0).º)" : " (#\($0))" } ?? ""
        let stuck = queue.state == "UNMERGEABLE"
        return ReviewBadge(.queue, text: (es ? "en cola" : "queued") + at,
                           title: (es ? "En la merge queue" : "In the merge queue") + place + how,
                           ball: stuck ? .claude : .github, tone: stuck ? .problem : .queued)
    }
    // The person's /wololo approve under way: approving, then into the queue. The session works at it, and the card says
    // so instead of going to "trabajando" and back.
    if pr.merging != nil {
        let approved = pr.review?.decision == "approved"
        return ReviewBadge(.merging, text: es ? "aprobando y mergeando" : "approving and merging",
                           title: approved ? (es ? "Aprobado · entrando a la merge queue" : "Approved · entering the merge queue")
                                           : (es ? "Aprobando, después entra a la merge queue" : "Approving, then into the merge queue"),
                           ball: .claude, tone: .running)
    }
    // Changes the review asked for, being made (back in implement, or before that in the PR stage): what GitHub says
    // (waiting on review) is not what goes on.
    if run.rework != nil || (run.prReview != nil && [.running, .waitingAgents, .waitingTests].contains(run.status)) {
        return ReviewBadge(.rework, text: es ? "aplicando cambios" : "applying changes",
                           title: es ? "Aplicando los cambios del review" : "Applying the review's changes", ball: .claude, tone: .running)
    }
    guard let review = pr.review else { return nil }
    return reviewBadge(review, lang: run.lang)
}

/// What the review alone says, past conflicts and the merge queue, as the mod's `reviewStatus`: a failing CI, changes
/// asked, comments to answer, CI running, the review check running again, people asked to review, the person's call
/// (the check behind the head), and ready. A PR nobody was asked to review waits on the person, who approves it.
public func reviewBadge(_ review: Run.Review, lang: Lang) -> ReviewBadge {
    let es = lang == .es
    func people(_ names: [String]) -> String {
        let shown = names.prefix(2).map { "@\($0)" }.joined(separator: ", ")
        let more = names.count - min(names.count, 2)
        return more > 0 ? "\(shown) \(es ? "y \(more) más" : "and \(more) more")" : shown
    }
    if review.checks == "failing" {
        let n = review.failing > 0 ? " (\(review.failing))" : ""
        return ReviewBadge(.ciFailing, text: (es ? "CI falla" : "CI failing") + n,
                           title: (es ? "Fallan checks del CI" : "CI checks fail") + n, ball: .claude, tone: .problem)
    }
    if review.decision == "changes_requested" {
        let by = review.changesBy.isEmpty ? "" : " \(es ? "por" : "by") \(people(review.changesBy))"
        return ReviewBadge(.changes, text: es ? "cambios pedidos" : "changes requested",
                           title: (es ? "Cambios pedidos" : "Changes requested") + by, ball: .claude, tone: .attention)
    }
    if review.unanswered > 0 {
        let n = review.unanswered
        let what = es ? "\(n) \(n == 1 ? "comentario" : "comentarios") sin responder" : "\(n) unanswered \(n == 1 ? "comment" : "comments")"
        return ReviewBadge(.unanswered, text: es ? "\(n) sin responder" : "\(n) unanswered", title: capitalized(what),
                           ball: .claude, tone: .attention)
    }
    if review.checks == "pending" {
        return ReviewBadge(.ciPending, text: es ? "CI corriendo" : "CI running", title: es ? "El CI está corriendo" : "CI is running",
                           ball: .wait, tone: .running)
    }
    let behind = review.behind ? (es ? " · atrasado con la base" : " · behind its base") : ""
    let gate = review.gate
    if let gate, gate.state == .running || gate.state == .requested {
        let on = gate.head.map { " \(es ? "sobre" : "of") \($0)" } ?? ""
        let what = gate.state == .running
            ? (es ? "re-review en curso\(on)" : "re-review running\(on)")
            : (es ? "re-review pedido\(on), sin empezar" : "re-review asked for\(on), not started")
        return ReviewBadge(.rereview, text: es ? "re-review en curso" : "re-review running", title: capitalized(what) + behind,
                           ball: .wait, tone: .neutral, actions: [.approve])
    }
    if !review.requested.isEmpty && review.decision != "approved" {
        let who = people(review.requested)
        return ReviewBadge(.review, text: es ? "esperando a \(who)" : "waiting on \(who)",
                           title: (es ? "Esperando review de \(who)" : "Waiting on review from \(who)") + behind,
                           ball: .reviewer, tone: .idle)
    }
    if let gate, gate.state != .fresh {
        let what: String
        switch gate.state {
        case .stale:
            what = es
                ? "commits sin re-revisar: el review vio \(gate.reviewed ?? "?") y el PR está en \(gate.head ?? "?")"
                : "commits not re-reviewed: the review saw \(gate.reviewed ?? "?") and the PR is at \(gate.head ?? "?")"
        case .failed:
            what = es ? "el review no terminó" : "the review did not finish"
        default:
            what = es ? "sin review de este commit" : "no review of this commit"
        }
        return ReviewBadge(.yourCall, text: es ? "decidís vos" : "your call", title: capitalized(what) + behind,
                           ball: .you, tone: .yourCall, actions: [.approve, .review])
    }
    let verdict = gate?.verdict.map { " (\($0))" } ?? ""
    let reviewed = gate == nil ? "" : (es ? " · review al día" : " · review up to date") + verdict
    if review.decision == "approved" {
        let by = review.approvedBy.isEmpty ? "" : " \(es ? "por" : "by") \(people(review.approvedBy))"
        return ReviewBadge(.ready, text: es ? "listo para mergear" : "ready to merge",
                           title: (es ? "Aprobado\(by) · listo para mergear" : "Approved\(by) · ready to merge") + reviewed + behind,
                           ball: .you, tone: .ready, actions: [.approve])
    }
    if review.decision == nil {
        return ReviewBadge(.ready, text: es ? "listo para mergear" : "ready to merge",
                           title: (es ? "Listo para mergear" : "Ready to merge") + reviewed + behind,
                           ball: .you, tone: .ready, actions: [.approve])
    }
    return ReviewBadge(.ready, text: es ? "listo para aprobar" : "ready to approve",
                       title: (es ? "Listo para aprobar" : "Ready to approve") + reviewed + behind,
                       ball: .you, tone: .ready, actions: [.approve])
}

/// The card's "PR #120", or "PR" when its number is not known.
public func prLabel(_ run: Run) -> String? {
    guard let pr = run.pr else { return nil }
    return prNumber(pr).map { "PR #\($0)" } ?? "PR"
}

/// The PR's page, once the run opened one with a web URL; nil otherwise, so the label shows without a link.
public func prURL(_ run: Run) -> URL? {
    guard let pr = run.pr, let url = URL(string: pr.url), url.scheme?.hasPrefix("http") == true else { return nil }
    return url
}

/// The PR's state in words: `draft`, `merged` and `closed` as the mod sets them, and any other state (`ready`) as
/// ready, as before the mod knew merges. `short` is the chip's "listo", where "PR #12 listo" already says what is.
public func prStateLabel(_ state: String, lang: Lang, short: Bool = false) -> String {
    let es = lang == .es
    switch state {
    case "draft": return "draft"
    case "merged": return es ? "mergeado" : "merged"
    case "closed": return es ? "cerrado" : "closed"
    default: return short ? (es ? "listo" : "ready") : (es ? "listo para revisar" : "ready for review")
    }
}

private func prNumber(_ pr: Run.PullRequest) -> Int? {
    pr.number ?? Int((pr.url as NSString).lastPathComponent)
}

/// The card's origin in the reference layout, "acme/web #4312": the project and its source, without a separator.
/// "acme/web #4312" for an issue; just the repo when the run came from text or a file, as the card shows it.
public func originLabel(_ run: Run) -> String {
    run.source.kind == "github_issue" ? "\(run.project.display) \(sourceLabel(run))" : run.project.display
}

public func sourceLabel(_ run: Run) -> String {
    let ref = run.source.ref
    switch run.source.kind {
    case "github_issue":
        return ref.hasPrefix("#") ? ref : "#\(ref)"
    case "file":
        let name = (ref as NSString).lastPathComponent
        if !name.isEmpty { return name }
    default:
        break
    }
    return run.lang == .es ? "texto" : "text"
}
