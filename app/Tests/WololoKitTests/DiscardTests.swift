import XCTest
@testable import WololoKit

/// "Descartar" cancels a run no session holds, as the mod's cancel would; a run a live session holds is left alone.
final class DiscardTests: XCTestCase {
    func testOnlyARunNoSessionHoldsCanBeDiscarded() throws {
        let stale: [String: Any] = ["owner": ["cwd": "/tmp", "heartbeat_at": fixtureNow - 120]]
        XCTAssertTrue(RunDiscard.canDiscard(try makeRun("r1", status: "paused", stale), now: fixtureNow))
        XCTAssertTrue(RunDiscard.canDiscard(try makeRun("r2", status: "running", stale), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canDiscard(try makeRun("r3", status: "paused"), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canDiscard(try makeRun("r4", status: "running"), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canDiscard(try makeRun("r5", status: "done", stale), now: fixtureNow))
    }

    func testDiscardAppendsTheCancelAndWritesTheSnapshotItLeaves() throws {
        let store = try StoreFixture()
        let now = Date().timeIntervalSince1970
        try store.write("r1", status: "paused", heartbeat: now - 600, [
            "last_seq": 2,
            "stages": [["id": "context", "started_at": now - 900, "finished_at": NSNull()]],
        ])
        try store.append(#"{"v":1,"seq":1,"ts":1,"run":"r1","type":"run.started","data":{}}"# + "\n", toEventsOf: "r1")
        try store.append(#"{"v":1,"seq":2,"ts":2,"run":"r1","type":"paused","data":{"note":"x"}}"# + "\n", toEventsOf: "r1")
        let dir = store.runsURL.appendingPathComponent("r1")

        try RunDiscard.discard(runDir: dir, now: now)

        let lines = try String(contentsOf: dir.appendingPathComponent("events.jsonl"), encoding: .utf8).split(separator: "\n")
        XCTAssertEqual(lines.count, 3)
        let event = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(lines[2].utf8)) as? [String: Any])
        XCTAssertEqual(event["seq"] as? Int, 3)
        XCTAssertEqual(event["type"] as? String, "run.finished")
        XCTAssertEqual((event["data"] as? [String: Any])?["outcome"] as? String, "cancelled")

        let run = try Run.decode(from: Data(contentsOf: store.runFile("r1")))
        XCTAssertEqual(run.status, .cancelled)
        XCTAssertEqual(run.outcome, "cancelled")
        let snapshot = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.runFile("r1"))) as? [String: Any])
        XCTAssertEqual(snapshot["last_seq"] as? Int, 3)
        let stage = try XCTUnwrap((snapshot["stages"] as? [[String: Any]])?.first)
        XCTAssertNotNil(stage["finished_at"] as? Double)
        XCTAssertThrowsError(try RunDiscard.discard(runDir: dir, now: now))
    }

    /// "Pausar" moves a run that lost its session under the board, with the mod's own paused event.
    func testPauseWritesThePausedEventForARunThatLostItsSession() throws {
        let stale: [String: Any] = ["owner": ["cwd": "/tmp", "heartbeat_at": fixtureNow - 120]]
        XCTAssertTrue(RunDiscard.canPause(try makeRun("r1", status: "running", stale), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canPause(try makeRun("r2", status: "paused", stale), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canPause(try makeRun("r3", status: "in_review", stale), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canPause(try makeRun("r4", status: "running"), now: fixtureNow))

        let store = try StoreFixture()
        let now = Date().timeIntervalSince1970
        try store.write("r1", status: "running", heartbeat: now - 600, ["last_seq": 4, "doing": ["text": "x", "since": 1]])
        let dir = store.runsURL.appendingPathComponent("r1")
        try RunDiscard.pause(runDir: dir, now: now)

        let line = try String(contentsOf: dir.appendingPathComponent("events.jsonl"), encoding: .utf8).split(separator: "\n").last
        let event = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(try XCTUnwrap(line).utf8)) as? [String: Any])
        XCTAssertEqual(event["type"] as? String, "paused")
        XCTAssertEqual(event["seq"] as? Int, 5)
        let run = try Run.decode(from: Data(contentsOf: store.runFile("r1")))
        XCTAssertEqual(run.status, .paused)
        XCTAssertEqual(run.paused?.note, "Pausado desde Wololo.")
        XCTAssertNil(run.doing)
        XCTAssertEqual(Board(runs: [run], now: now, mode: .grid).onHold.map(\.id), ["r1"])
    }

    func testARunASessionHoldsIsNotWritten() throws {
        let store = try StoreFixture()
        try store.write("r1", status: "paused")
        let dir = store.runsURL.appendingPathComponent("r1")
        let before = try Data(contentsOf: store.runFile("r1"))
        XCTAssertThrowsError(try RunDiscard.discard(runDir: dir)) { error in
            XCTAssertEqual(error as? RunDiscard.Failure, .notDiscardable)
        }
        XCTAssertEqual(try Data(contentsOf: store.runFile("r1")), before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("events.jsonl").path))
    }

