import AppKit
import os
import WololoKit

private let log = Logger(subsystem: "com.saugon.wololo-desk", category: "terminal")

/// Brings to the front the terminal a session runs in: every running iTerm2 and Ghostty lists its sessions, and
/// `matchPane` picks one, by the tty of the session's Claude Code process when it has one (`place`), else by its
/// directory as Megadesk's `focusByCwd` (the exact directory first, in either terminal), never one where another session
/// runs, and that one is selected. A session no process runs is not found, without asking. Only terminals already running are asked, through AppleScript, which needs
/// the Automation permission for each: macOS asks for it with `NSAppleEventsUsageDescription` (`Resources/Info.plist`),
/// and denies the scripts without asking when that key, or under the hardened runtime the
/// `com.apple.security.automation.apple-events` entitlement, is missing.
enum TerminalFocuser {
    enum FocusResult: Equatable, Sendable {
        case found
        case notFound
        /// macOS denied the Automation permission for this terminal ("iTerm2", "Ghostty").
        case denied(String)
    }

    /// Asking iTerm2 for every session's variables is slow, so the scripts run here, off the main thread, one at a
    /// time (`NSAppleScript` is not thread-safe). `RunLauncher`'s run here too, never beside these.
    static let queue = DispatchQueue(label: "com.saugon.wololo-desk.terminal-focuser")

    static let iTermID = "com.googlecode.iterm2"
    static let ghosttyID = "com.mitchellh.ghostty"

    static func bundleID(_ app: TerminalApp) -> String {
        switch app {
        case .iTerm2: return iTermID
        case .ghostty: return ghosttyID
        }
    }

    /// `.denied` only when no session was found and a terminal refused a script.
    static func focus(sessionID: String, cwd: String, projectPath: String) async -> FocusResult {
        await focus(sessionID: sessionID, cwd: cwd, projectPath: projectPath, typing: nil).result
    }

