import XCTest
@testable import WololoKit

final class EventLabelsTests: XCTestCase {
    private func event(_ type: String, _ data: [String: JSONValue] = [:]) -> RunEvent {
        RunEvent(seq: 1, ts: 0, type: type, data: data)
    }

    private func lines(_ type: String, _ data: [String: JSONValue] = [:]) -> [String] {
        [eventLine(event(type, data), lang: .es), eventLine(event(type, data), lang: .en)]
    }

    func testReviewEvents() {
        XCTAssertEqual(lines("review.waiting", [:]), ["PR listo, en revisión", "PR ready, in review"])
        XCTAssertEqual(lines("pr.merged", [:]), ["PR mergeado", "PR merged"])
        XCTAssertEqual(lines("pr.closed", [:]), ["PR cerrado sin mergear", "PR closed without merging"])
        XCTAssertFalse(isMinorEvent("review.waiting"))
    }

    func testMergeStateSaysConflictsAndTheQueue() throws {
        XCTAssertEqual(lines("pr.merge_state", ["conflicts": .bool(true)]), ["PR tiene conflictos con la base", "PR conflicts with its base"])
        XCTAssertEqual(lines("pr.merge_state", ["conflicts": .bool(false), "was_conflicting": .bool(true),
                                                 "queue": .object(["position": .number(2), "state": .string("QUEUED")])])[0],
                       "PR ya no tiene conflictos · en la merge queue (2.º)")
        XCTAssertEqual(lines("pr.merge_state", ["queue": .null, "was_queued": .bool(true)])[1], "PR left the merge queue")

        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready"]
        let conflicting = try makeRun("c", status: "in_review", ["pr": pr.merging(["conflicts": true]) { $1 }])
        XCTAssertEqual(prReviewBadge(conflicting), ReviewBadge(.conflicts, text: "conflictos", title: "Tiene conflictos con la base", ball: .claude, tone: .problem))
        XCTAssertEqual(activityLine(conflicting, now: fixtureNow), "Tiene conflictos con la base")
        let queued = try makeRun("q", status: "in_review", ["pr": pr.merging(["conflicts": false, "queue": ["position": 3, "state": "AWAITING_CHECKS"]]) { $1 }])
        XCTAssertEqual(prReviewBadge(queued), ReviewBadge(.queue, text: "en cola · 3.º", title: "En la merge queue (3.º), esperando los checks", ball: .github, tone: .queued))
        XCTAssertNil(prReviewBadge(try makeRun("m", ["pr": pr.merging(["state": "merged", "conflicts": true]) { $1 }])))
        XCTAssertNil(prReviewBadge(try makeRun("n", ["pr": pr])))
    }

