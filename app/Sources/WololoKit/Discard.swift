import Foundation

/// "Descartar": cancels a run no session holds anymore (paused or orphaned, with no heartbeat for `orphanAfterSeconds`),
/// so it leaves the board without opening a terminal to resume it first. It writes what the mod's own cancel writes:
/// a `run.finished {outcome: cancelled}` line at the end of `events.jsonl`, and the snapshot as that event leaves it.
/// A run a live session holds is never touched: that session would write it back.
///
/// "Pausar" moves a run that lost its session down to "En pausa", for when the person means to pick it up later: it
/// writes the mod's own `paused {note}`, so `/wololo resume` takes it back as from any pause.
///
/// "Marcar terminado" is its sibling for a run in review whose session is gone: the PR merged, or the person is done
/// with it, and no session is there to notice. It writes the same, with `outcome: done`.
public enum RunDiscard {
    public enum Failure: Error, Equatable {
        case notDiscardable
        case unreadable(String)
    }

    public static func canDiscard(_ run: Run, now: TimeInterval) -> Bool {
        !run.status.isTerminal && run.outcome == nil && isUnheld(run, now: now)
    }

    /// Only a run in review: its work is done and waits on the PR. The heartbeat is compared directly, since a run in
    /// review is never orphaned.
    public static func canMarkDone(_ run: Run, now: TimeInterval) -> Bool {
        run.status == .inReview && run.outcome == nil && isUnheld(run, now: now)
    }

    /// Only a run that lost its session: one a session holds is paused from it, with /wololo pause.
    public static func canPause(_ run: Run, now: TimeInterval) -> Bool {
        effectiveStatus(run, now: now) == .orphaned && run.outcome == nil && isUnheld(run, now: now)
    }

    /// Pauses the run in `runDir`, read again from disk like `discard`.
    public static func pause(runDir: URL, now: TimeInterval = Date().timeIntervalSince1970,
                             note: String = "Pausado desde Wololo.") throws {
        try write(runDir: runDir, type: "paused", payload: ["note": note], now: now, allowed: canPause) { object, ts in
            object["paused"] = ["note": note, "since": ts]
            object["pause_requested_at"] = NSNull()
            object["doing"] = NSNull()
            object["status"] = "paused"
        }
    }

    /// Cancels the run in `runDir`, read again from disk so a session that took it back in the meantime wins.
    public static func discard(runDir: URL, now: TimeInterval = Date().timeIntervalSince1970,
                               summary: String = "Descartado desde Wololo.") throws {
        try finish(runDir: runDir, outcome: "cancelled", summary: summary, now: now, allowed: canDiscard)
    }

    /// Finishes the run in review in `runDir` as done, read again from disk like `discard`.
    public static func markDone(runDir: URL, now: TimeInterval = Date().timeIntervalSince1970,
                                summary: String = "Marcado como terminado desde Wololo.") throws {
        try finish(runDir: runDir, outcome: "done", summary: summary, now: now, allowed: canMarkDone)
    }

    /// Finishes as done the run in `runDir` whose PR GitHub says is merged, as the mod does when its session is there to
    /// see it: `pr.merged`, then `run.finished`.
    public static func finishMerged(runDir: URL, now: TimeInterval = Date().timeIntervalSince1970) throws {
        var summary = ""
        try write(runDir: runDir, type: "pr.merged", payload: [:], now: now, allowed: canMarkDone) { object, _ in
            guard var pr = object["pr"] as? [String: Any] else { return }
            pr["state"] = "merged"
            pr["merging"] = NSNull()
            object["pr"] = pr
            let name = (pr["number"] as? Int).map { "PR #\($0)" } ?? "PR"
            summary = object["lang"] as? String == "en" ? "\(name) merged." : "\(name) mergeado."
        }
        try finish(runDir: runDir, outcome: "done", summary: summary, now: now, allowed: canMarkDone)
    }