    /// Brings the session's terminal to the front and, when `typing` is given, types it there followed by Return: only
    /// in the pane of the session's own Claude Code process (found by its tty), never in one matched by its directory
    /// alone, which may be a plain shell. `typed` says whether it was typed.
    static func focus(sessionID: String, cwd: String, projectPath: String, typing: String?) async -> (result: FocusResult, typed: Bool) {
        guard !cwd.isEmpty || !sessionID.isEmpty else { return (.notFound, false) }
        let (result, app, typed) = await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: locate(sessionID: sessionID, cwd: cwd, projectPath: projectPath, typing: typing))
            }
        }
        if result == .found && app == .ghostty { await releaseKeyWindow() }
        return (result, typed)
    }

    /// Looks for the session's terminal only while a process runs the session.
    private static func locate(sessionID: String, cwd: String, projectPath: String, typing: String?) -> (FocusResult, TerminalApp?, Bool) {
        guard case .open(let tty, let taken) = place(of: sessionID) else {
            log.notice("focus session=\(sessionID, privacy: .public) closed")
            return (.notFound, nil, false)
        }
        log.notice("focus session=\(sessionID, privacy: .public) cwd=\(cwd, privacy: .public) tty=\(tty.isEmpty ? "-" : tty, privacy: .public)")
        return search(cwd: cwd, projectPath: projectPath, tty: tty, taken: taken, typing: typing)
    }

    /// The result, the terminal brought to the front, and whether `typing` was typed in it.
    private static func search(cwd: String, projectPath: String, tty: String, taken: Set<String>, typing: String?) -> (FocusResult, TerminalApp?, Bool) {
        var listings: [TerminalListing] = []
        var denied: TerminalApp?
        for app in TerminalApp.allCases where isRunning(app) {
            switch run(listScript(app), in: app) {
            case .value(let raw): listings.append(TerminalListing(app: app, panes: parsePanes(raw)))
            case .denied: denied = denied ?? app
            case .flag, .failed: break
            }
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let notFound = denied.map { FocusResult.denied($0.rawValue) } ?? .notFound
        log.notice("listed \(listings.map { "\($0.app.rawValue): \($0.panes.map(\.tty).joined(separator: ","))" }.joined(separator: "; "), privacy: .public)")
        guard let match = matchPane(cwd: cwd, projectPath: projectPath, home: home, tty: tty, taken: taken, in: listings) else {
            log.notice("no pane matched")
            return (notFound, nil, false)
        }
        if let typing, !tty.isEmpty, ttyPath(match.pane.tty) == tty {
            // The session's own pane: focus it and type there. A terminal whose dictionary lacks the typing command
            // (a Ghostty before 1.4) fails to compile the script: then it is only focused, and the caller copies the text.
            let outcome = run(focusScript(match, typing: typing), in: match.app)
            log.notice("focus and type script: \(String(describing: outcome), privacy: .public)")
            switch outcome {
            case .flag(true): return (.found, match.app, true)
            case .denied: return (.denied(match.app.rawValue), nil, false)
            case .value, .flag(false), .failed: break
            }
        }
        log.notice("matched \(match.app.rawValue, privacy: .public) pane=\(match.pane.id, privacy: .public) tty=\(match.pane.tty, privacy: .public) exact=\(match.isExact)")
        // While a window comes to the front, Ghostty can list its windows half-updated and the script fails midway:
        // one more try, a moment later, before taking the session as not found and opening a terminal beside it.
        var outcome = run(focusScript(match), in: match.app)
        if case .failed = outcome {
            Thread.sleep(forTimeInterval: 0.3)
            outcome = run(focusScript(match), in: match.app)
        }
        log.notice("focus script: \(String(describing: outcome), privacy: .public)")
        switch outcome {
        case .flag(true): return (.found, match.app, false)
        case .denied: return (.denied(match.app.rawValue), nil, false)
        case .value, .flag(false), .failed: return (notFound, nil, false)
        }
    }

    /// Where the session runs: the processes `~/.claude/sessions` names, then `ps`, which says which of them still are
    /// `claude` processes and on what tty. When `ps` cannot run, only the folder is left to go by.
    private static func place(of sessionID: String) -> SessionPlace {
        let sessions = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/sessions")
        let processes = sessionProcesses(in: sessions)
        guard !processes.isEmpty else { return .open(tty: "", taken: []) }
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-o", "pid=,tty=,comm=", "-p", processes.map { String($0.pid) }.joined(separator: ",")]
        let out = Pipe()
        ps.standardOutput = out
        ps.standardError = FileHandle.nullDevice
        guard (try? ps.run()) != nil else { return .open(tty: "", taken: []) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()
        return SessionPlace(sessionID: sessionID, processes: processes, ps: String(decoding: data, as: UTF8.self))
    }

    private static func isRunning(_ app: TerminalApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID(app)).isEmpty
    }

    // MARK: Scripts

    /// One `id <tab> job <tab> path <tab> tty` line per session: iTerm2's tty, foreground job, directory and tty again;
    /// Ghostty's terminal id, working directory and tty (it does not report the job).
    private static func listScript(_ app: TerminalApp) -> String {
        switch app {
        case .iTerm2:
            return """
            tell application "iTerm2"
                set d to (character id 9)
                set out to ""
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            set p to ""
                            try
                                set p to (variable s named "path")
                            end try
                            set jn to ""
                            try
                                set jn to (variable s named "jobName")
                            end try
                            set out to out & (tty of s) & d & jn & d & p & d & (tty of s) & linefeed
                        end repeat
                    end repeat
                end repeat
                return out
            end tell
            """
        case .ghostty:
            return """
            tell application "Ghostty"
                set d to (character id 9)
                set out to ""
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with term in terminals of t
                            set p to ""
                            try
                                set p to (working directory of term)
                            end try
                            set y to ""
                            try
                                set y to (tty of term)
                            end try
                            set out to out & ((id of term) as text) & d & d & p & d & y & linefeed
                        end repeat
                    end repeat
                end repeat
                return out
            end tell
            """
        }
    }

    /// `typing` is typed in the pane after it is focused, then Return: iTerm2's `write text` ends the line itself,
    /// Ghostty's `input text` pastes it and `send key "enter"` submits it.
    private static func focusScript(_ match: PaneMatch, typing: String? = nil) -> String {
        let id = appleScriptString(match.pane.id)
        let iTermTyping = typing.map { "\n                                tell s to write text \(appleScriptString($0))" } ?? ""
        let ghosttyTyping = typing.map {
            "\n                                input text \(appleScriptString($0)) to theTerm\n                                send key \"enter\" to theTerm"
        } ?? ""
        switch match.app {
        case .iTerm2:
            return """
            tell application "iTerm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if (tty of s) is \(id) then
                                tell t to select
                                tell s to select
                                tell w to select
                                activate\(iTermTyping)
                                return true
                            end if
                        end repeat
                    end repeat
                end repeat
                return false
            end tell
            """
        case .ghostty:
            // `activate window` brings that window to the front: the app's own `activate` brings back the window that
            // was last active instead, whichever holds the terminal. The loop's `w` and `t` are by position ("window 4"),
            // and bringing a window to the front reorders the windows, so they would name another one by the time the tab
            // is selected: `contents of` turns them into references by id first.
            return """
            tell application "Ghostty"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with term in terminals of t
                            if ((id of term) as text) is \(id) then
                                set theWindow to contents of w
                                set theTab to contents of t
                                set theTerm to contents of term
                                activate window theWindow
                                select tab theTab
                                focus theTerm\(ghosttyTyping)
                                return true
                            end if
                        end repeat
                    end repeat
                end repeat
                return false
            end tell
            """
        }
    }

    /// A click from a non-activating panel can leave it holding the keyboard: give up the key window. Ghostty is not
    /// activated from here: activating the app brings back its last active window, not the one the script raised.
    @MainActor
    private static func releaseKeyWindow() {
        NSApp.keyWindow?.resignKey()
    }

    // MARK: AppleScript

    private enum Outcome {
        case value(String)
        case flag(Bool)
        case denied
        case failed
    }

    /// -1743 and -1744: the Automation permission is denied or would need asking. -600 says the terminal is not
    /// running: if it quit meanwhile it was simply not found, but while it still runs it is how a denied permission
    /// sometimes shows. Other errors (a window closing mid-script, a terminal without scripting) mean not found.
    private static func run(_ source: String, in app: TerminalApp) -> Outcome {
        guard let script = NSAppleScript(source: source) else { return .failed }
        var error: NSDictionary?
        let descriptor = script.executeAndReturnError(&error)
        if let error {
            log.notice("applescript error \(error[NSAppleScript.errorNumber] as? Int ?? 0) \(error[NSAppleScript.errorMessage] as? String ?? "", privacy: .public)")
            switch error[NSAppleScript.errorNumber] as? Int ?? 0 {
            case -1743, -1744: return .denied
            case -600: return isRunning(app) ? .denied : .failed
            default: return .failed
            }
        }
        switch descriptor.descriptorType {
        case typeTrue: return .flag(true)
        case typeFalse: return .flag(false)
        case typeBoolean: return .flag(descriptor.booleanValue)
        default: return .value(descriptor.stringValue ?? "")
        }
    }
}
