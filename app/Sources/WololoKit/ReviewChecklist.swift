import Foundation

/// One row of the review checklist a card shows in place of its stages while the PR is in review: what it is about
/// ("CI", "Review", "Hallazgos", "Base", "Aprobación"), where it stands ("en verde", "ronda sobre HEAD a730a57") and how
/// that reads: done, a warning, waiting on someone, waiting on the person, or a problem.
public struct ReviewCheck: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case ok, warn, wait, you, problem
    }

    public enum Topic: Equatable, Sendable {
        case ci, review, findings, base, approval
    }

    public let topic: Topic
    public let kind: Kind
    public let label: String
    public let value: String

    public init(_ topic: Topic, _ kind: Kind, label: String, value: String) {
        self.topic = topic
        self.kind = kind
        self.label = label
        self.value = value
    }

    /// The label's first three letters, for the narrow column.
    public var shortLabel: String { String(label.prefix(3)).uppercased() }
}

/// The checklist of an open PR: its CI, the project's review check (when one is configured), the findings the run
/// answered (once it answered a round), its base, and the approval. Empty for a run without an open PR.
public func reviewChecklist(_ run: Run) -> [ReviewCheck] {
    guard let pr = run.pr, pr.state != "merged", pr.state != "closed" else { return [] }
    let es = run.lang == .es
    let review = pr.review
    var rows: [ReviewCheck] = []

    switch review?.checks ?? pr.ci {
    case "passing": rows.append(ReviewCheck(.ci, .ok, label: "CI", value: es ? "en verde" : "passing"))
    case "failing":
        let n = review?.failing ?? 0
        let value = n > 0 ? (es ? "\(n) \(n == 1 ? "falla" : "fallan")" : "\(n) failing") : (es ? "falla" : "failing")
        rows.append(ReviewCheck(.ci, .problem, label: "CI", value: value))
    case "pending": rows.append(ReviewCheck(.ci, .wait, label: "CI", value: es ? "corriendo" : "running"))
    default: rows.append(ReviewCheck(.ci, .wait, label: "CI", value: es ? "sin checks" : "no checks"))
    }

    if let gate = review?.gate {
        let label = "Review"
        switch gate.state {
        case .fresh:
            let at = gate.head ?? gate.reviewed
            rows.append(ReviewCheck(.review, .ok, label: label,
                                    value: at.map { es ? "ronda sobre HEAD \($0)" : "round on HEAD \($0)" } ?? (es ? "al día" : "up to date")))
        case .stale:
            let saw = gate.reviewed.map { es ? ", vio \($0)" : ", saw \($0)" } ?? ""
            rows.append(ReviewCheck(.review, .warn, label: label, value: (es ? "commits sin revisar" : "commits not reviewed") + saw))
        case .running:
            rows.append(ReviewCheck(.review, .wait, label: label, value: es ? "en curso" : "running"))
        case .requested:
            rows.append(ReviewCheck(.review, .wait, label: label, value: es ? "pedido, sin empezar" : "asked for, not started"))
        case .failed:
            rows.append(ReviewCheck(.review, .warn, label: label, value: es ? "no terminó" : "did not finish"))
        case .missing:
            rows.append(ReviewCheck(.review, .warn, label: label, value: es ? "sin review de este commit" : "no review of this commit"))
        }
    }

    if let triage = pr.triage {
        rows.append(ReviewCheck(.findings, .ok, label: es ? "Hallazgos" : "Findings",
                                value: triageCounts(fixed: triage.fixed, justified: triage.justified, lang: run.lang)))
    }

    let base = "Base"
    if pr.conflicts == true {
        rows.append(ReviewCheck(.base, .problem, label: base, value: es ? "conflictos" : "conflicts"))
    } else if review?.behind == true {
        rows.append(ReviewCheck(.base, .warn, label: base, value: es ? "atrasado con la base" : "behind its base"))
    } else {
        rows.append(ReviewCheck(.base, .ok, label: base, value: es ? "sin conflictos" : "no conflicts"))
    }

    let approval = es ? "Aprobación" : "Approval"
    func people(_ names: [String]) -> String {
        let shown = names.prefix(2).map { "@\($0)" }.joined(separator: ", ")
        let more = names.count - min(names.count, 2)
        return more > 0 ? "\(shown) \(es ? "y \(more) más" : "and \(more) more")" : shown
    }
    if let review {
        if review.decision == "approved" {
            let by = review.approvedBy.isEmpty ? "" : " \(es ? "por" : "by") \(people(review.approvedBy))"
            rows.append(ReviewCheck(.approval, .ok, label: approval, value: (es ? "aprobado" : "approved") + by))
        } else if review.decision == "changes_requested" {
            let by = review.changesBy.isEmpty ? "" : " \(es ? "por" : "by") \(people(review.changesBy))"
            rows.append(ReviewCheck(.approval, .problem, label: approval, value: (es ? "cambios pedidos" : "changes requested") + by))
        } else if !review.requested.isEmpty {
            let who = people(review.requested)
            rows.append(ReviewCheck(.approval, .wait, label: approval, value: es ? "review pedido a \(who)" : "review asked of \(who)"))
        } else if review.decision == nil {
            rows.append(ReviewCheck(.approval, .ok, label: approval, value: es ? "no se pide" : "not required"))
        } else {
            rows.append(ReviewCheck(.approval, .you, label: approval, value: es ? "falta la tuya" : "yours is missing"))
        }
    }
    return rows
}

