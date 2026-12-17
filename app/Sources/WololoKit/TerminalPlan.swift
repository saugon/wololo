import Foundation

/// What "Ir a la terminal" does with a run. The session's terminal is looked for and brought to the front, an orphaned
/// run's too: a session that stopped beating (stuck on a slow write, say) can still be open. When none is found, or the
/// run is over (finished), a terminal opens in the run's directory and, unless the run finished, `/wololo resume <id>`
/// goes to the pasteboard to pick it up again there.
public struct TerminalPlan: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case focus
        case open
        case copyResume
    }

    /// Whether the owning session can still have a terminal to bring to the front.
    public let triesFocus: Bool
    /// What to paste in the new terminal, or nil for a finished run, which has nothing to resume.
    public let resumeCommand: String?

    public init(_ run: Run, now: TimeInterval) {
        self.init(id: run.id, status: effectiveStatus(run, now: now))
    }

    public init(id: String, status: RunStatus) {
        triesFocus = !status.isTerminal
        resumeCommand = status.isTerminal ? nil : "/wololo resume \(id)"
    }

    /// The steps once the search is over: `focused` says whether it brought a terminal to the front. A run that was
    /// not looked for counts as not found.
    public func steps(focused: Bool) -> [Step] {
        if triesFocus && focused { return [.focus] }
        return resumeCommand == nil ? [.open] : [.open, .copyResume]
    }
}

/// Where the new terminal opens: the session's directory, else the project's, else home when neither exists.
public enum TerminalDirectory: Equatable, Sendable {
    case cwd(String)
    case project(String)
    case home(String)

    public var path: String {
        switch self {
        case .cwd(let path), .project(let path), .home(let path): return path
        }
    }

    /// `isDirectory` says whether a path is an existing directory; empty paths never are.
    public init(cwd: String, projectPath: String, home: String, isDirectory: (String) -> Bool) {
        if !cwd.isEmpty && isDirectory(cwd) {
            self = .cwd(cwd)
        } else if !projectPath.isEmpty && isDirectory(projectPath) {
            self = .project(projectPath)
        } else {
            self = .home(home)
        }
    }
}

/// A terminal the run's session can be looked for in, in the order they are asked.
public enum TerminalApp: String, Equatable, Sendable, CaseIterable {
    case iTerm2 = "iTerm2"
    case ghostty = "Ghostty"
}

/// An open terminal session, as the terminal reports it: its id (iTerm2's tty, Ghostty's terminal id), the job in the
/// foreground (iTerm2 only), its directory and its tty device (`/dev/ttys001`).
public struct TerminalPane: Equatable, Sendable {
    public var id: String
    public var job: String
    public var path: String
    public var tty: String

    public init(id: String, job: String, path: String, tty: String = "") {
        self.id = id
        self.job = job
        self.path = path
        self.tty = tty
    }
}

/// The sessions one running terminal reported.
public struct TerminalListing: Equatable, Sendable {
    public var app: TerminalApp
    public var panes: [TerminalPane]

    public init(app: TerminalApp, panes: [TerminalPane]) {
        self.app = app
        self.panes = panes
    }
}

public struct PaneMatch: Equatable, Sendable {
    public var app: TerminalApp
    public var pane: TerminalPane
    /// Whether the pane is in the session's own directory, not a folder above it.
    public var isExact: Bool
}

/// The pane the session runs in, across every terminal's listing. When the session's tty is known, the pane on that tty
/// is it, whatever directory the terminal reports: several sessions of one repository share their `cwd`, and a
/// terminal's reported directory can lag behind. Otherwise, the pane it started in `cwd` most likely. `owner.cwd` is where
/// the shell was when the session started, so a pane in that exact directory wins, in any terminal, the agent's
/// `node` job first, then in listing order. Only when none is exact does a pane in a folder above `cwd` count, and only
/// one inside the project (never home or `/`), the deepest first: a shell left at `~` must not stand for every run.
/// Panes in folders below `cwd` (another worktree of the repo) never count, nor those on a tty in `taken`, where another
/// Claude Code session runs. Paths are compared normalized.
public func matchPane(cwd: String, projectPath: String, home: String, tty: String = "", taken: Set<String> = [],
                      in listings: [TerminalListing]) -> PaneMatch? {
    let device = ttyPath(tty)
    if !device.isEmpty {
        for listing in listings {
            if let pane = listing.panes.first(where: { ttyPath($0.tty) == device }) {
                return PaneMatch(app: listing.app, pane: pane, isExact: true)
            }
        }
    }
    let target = normalizedPath(cwd)
    guard !target.isEmpty else { return nil }
    let candidates = listings.flatMap { listing in
        listing.panes.compactMap { pane -> (app: TerminalApp, pane: TerminalPane, path: String)? in
            let path = normalizedPath(pane.path)
            return path.isEmpty || taken.contains(ttyPath(pane.tty)) ? nil : (listing.app, pane, path)
        }
    }
    let exact = candidates.filter { $0.path == target }
    if let best = exact.first(where: { $0.pane.job == "node" }) ?? exact.first {
        return PaneMatch(app: best.app, pane: best.pane, isExact: true)
    }

    let project = normalizedPath(projectPath)
    guard !project.isEmpty else { return nil }
    let excluded: Set<String> = ["/", normalizedPath(home)]
    let ancestors = candidates.filter { candidate in
        !excluded.contains(candidate.path)
            && target.hasPrefix(candidate.path + "/")
            && (candidate.path == project || candidate.path.hasPrefix(project + "/"))
    }
    let best = ancestors.max { lhs, rhs in
        if lhs.path.count != rhs.path.count { return lhs.path.count < rhs.path.count }
        // Ties keep the first: only a `node` job after a shell replaces it.
        return lhs.pane.job != "node" && rhs.pane.job == "node"
    }
    return best.map { PaneMatch(app: $0.app, pane: $0.pane, isExact: false) }
}