    /// "Marcar terminado" only for a run in review no session holds: compared by heartbeat, since it is never orphaned.
    func testOnlyARunInReviewNoSessionHoldsCanBeMarkedDone() throws {
        let stale: [String: Any] = ["owner": ["cwd": "/tmp", "heartbeat_at": fixtureNow - 120]]
        let inReview = try makeRun("r1", status: "in_review", stale)
        XCTAssertEqual(effectiveStatus(inReview, now: fixtureNow), .inReview)
        XCTAssertTrue(RunDiscard.canMarkDone(inReview, now: fixtureNow))
        XCTAssertTrue(RunDiscard.canDiscard(inReview, now: fixtureNow))
        XCTAssertFalse(RunDiscard.canMarkDone(try makeRun("r2", status: "in_review"), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canMarkDone(try makeRun("r3", status: "paused", stale), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canMarkDone(try makeRun("r4", status: "running", stale), now: fixtureNow))
        XCTAssertFalse(RunDiscard.canMarkDone(try makeRun("r5", status: "done", stale), now: fixtureNow))
    }

    func testMarkDoneAppendsTheFinishAndWritesTheSnapshotItLeaves() throws {
        let store = try StoreFixture()
        let now = Date().timeIntervalSince1970
        try store.write("r1", status: "in_review", heartbeat: now - 600, [
            "last_seq": 1,
            "pr_review": ["since": now - 700],
            "stages": [["id": "pr", "started_at": now - 900, "finished_at": NSNull()]],
        ])
        try store.append(#"{"v":1,"seq":1,"ts":1,"run":"r1","type":"review.waiting","data":{}}"# + "\n", toEventsOf: "r1")
        let dir = store.runsURL.appendingPathComponent("r1")

        try RunDiscard.markDone(runDir: dir, now: now)

        let lines = try String(contentsOf: dir.appendingPathComponent("events.jsonl"), encoding: .utf8).split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        let event = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any])
        XCTAssertEqual(event["seq"] as? Int, 2)
        XCTAssertEqual(event["type"] as? String, "run.finished")
        let data = try XCTUnwrap(event["data"] as? [String: Any])
        XCTAssertEqual(data["outcome"] as? String, "done")
        XCTAssertEqual(data["summary"] as? String, "Marcado como terminado desde Wololo.")

        let run = try Run.decode(from: Data(contentsOf: store.runFile("r1")))
        XCTAssertEqual(run.status, .done)
        XCTAssertEqual(run.outcome, "done")
        XCTAssertEqual(run.summary, "Marcado como terminado desde Wololo.")
        XCTAssertEqual(try XCTUnwrap(run.finishedAt), now, accuracy: 0.001)
        XCTAssertNotNil(run.stages.first?.finishedAt)
        XCTAssertThrowsError(try RunDiscard.markDone(runDir: dir, now: now)) { error in
            XCTAssertEqual(error as? RunDiscard.Failure, .notDiscardable)
        }
    }

    func testARunInReviewASessionHoldsIsNotMarkedDone() throws {
        let store = try StoreFixture()
        try store.write("r1", status: "in_review")
        let dir = store.runsURL.appendingPathComponent("r1")
        let before = try Data(contentsOf: store.runFile("r1"))
        XCTAssertThrowsError(try RunDiscard.markDone(runDir: dir))
        XCTAssertEqual(try Data(contentsOf: store.runFile("r1")), before)
    }

    func testARunWhosePRMergedWithNoSessionFinishesAsTheModWouldFinishIt() throws {
        let store = try StoreFixture()
        let now = Date().timeIntervalSince1970
        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready", "merging": ["at": now - 700]]
        try store.write("r1", status: "in_review", heartbeat: now - 600, ["last_seq": 4, "pr": pr])
        let dir = store.runsURL.appendingPathComponent("r1")

        try RunDiscard.finishMerged(runDir: dir, now: now)

        let events = try String(contentsOf: dir.appendingPathComponent("events.jsonl"), encoding: .utf8).split(separator: "\n").map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
        XCTAssertEqual(events.map { $0["type"] as? String }, ["pr.merged", "run.finished"])
        XCTAssertEqual(events.map { $0["seq"] as? Int }, [5, 6])
        let run = try Run.decode(from: Data(contentsOf: store.runFile("r1")))
        XCTAssertEqual(run.status, .done)
        XCTAssertEqual(run.pr?.state, "merged")
        XCTAssertNil(run.pr?.merging)
        XCTAssertEqual(run.summary, "PR #7 mergeado.")
    }

    func testOnlyRunsInReviewWithNoSessionHaveTheirPRLookedAt() throws {
        let pr: [String: Any] = ["url": "https://github.com/acme/web/pull/7", "number": 7, "state": "ready"]
        let stale: [String: Any] = ["pr": pr, "owner": ["cwd": "/tmp", "heartbeat_at": fixtureNow - 600]]
        let live: [String: Any] = ["pr": pr, "owner": ["cwd": "/tmp", "heartbeat_at": fixtureNow - 5]]
        let runs = [
            try makeRun("gone", status: "in_review", stale),
            try makeRun("held", status: "in_review", live),
            try makeRun("paused", status: "paused", stale),
            try makeRun("no-pr", status: "in_review", ["owner": ["cwd": "/tmp", "heartbeat_at": fixtureNow - 600]]),
        ]
        XCTAssertEqual(RunDiscard.unwatchedPRs(runs, now: fixtureNow).map(\.id), ["gone"])
    }
}