/// "2 corregidos · 1 justificado" ("2 fixed · 1 argued").
public func triageCounts(fixed: Int, justified: Int, lang: Lang) -> String {
    lang == .es
        ? "\(fixed) \(fixed == 1 ? "corregido" : "corregidos") · \(justified) \(justified == 1 ? "justificado" : "justificados")"
        : "\(fixed) fixed · \(justified) argued"
}

/// How the run answered a round of the review check, as the mod's `triageText`: "Hallazgos del review de a730a57:
/// 2 corregidos, 1 justificado (en dc5e5ec)".
public func triageLine(reviewed: String, fixed: Int, justified: Int, commit: String?, lang: Lang) -> String {
    let es = lang == .es
    let of = reviewed.isEmpty ? "?" : String(reviewed.prefix(7))
    let parts = es
        ? "\(fixed) \(fixed == 1 ? "corregido" : "corregidos"), \(justified) \(justified == 1 ? "justificado" : "justificados")"
        : "\(fixed) fixed, \(justified) argued"
    let at = commit.flatMap { $0.isEmpty ? nil : " (\(es ? "en" : "in") \($0.prefix(7)))" } ?? ""
    return "\(es ? "Hallazgos del review de \(of)" : "Findings of the review of \(of)"): \(parts)\(at)"
}

/// The point at `fraction` (0…1) of the way around a rounded rectangle's outline, by arc length, so a light moved
/// along it at a steady fraction per second moves at a steady speed. It starts where the top edge leaves the top-left
/// corner and goes clockwise (in a top-left origin). The radius is clamped to half the shorter side.
public func roundedRectPoint(width: Double, height: Double, radius: Double, fraction: Double) -> (x: Double, y: Double) {
    let w = max(0, width), h = max(0, height)
    let r = min(max(0, radius), w / 2, h / 2)
    let top = w - 2 * r, side = h - 2 * r, arc = Double.pi / 2 * r
    let perimeter = 2 * top + 2 * side + 4 * arc
    guard perimeter > 0 else { return (w / 2, h / 2) }
    var f = fraction.truncatingRemainder(dividingBy: 1)
    if f < 0 { f += 1 }
    var d = f * perimeter
    // Each corner: its centre, and the angle (top-left origin, y down) where the arc starts.
    func corner(_ cx: Double, _ cy: Double, _ start: Double, _ along: Double) -> (Double, Double) {
        let angle = start + along / max(r, .leastNonzeroMagnitude)
        return (cx + r * cos(angle), cy + r * sin(angle))
    }
    if d <= top { return (r + d, 0) }
    d -= top
    if d <= arc { return corner(w - r, r, -Double.pi / 2, d) }
    d -= arc
    if d <= side { return (w, r + d) }
    d -= side
    if d <= arc { return corner(w - r, h - r, 0, d) }
    d -= arc
    if d <= top { return (w - r - d, h) }
    d -= top
    if d <= arc { return corner(r, h - r, Double.pi / 2, d) }
    d -= arc
    if d <= side { return (0, h - r - d) }
    d -= side
    return corner(r, r, Double.pi, min(d, arc))
}
