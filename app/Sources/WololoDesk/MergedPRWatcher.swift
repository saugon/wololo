import Foundation
import os
import WololoKit

private let log = Logger(subsystem: "com.saugon.wololo-desk", category: "merged-prs")

/// Finishes the runs in review whose PR merged after their session closed. A run's own session is who asks GitHub about
/// its PR, so without one its card would keep saying what the PR was when the session closed. Only the merge is looked
/// for, with the person's own `gh`, at launch and every five minutes, and only for runs no session holds.
@MainActor
final class MergedPRWatcher {
    private static let interval: TimeInterval = 5 * 60
    private static let gh = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"].first { FileManager.default.isExecutableFile(atPath: $0) }

    private let model: () -> RunsModel
    private var timer: Timer?
    private var isChecking = false

    init(model: @escaping () -> RunsModel) {
        self.model = model
    }

    func start() {
        guard timer == nil, Self.gh != nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = Self.interval / 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        check()
    }

    private func check() {
        let model = model()
        guard !isChecking, let gh = Self.gh, !DataDirectory.isSampleData(model.dataDirectory.url) else { return }
        let pending = RunDiscard.unwatchedPRs(model.runs, now: Date().timeIntervalSince1970)
        guard !pending.isEmpty else { return }
        isChecking = true
        Task {
            defer { isChecking = false }
            for (id, url) in pending where await Self.isMerged(url, gh: gh) {
                do {
                    try RunDiscard.finishMerged(runDir: model.dataDirectory.runURL(id: id))
                    log.notice("finished \(id, privacy: .public): its PR merged")
                } catch {
                    // A session took it back meanwhile: it sees the merge itself.
                    log.notice("could not finish \(id, privacy: .public): \(String(describing: error), privacy: .public)")
                }
            }
            model.refresh()
        }
    }

    private nonisolated static func isMerged(_ url: String, gh: String) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: gh)
                process.arguments = ["pr", "view", url, "--json", "state", "--jq", ".state"]
                let out = Pipe()
                process.standardOutput = out
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return continuation.resume(returning: false) }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let state = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: process.terminationStatus == 0 && state == "MERGED")
            }
        }
    }
}