/// A path as it can be compared: `~` expanded, `.`/`..` and symlinks resolved, no trailing slash. Empty stays empty.
public func normalizedPath(_ path: String) -> String {
    guard !path.isEmpty else { return "" }
    let standardized = ((path as NSString).expandingTildeInPath as NSString).standardizingPath
    var resolved = (standardized as NSString).resolvingSymlinksInPath
    while resolved.count > 1 && resolved.hasSuffix("/") { resolved.removeLast() }
    return resolved
}

/// A tty as a device path: `ttys001` and `/dev/ttys001` both read `/dev/ttys001`; `??` (no terminal) and empty read "".
public func ttyPath(_ tty: String) -> String {
    let trimmed = tty.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty || trimmed.hasPrefix("?") { return "" }
    return trimmed.hasPrefix("/") ? trimmed : "/dev/" + trimmed
}

/// A Claude Code process as `~/.claude/sessions` names it. Whether it still runs is for the caller to check.
public struct SessionProcess: Equatable, Sendable {
    public var sessionID: String
    public var pid: Int32

    public init(sessionID: String, pid: Int32) {
        self.sessionID = sessionID
        self.pid = pid
    }
}

/// Every process in the `<pid>.json` files of `directory`.
public func sessionProcesses(in directory: URL) -> [SessionProcess] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    return names.filter { $0.hasSuffix(".json") }.compactMap { name in
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = object["sessionId"] as? String, !id.isEmpty,
              let pid = (object["pid"] as? NSNumber)?.int32Value, pid > 1
        else { return nil }
        return SessionProcess(sessionID: id, pid: pid)
    }
}

/// Where a run's session is, among the Claude Code processes running now.
public enum SessionPlace: Equatable, Sendable {
    /// No process runs it: it has no terminal, and any pane found by its folder would be somebody else's.
    case closed
    /// It runs, on `tty` ("" when it has none or it is not known); `taken` are the ttys of the other sessions.
    case open(tty: String, taken: Set<String>)

    /// `ps` is the output of `ps -o pid=,tty=,comm=` for `processes`: a pid missing from it, or that is no longer a
    /// `claude`, is not running. With no processes named at all nothing is known, and the folder is all there is.
    public init(sessionID: String, processes: [SessionProcess], ps: String) {
        var ttys: [Int32: String] = [:]
        for line in ps.split(whereSeparator: \.isNewline) {
            let columns = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard columns.count >= 3, let pid = Int32(columns[0]),
                  (columns[columns.count - 1] as NSString).lastPathComponent == "claude" else { continue }
            ttys[pid] = ttyPath(columns[1])
        }
        let own = processes.filter { $0.sessionID == sessionID }.compactMap { ttys[$0.pid] }
        if own.isEmpty && !sessionID.isEmpty && !processes.isEmpty {
            self = .closed
            return
        }
        let tty = own.first { !$0.isEmpty } ?? ""
        let others = processes.filter { $0.sessionID != sessionID }.compactMap { ttys[$0.pid] }
        self = .open(tty: tty, taken: Set(others).subtracting(["", tty]))
    }
}

/// The pid of the Claude Code process that runs `sessionID`, from the `<pid>.json` files Claude Code keeps in
/// `~/.claude/sessions` (`{"pid": …, "sessionId": …}`), or nil when none names it. Whether that pid still runs is
/// for the caller to check.
public func sessionPID(_ sessionID: String, in directory: URL) -> Int32? {
    guard !sessionID.isEmpty else { return nil }
    return sessionProcesses(in: directory).first { $0.sessionID == sessionID }?.pid
}

/// Whether the Claude Code process running `sessionID` is still alive: its pid from `~/.claude/sessions`, then a
/// signal 0. A run that stopped beating while this holds lost its mod, not its session.
public func sessionProcessAlive(_ sessionID: String) -> Bool {
    let sessions = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/sessions")
    guard let pid = sessionPID(sessionID, in: sessions) else { return false }
    return kill(pid, 0) == 0 || errno == EPERM
}

/// Parses the tab-separated `id, job, path[, tty]` lines the listing scripts return, skipping lines without an id.
public func parsePanes(_ raw: String) -> [TerminalPane] {
    raw.split(whereSeparator: \.isNewline).compactMap { line in
        let columns = line.components(separatedBy: "\t")
        guard columns.count >= 3, !columns[0].isEmpty else { return nil }
        return TerminalPane(
            id: columns[0],
            job: columns[1].trimmingCharacters(in: .whitespaces),
            path: columns[2],
            tty: columns.count >= 4 ? columns[3].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        )
    }
}

/// `text` as an AppleScript string literal, quotes included, safe to put in a script's source.
public func appleScriptString(_ text: String) -> String {
    var literal = "\""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "\\": literal += "\\\\"
        case "\"": literal += "\\\""
        case "\n": literal += "\\n"
        case "\r": literal += "\\r"
        case "\t": literal += "\\t"
        default: literal.unicodeScalars.append(scalar)
        }
    }
    return literal + "\""
}