    /// The runs whose PR the app has to look at itself: in review, with nobody's session to notice the merge.
    public static func unwatchedPRs(_ runs: [Run], now: TimeInterval) -> [(id: String, url: String)] {
        runs.compactMap { run in
            guard canMarkDone(run, now: now), let url = run.pr?.url, url.hasPrefix("https://") else { return nil }
            return (run.id, url)
        }
    }

    private static func isUnheld(_ run: Run, now: TimeInterval) -> Bool {
        now - run.owner.heartbeatAt > orphanAfterSeconds
    }

    /// Appends `run.finished {outcome, summary}` and writes the snapshot that event leaves.
    private static func finish(runDir: URL, outcome: String, summary: String, now: TimeInterval,
                               allowed: (Run, TimeInterval) -> Bool) throws {
        try write(runDir: runDir, type: "run.finished", payload: ["outcome": outcome, "summary": summary], now: now,
                  allowed: allowed) { object, ts in
            object["outcome"] = outcome
            object["status"] = outcome
            object["summary"] = summary
            object["finished_at"] = ts
            object["doing"] = NSNull()
            object["waiting"] = NSNull()
            if let stages = object["stages"] as? [[String: Any]] {
                object["stages"] = stages.map { stage in
                    var stage = stage
                    if stage["finished_at"] == nil || stage["finished_at"] is NSNull { stage["finished_at"] = ts }
                    return stage
                }
            }
        }
    }

    /// Appends the event at the end of `events.jsonl` and writes the snapshot `apply` leaves, if `allowed` still holds
    /// for the run as it is on disk now.
    private static func write(runDir: URL, type: String, payload: [String: Any], now: TimeInterval,
                              allowed: (Run, TimeInterval) -> Bool,
                              apply: (inout [String: Any], TimeInterval) -> Void) throws {
        let snapshotURL = runDir.appendingPathComponent("run.json")
        let eventsURL = runDir.appendingPathComponent("events.jsonl")
        guard let data = try? Data(contentsOf: snapshotURL),
              var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { throw Failure.unreadable(snapshotURL.path) }
        let run = try Run.decode(from: data)
        guard allowed(run, now) else { throw Failure.notDiscardable }

        let id = object["id"] as? String ?? run.id
        let ts = (now * 1000).rounded() / 1000
        let seq = max(lastSeq(eventsURL), object["last_seq"] as? Int ?? 0) + 1
        let event: [String: Any] = [
            "v": 1, "seq": seq, "ts": ts, "run": id, "type": type, "data": payload,
        ]
        try append(JSONSerialization.data(withJSONObject: event, options: [.sortedKeys]), to: eventsURL)

        apply(&object, ts)
        object["last_seq"] = seq
        object["updated_at"] = ts
        let snapshot = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        // Like the mod: a staging file renamed into place, so a reader never sees half a snapshot.
        let staging = runDir.appendingPathComponent("run.json.desk-\(UUID().uuidString.prefix(6)).tmp")
        try snapshot.write(to: staging)
        guard rename(staging.path, snapshotURL.path) == 0 else {
            try? FileManager.default.removeItem(at: staging)
            throw Failure.unreadable(snapshotURL.path)
        }
    }

    private static func lastSeq(_ url: URL) -> Int {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        for line in text.split(separator: "\n").reversed() {
            if let object = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
               let seq = object["seq"] as? Int {
                return seq
            }
        }
        return 0
    }

    private static func append(_ line: Data, to url: URL) throws {
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        // A log whose last line has no newline yet still gets the event on a line of its own.
        var needsBreak = false
        if end > 0 {
            try handle.seek(toOffset: end - 1)
            needsBreak = try handle.read(upToCount: 1) != Data("\n".utf8)
            try handle.seekToEnd()
        }
        try handle.write(contentsOf: (needsBreak ? Data("\n".utf8) : Data()) + line + Data("\n".utf8))
    }
}