    func testApproveAndMergeHoldsTheCardInReviewUntilTheQueue() throws {
        XCTAssertEqual(lines("pr.merge_requested"), ["Aprobando y mergeando el PR", "Approving and merging the PR"])
        XCTAssertEqual(lines("pr.merge_failed", ["reason": .string("no aprobado")])[0], "No se pudo aprobar y mergear el PR: no aprobado")
        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready", "conflicts": false,
                                 "merging": ["at": 1]]
        let working = try makeRun("w", status: "running", ["pr": pr, "pr_review": ["since": 1]])
        XCTAssertEqual(prReviewBadge(working), ReviewBadge(.merging, text: "aprobando y mergeando", title: "Aprobando, después entra a la merge queue",
                                                           ball: .claude, tone: .running))
        XCTAssertEqual(StatusGroup(working, now: fixtureNow), .review)
        let queued = try makeRun("q", status: "running", ["pr": pr.merging(["queue": ["position": 1, "state": "QUEUED"]]) { $1 }])
        XCTAssertEqual(prReviewBadge(queued)?.key, .queue)
        XCTAssertEqual(StatusGroup(try makeRun("n", status: "running", ["pr": ["url": "u", "state": "ready"]]), now: fixtureNow), .working)
    }

    func testReviewSaysTheOneThingBeforeTheMergeAndWhoMoves() throws {
        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready", "conflicts": false]
        let base: [String: Any] = ["decision": "review_required", "approved_by": [], "changes_by": [], "requested": ["ana", "leo", "mia"],
                                   "unanswered": 0, "checks": "passing", "failing": 0, "behind": false]
        func badge(_ review: [String: Any]) throws -> ReviewBadge? {
            prReviewBadge(try makeRun("r", status: "in_review", ["pr": pr.merging(["review": base.merging(review) { $1 }]) { $1 }]))
        }
        XCTAssertEqual(try badge([:]), ReviewBadge(.review, text: "esperando a @ana, @leo y 1 más", title: "Esperando review de @ana, @leo y 1 más",
                                                   ball: .reviewer, tone: .idle))
        XCTAssertEqual(try badge([:])?.label, "Esperando a @ana, @leo y 1 más")
        XCTAssertEqual(try badge(["checks": "pending"])?.ball, .wait)
        XCTAssertEqual(try badge(["checks": "pending", "unanswered": 2]), ReviewBadge(.unanswered, text: "2 sin responder", title: "2 comentarios sin responder", ball: .claude, tone: .attention))
        XCTAssertEqual(try badge(["unanswered": 1, "decision": "changes_requested", "changes_by": ["ana"]])?.title, "Cambios pedidos por @ana")
        XCTAssertEqual(try badge(["decision": "changes_requested", "checks": "failing", "failing": 3])?.text, "CI falla (3)")
        XCTAssertEqual(try badge(["decision": "approved", "approved_by": ["ana"], "requested": []]),
                       ReviewBadge(.ready, text: "listo para mergear", title: "Aprobado por @ana · listo para mergear", ball: .you, tone: .ready,
                                   actions: [.approve]))
        // Approved, the reviewers asked no longer hold it.
        XCTAssertEqual(try badge(["decision": "approved"])?.key, .ready)
        XCTAssertEqual(try badge(["decision": NSNull(), "requested": [], "behind": true])?.title, "Listo para mergear · atrasado con la base")
        // Nobody asked to review it: the person approves it themselves.
        XCTAssertEqual(try badge(["requested": []]),
                       ReviewBadge(.ready, text: "listo para aprobar", title: "Listo para aprobar", ball: .you, tone: .ready, actions: [.approve]))

        // Back at work on the review's changes, it says so rather than what GitHub still shows.
        let working = try makeRun("w", status: "waiting_agents", ["pr": pr.merging(["review": base]) { $1 }, "pr_review": ["since": 1]])
        XCTAssertEqual(prReviewBadge(working), ReviewBadge(.rework, text: "aplicando cambios", title: "Aplicando los cambios del review", ball: .claude, tone: .running))
        let reworking = try makeRun("k", status: "stalled", ["pr": pr.merging(["review": base]) { $1 }, "rework": ["since": 2, "reason": "rename"]])
        XCTAssertEqual(prReviewBadge(reworking)?.text, "aplicando cambios")

        XCTAssertEqual(lines("pr.review_state", ["review": .object(["decision": .string("approved"), "approved_by": .array([.string("ana")]),
                                                                    "checks": .string("passing")])]),
                       ["PR: Aprobado por @ana · listo para mergear", "PR: Approved by @ana · ready to merge"])
    }

    func testTheReviewCheckDecidesBetweenReadyAndThePersonsCall() throws {
        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready", "conflicts": false]
        let base: [String: Any] = ["decision": "review_required", "approved_by": [], "changes_by": [], "requested": [],
                                   "unanswered": 0, "checks": "passing", "failing": 0, "behind": false]
        func badge(_ review: [String: Any], gate: [String: Any]?, lang: String = "es") throws -> ReviewBadge? {
            var r = base.merging(review) { $1 }
            if let gate { r["gate"] = gate }
            return prReviewBadge(try makeRun("g", status: "in_review", ["lang": lang, "pr": pr.merging(["review": r]) { $1 }]))
        }
        let fresh: [String: Any] = ["state": "fresh", "reviewed": "a730a57", "head": "a730a57", "verdict": "2 Medium", "at": NSNull()]

        // Fresh on the head: ready to approve, with what the review said.
        XCTAssertEqual(try badge([:], gate: fresh),
                       ReviewBadge(.ready, text: "listo para aprobar", title: "Listo para aprobar · review al día (2 Medium)",
                                   ball: .you, tone: .ready, actions: [.approve]))
        XCTAssertEqual(try badge([:], gate: fresh, lang: "en")?.title, "Ready to approve · review up to date (2 Medium)")
        XCTAssertEqual(try badge(["decision": "approved", "approved_by": ["ana"]], gate: fresh)?.title,
                       "Aprobado por @ana · listo para mergear · review al día (2 Medium)")

        // Behind the head: the person's call, to approve anyway or ask for another round.
        let stale: [String: Any] = ["state": "stale", "reviewed": "a730a57", "head": "dc5e5ec", "verdict": NSNull(), "at": NSNull()]
        XCTAssertEqual(try badge(["behind": true], gate: stale),
                       ReviewBadge(.yourCall, text: "decidís vos",
                                   title: "Commits sin re-revisar: el review vio a730a57 y el PR está en dc5e5ec · atrasado con la base",
                                   ball: .you, tone: .yourCall, actions: [.approve, .review]))
        XCTAssertEqual(try badge([:], gate: stale)?.label, "Decidís vos")
        XCTAssertEqual(try badge([:], gate: stale, lang: "en")?.text, "your call")
        XCTAssertEqual(try badge([:], gate: ["state": "failed"])?.title, "El review no terminó")
        XCTAssertEqual(try badge([:], gate: ["state": "missing"])?.title, "Sin review de este commit")
        XCTAssertEqual(try badge(["decision": "approved"], gate: ["state": "missing"])?.key, .yourCall)

        // Running again, or asked for: it waits, and the person can still approve without waiting.
        XCTAssertEqual(try badge([:], gate: ["state": "running", "head": "dc5e5ec"]),
                       ReviewBadge(.rereview, text: "re-review en curso", title: "Re-review en curso sobre dc5e5ec",
                                   ball: .wait, tone: .neutral, actions: [.approve]))
        XCTAssertEqual(try badge([:], gate: ["state": "requested", "head": "dc5e5ec"])?.title, "Re-review pedido sobre dc5e5ec, sin empezar")
        XCTAssertEqual(try badge([:], gate: ["state": "requested"], lang: "en")?.label, "Re-review running")
        // What blocks comes first: CI running before the re-review, the re-review before the people asked.
        XCTAssertEqual(try badge(["checks": "pending"], gate: ["state": "running"])?.key, .ciPending)
        XCTAssertEqual(try badge(["requested": ["ana"]], gate: ["state": "running"])?.key, .rereview)
        // People asked to review it before the person's call.
        XCTAssertEqual(try badge(["requested": ["ana"]], gate: stale),
                       ReviewBadge(.review, text: "esperando a @ana", title: "Esperando review de @ana", ball: .reviewer, tone: .idle))
        XCTAssertEqual(try badge(["requested": ["ana"]], gate: stale, lang: "en")?.text, "waiting on @ana")

        // An unknown gate state, as an old or newer mod may write, reads as no gate.
        XCTAssertEqual(try badge([:], gate: ["state": "weird"])?.title, "Listo para aprobar")

        XCTAssertEqual(lines("pr.review_state", ["review": .object(["decision": .string("review_required"), "checks": .string("passing"),
                                                                    "gate": .object(["state": .string("stale"), "reviewed": .string("a730a57"),
                                                                                     "head": .string("dc5e5ec")])])])[0],
                       "PR: Commits sin re-revisar: el review vio a730a57 y el PR está en dc5e5ec")
        XCTAssertEqual(ReviewAction.approve.command, "/wololo approve")
        XCTAssertEqual(ReviewAction.review.command, "/wololo review")
    }

    func testFindingsTriagedSaysWhatWasFixedAndArgued() throws {
        XCTAssertEqual(lines("pr.findings_triaged", ["reviewed": .string("a730a57d1e"), "fixed": .number(2), "justified": .number(1),
                                                     "commit": .string("dc5e5ec99")]),
                       ["Hallazgos del review de a730a57: 2 corregidos, 1 justificado (en dc5e5ec)",
                        "Findings of the review of a730a57: 2 fixed, 1 argued (in dc5e5ec)"])
        XCTAssertEqual(lines("pr.findings_triaged", ["reviewed": .string("a730a57"), "fixed": .number(1), "justified": .number(0),
                                                     "commit": .null])[0],
                       "Hallazgos del review de a730a57: 1 corregido, 0 justificados")
        XCTAssertFalse(isMinorEvent("pr.findings_triaged"))
    }

    func testTheChecklistSaysEachPartOfTheReview() throws {
        let gate: [String: Any] = ["state": "fresh", "reviewed": "a730a57", "head": "a730a57", "verdict": NSNull(), "at": NSNull()]
        let review: [String: Any] = ["decision": "review_required", "approved_by": [], "changes_by": [], "requested": [],
                                     "unanswered": 0, "checks": "passing", "failing": 0, "behind": false, "gate": gate]
        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready", "conflicts": false,
                                 "review": review,
                                 "triage": ["reviewed": "a730a57d1e", "fixed": 2, "justified": 1, "commit": "dc5e5ec99", "at": 5]]
        let run = try makeRun("c", status: "in_review", ["pr": pr])
        XCTAssertEqual(run.pr?.triage?.reviewed, "a730a57")
        XCTAssertEqual(run.pr?.triage?.commit, "dc5e5ec")
        XCTAssertEqual(run.pr?.review?.gate, Run.ReviewGate(state: .fresh, reviewed: "a730a57", head: "a730a57"))
        XCTAssertEqual(reviewChecklist(run), [
            ReviewCheck(.ci, .ok, label: "CI", value: "en verde"),
            ReviewCheck(.review, .ok, label: "Review", value: "ronda sobre HEAD a730a57"),
            ReviewCheck(.findings, .ok, label: "Hallazgos", value: "2 corregidos · 1 justificado"),
            ReviewCheck(.base, .ok, label: "Base", value: "sin conflictos"),
            ReviewCheck(.approval, .you, label: "Aprobación", value: "falta la tuya"),
        ])

        // Without a review check nor findings answered, those rows are left out.
        var bare = review
        bare["gate"] = nil
        bare["checks"] = "failing"
        bare["failing"] = 2
        bare["behind"] = true
        bare["requested"] = ["ana"]
        let other = try makeRun("d", status: "in_review", ["pr": ["url": "", "number": 8, "state": "ready", "review": bare]])
        XCTAssertNil(other.pr?.review?.gate)
        XCTAssertEqual(reviewChecklist(other).map(\.value), ["2 fallan", "atrasado con la base", "review pedido a @ana"])
        XCTAssertEqual(reviewChecklist(other).map(\.kind), [.problem, .warn, .wait])

        var stale = review
        stale["gate"] = ["state": "stale", "reviewed": "a730a57", "head": "dc5e5ec"]
        stale["decision"] = "approved"
        stale["approved_by"] = ["leo"]
        let staleRun = try makeRun("e", status: "in_review", ["lang": "en", "pr": ["url": "", "state": "ready", "conflicts": true, "review": stale]])
        XCTAssertEqual(reviewChecklist(staleRun).map(\.value),
                       ["passing", "commits not reviewed, saw a730a57", "conflicts", "approved by @leo"])
        XCTAssertEqual(reviewChecklist(staleRun)[1].kind, .warn)
        XCTAssertEqual(reviewChecklist(try makeRun("f", ["pr": ["url": "", "state": "merged"]])), [])
    }

    func testReworkKeepsItsReason() throws {
        let run = try makeRun("w", ["rework": ["since": 2, "reason": "por el security review: 2 hallazgos a corregir"]])
        XCTAssertEqual(run.rework?.reason, "por el security review: 2 hallazgos a corregir")
        XCTAssertEqual(run.rework?.since, 2)
    }

    func testTheBeamMovesAlongTheOutlineAtASteadySpeed() {
        func point(_ f: Double) -> (x: Double, y: Double) { roundedRectPoint(width: 100, height: 50, radius: 10, fraction: f) }
        let start = point(0)
        XCTAssertEqual(start.x, 10, accuracy: 1e-9)
        XCTAssertEqual(start.y, 0, accuracy: 1e-9)
        XCTAssertEqual(point(1).x, start.x, accuracy: 1e-9)
        // Equal steps of the fraction cover equal lengths of the outline: the chord between steps never exceeds the step.
        let perimeter = 2 * 80 + 2 * 30 + 2 * Double.pi * 10
        let steps = 400
        for i in 0..<steps {
            let a = point(Double(i) / Double(steps)), b = point(Double(i + 1) / Double(steps))
            let chord = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
            XCTAssertLessThanOrEqual(chord, perimeter / Double(steps) + 1e-9)
            XCTAssertGreaterThan(chord, perimeter / Double(steps) * 0.99)
            XCTAssertTrue((0...100).contains(a.x) && (0...50).contains(a.y))
        }
        // Halfway round it is on the bottom edge, mirrored.
        XCTAssertEqual(point(0.5).x, 90, accuracy: 1e-9)
        XCTAssertEqual(point(0.5).y, 50, accuracy: 1e-9)
    }

    func testTheReviewColumnPutsWhatWaitsOnThePersonFirst() throws {
        func run(_ id: String, since: TimeInterval, _ review: [String: Any]?) throws -> Run {
            var pr: [String: Any] = ["url": "", "number": 1, "state": "ready"]
            if let review { pr["review"] = review }
            return try makeRun(id, status: "in_review", ["pr": pr, "pr_review": ["since": since]])
        }
        let waiting = try run("a", since: 100, ["decision": "review_required", "requested": ["ana"]])
        let ready = try run("b", since: 300, ["decision": "approved"])
        let failing = try run("c", since: 200, ["checks": "failing", "requested": ["ana"]])
        let unknown = try run("d", since: 50, nil)
        XCTAssertEqual(byReview([waiting, ready, failing, unknown]).map(\.id), ["b", "c", "d", "a"])
    }

    func testMockupNamesItsPageOrItsFiles() throws {
        XCTAssertEqual(lines("mockup.published", ["url": .string("https://claude.ai/artifact/a"), "files": .array([.string("01-cart.html")])]),
                       ["Mockup: https://claude.ai/artifact/a", "Mockup: https://claude.ai/artifact/a"])
        XCTAssertEqual(lines("mockup.published", ["url": .null, "files": .array([.string("01-cart.html"), .string("02-pay.html")])])[0],
                       "Mockup: 01-cart.html, 02-pay.html")
        let run = try makeRun("m", ["mockup": ["url": "https://claude.ai/artifact/a", "files": ["01-cart.html"]]])
        XCTAssertEqual(run.mockup?.link?.absoluteString, "https://claude.ai/artifact/a")
        XCTAssertNil(try makeRun("l", ["mockup": ["url": NSNull(), "files": ["01-cart.html"]]]).mockup?.link)
    }

    func testMainEventsInBothLanguages() {
        XCTAssertEqual(lines("run.started", ["mode": .string("checkpoints")]),
                       ["Arrancó el run · modo checkpoints", "Run started · checkpoints mode"])
        XCTAssertEqual(lines("stage.entered", ["stage": .string("plan")]), ["Entró a Plan", "Entered Plan"])
        XCTAssertEqual(lines("stage.entered", ["stage": .string("implement"), "reason": .string("el plan no alcanza")]),
                       ["Entró a Implementación (vuelve: el plan no alcanza)", "Entered Implementation (back: el plan no alcanza)"])
        XCTAssertEqual(lines("gate.resolved", ["gate": .string("gate_a"), "outcome": .string("approved"), "by": .string("user")]),
                       ["Aprobaste el spec", "You approved the spec"])
        XCTAssertEqual(lines("gate.resolved", ["gate": .string("gate_b"), "by": .string("auto")]),
                       ["El PR pasó solo", "The PR passed on its own"])
        XCTAssertEqual(lines("gate.resolved", ["gate": .string("gate_a"), "outcome": .string("changes")]),
                       ["Pediste cambios en el spec", "You asked for changes to the spec"])
        XCTAssertEqual(lines("item.committed", ["n": .number(2), "sha": .string("abc1234def5678")]),
                       ["Ítem 2 commiteado · abc1234", "Item 2 committed · abc1234"])
        XCTAssertEqual(lines("question.asked", ["question": .string("¿Aprobás el spec?")]),
                       ["¿Aprobás el spec?", "¿Aprobás el spec?"])
        XCTAssertEqual(lines("blocked", ["reason": .string("un test parece estar mal")]),
                       ["Bloqueado: un test parece estar mal", "Blocked: un test parece estar mal"])
        XCTAssertEqual(lines("run.finished", ["outcome": .string("done"), "summary": .string("PR #43 abierto")]),
                       ["Run terminado: listo. PR #43 abierto", "Run finished: done. PR #43 abierto"])
        XCTAssertEqual(lines("decision", ["text": .string("usar SQLite"), "by": .string("user")]),
                       ["Decisión (vos): usar SQLite", "Decision (you): usar SQLite"])
        XCTAssertEqual(lines("assumption", ["text": .string("el CSV es UTF-8")]),
                       ["Supuesto: el CSV es UTF-8", "Assumption: el CSV es UTF-8"])
        XCTAssertEqual(lines("corrected", ["text": .string("era otro endpoint")]),
                       ["Corregido: era otro endpoint", "Corrected: era otro endpoint"])
        XCTAssertEqual(lines("plan.ready", ["items": .array([.string("a"), .string("b"), .string("c")])]),
                       ["Plan listo: 3 ítems", "Plan ready: 3 items"])
        XCTAssertEqual(lines("pr.opened", ["number": .number(43), "url": .string("https://x/43")]),
                       ["PR #43 abierto (draft)", "PR #43 opened (draft)"])
        XCTAssertEqual(lines("ci.updated", ["state": .string("failing")]), ["CI en rojo", "CI failing"])
        XCTAssertEqual(lines("agent.started", ["role": .string("implementer"), "description": .string("Ítem 5")]),
                       ["Arrancó implementador: Ítem 5", "Started implementer: Ítem 5"])
        XCTAssertEqual(lines("usage", ["stage": .string("implement"), "input": .number(6), "output": .number(812),
                                       "cache_read": .number(41000), "cache_write": .number(900), "usd": .number(0.031)]),
                       ["Uso en Implementación: 42.7k tokens · $0.03", "Usage in Implementation: 42.7k tokens · $0.03"])
        XCTAssertEqual(lines("time", ["stage": .string("plan"), "kind": .string("work"), "seconds": .number(125)]),
                       ["Tiempo de trabajo en Plan: 2m", "Time working in Plan: 2m"])
    }

    func testAnswersListEveryPair() {
        let pairs: JSONValue = .array([
            .object(["header": .string("Alcance"), "question": .string("¿Incluye el CSV?"), "answer": .string("Sí")]),
            .object(["question": .string("¿Y el PDF?")]),
        ])
        XCTAssertEqual(eventLine(event("question.answered", ["pairs": pairs]), lang: .es),
                       "Alcance: ¿Incluye el CSV? → Sí · ¿Y el PDF? → (sin respuesta)")
        XCTAssertEqual(eventLine(event("question.answered", ["answered": .bool(false)]), lang: .en), "You dismissed the question")
    }

    func testUnknownTypesAndMissingDataNeverCrash() {
        XCTAssertEqual(lines("something.new"), ["Evento something.new", "Event something.new"])
        XCTAssertEqual(lines("something.new", ["message": .string("hola")]), ["Evento something.new: hola", "Event something.new: hola"])
        let types = ["run.started", "owner.changed", "risk.set", "stage.entered", "stage.completed", "gate.requested",
                     "gate.resolved", "question.asked", "question.answered", "permission.asked", "permission.resolved",
                     "agent.started", "agent.finished", "task.started", "task.finished", "plan.ready", "item.started",
                     "item.verified", "item.reviewed", "item.committed", "debate.turn", "assumption", "decision",
                     "corrected", "doing", "blocked", "unblocked", "stalled", "pause.requested", "paused", "resumed",
                     "ci.updated", "pr.opened", "pr.ready", "signing.deferred", "signing.done", "github.published",
                     "adapter.ran", "adapter.started", "screenshot.saved", "usage", "time", "run.finished"]
        for type in types {
            for lang in Lang.allCases {
                _ = eventLine(event(type), lang: lang)
                _ = eventLine(event(type, ["stage": .object([:]), "n": .array([]), "pairs": .string("x")]), lang: lang)
            }
        }
        XCTAssertEqual(eventLine(event("stage.entered", ["stage": .string("later")]), lang: .es), "Entró a later")
    }

    func testMinorEvents() {
        for type in ["usage", "time", "doing", "agent.started", "agent.finished", "task.started", "task.finished",
                     "permission.asked", "permission.resolved"] {
            XCTAssertTrue(isMinorEvent(type), type)
        }
        for type in ["stage.entered", "gate.resolved", "question.asked", "item.committed", "blocked", "run.finished",
                     "decision", "something.new"] {
            XCTAssertFalse(isMinorEvent(type), type)
        }
    }

    func testTimelineHidesMinorEventsUnlessAsked() {
        let events = [
            RunEvent(seq: 1, ts: 10, type: "stage.entered", data: ["stage": .string("plan")]),
            RunEvent(seq: 2, ts: 11, type: "usage", data: ["usd": .number(1)]),
            RunEvent(seq: 3, ts: 12, type: "blocked", data: ["reason": .string("falta la clave")]),
        ]
        XCTAssertEqual(timeline(events, lang: .es, includeMinor: false).map(\.text), ["Entró a Plan", "Bloqueado: falta la clave"])
        let all = timeline(events, lang: .es, includeMinor: true)
        XCTAssertEqual(all.map(\.seq), [1, 2, 3])
        XCTAssertEqual(all.map(\.isMinor), [false, true, false])
        XCTAssertEqual(all[2].ts, 12)
    }

    func testAmounts() {
        XCTAssertEqual(usdText(2.8667), "$2.87")
        XCTAssertEqual(usdText(0), "$0.00")
        XCTAssertEqual(usdText(0.001), "<$0.01")
        XCTAssertEqual(tokensText(812), "812")
        XCTAssertEqual(tokensText(42_000), "42k")
        XCTAssertEqual(tokensText(1_719_200), "1.7M")
    }
}
