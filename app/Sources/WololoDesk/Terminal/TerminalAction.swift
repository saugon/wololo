import AppKit
import WololoKit

/// "Ir a la terminal", from the detail's header and the widget's rows: a live run's terminal comes to the front; when
/// it is not found, or the session is gone or over, a terminal opens in the run's directory and, unless the run
/// finished, `/wololo resume <id>` goes to the pasteboard. What happened that the person cannot see shows in a toast.
@MainActor
enum TerminalAction {
    /// The terminals a new window opens in, the first one installed.
    static let terminals: [(id: String, name: String)] = [
        (TerminalFocuser.iTermID, "iTerm2"),
        (TerminalFocuser.ghosttyID, "Ghostty"),
        ("com.apple.Terminal", "Terminal"),
    ]

    /// Runs whose terminal is being looked for, so a second click waits for the first instead of opening twice.
    private static var pending: Set<String> = []
    /// Terminals whose denied permission was already explained with an alert; afterwards a toast reminds it.
    private static var explained: Set<String> = []

    /// `origin` is where the person asked, for the toasts to show there.
    static func go(to run: Run, now: TimeInterval, state: AppState, origin: Toast.Origin = .window) {
        guard !pending.contains(run.id) else { return }
        pending.insert(run.id)
        let plan = TerminalPlan(run, now: now)
        Task { @MainActor in
            defer { pending.remove(run.id) }
            var notes: [String] = []
            var focused = false
            if plan.triesFocus {
                // An app can only hand the focus to another while it is active itself (the widget does not activate it).
                // Activating brings the app's main window to the front: from the widget, the windows step out first and
                // go back behind the others once the terminal has the focus, so only the terminal shows.
                let stepped = origin == .widget ? stepOutWindows() : []
                NSApp.activate()
                let result = await TerminalFocuser.focus(sessionID: run.owner.sessionID, cwd: run.owner.cwd, projectPath: run.project.path)
                for window in stepped { window.orderBack(nil) }
                switch result {
                case .found:
                    focused = true
                case .notFound:
                    break
                case .denied(let terminal):
                    if !explainDenied(terminal) { notes.append(permissionText(terminal)) }
                }
            }
            let steps = plan.steps(focused: focused)
            guard steps.contains(.open) else {
                state.showToast(notes, origin: origin)
                return
            }
            // The pasteboard and the toast come first: once the terminal opens it covers the window.
            let target = TerminalTarget(cwd: run.owner.cwd, projectPath: run.project.path)
            notes += target.notes
            if steps.contains(.copyResume), let command = plan.resumeCommand {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                notes.append("Copié \(command): pegalo en la terminal")
            }
            state.showToast(notes, holdsUntilActive: true, origin: origin)
            if let failure = await target.open() {
                state.showToast(notes + [failure], holdsUntilActive: true, origin: origin)
            }
        }
    }

    /// A review card's button: types `command` (`/wololo approve`, `/wololo review`) and Return in the run's session,
    /// brought to the front. Only in the pane of the session's own Claude Code process; when its terminal is found but
    /// the command cannot be typed there (a pane matched by its folder alone, a terminal that cannot type), it is
    /// focused and the command goes to the pasteboard. When no session is found, the run is resumed in a new terminal
    /// (`claude '/wololo resume <id>'`) and the command goes to the pasteboard, to paste once it resumed.
    static func send(_ command: String, to run: Run, now: TimeInterval, state: AppState, origin: Toast.Origin = .window) {
        guard !pending.contains(run.id) else { return }
        pending.insert(run.id)
        let plan = TerminalPlan(run, now: now)
        Task { @MainActor in
            defer { pending.remove(run.id) }
            var notes: [String] = []
            if plan.triesFocus {
                let stepped = origin == .widget ? stepOutWindows() : []
                NSApp.activate()
                let (result, typed) = await TerminalFocuser.focus(sessionID: run.owner.sessionID, cwd: run.owner.cwd,
                                                                 projectPath: run.project.path, typing: command)
                for window in stepped { window.orderBack(nil) }
                switch result {
                case .found:
                    if typed { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                    state.showToast(["Copié \(command): pegalo en la sesión del run"], holdsUntilActive: true, origin: origin)
                    return
                case .notFound:
                    break
                case .denied(let terminal):
                    if !explainDenied(terminal) { notes.append(permissionText(terminal)) }
                }
            }
            guard let resume = plan.resumeCommand else {
                state.showToast(notes + ["El run ya terminó: no hay sesión a la que mandarle \(command)"], origin: origin)
                return
            }
            state.showToast(notes, origin: origin)
            let target = TerminalTarget(cwd: run.owner.cwd, projectPath: run.project.path)
            RunLauncher.launch(command: resume, folder: target.directory.path, state: state, followUp: command)
        }
    }

    /// Where a new terminal window opens and with which terminal: the session's directory, or the project's, or
    /// home, in the first terminal installed. No AppleScript: the terminal opens the folder it is given.
    @MainActor
    struct TerminalTarget {
        let directory: TerminalDirectory
        let terminal: (url: URL, name: String)?
        let cwd: String

        init(cwd: String, projectPath: String) {
            self.cwd = cwd
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            directory = TerminalDirectory(cwd: cwd, projectPath: projectPath, home: home) { path in
                var isDirectory: ObjCBool = false
                return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
            }
            terminal = terminals.lazy.compactMap { terminal in
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: terminal.id).map { (url: $0, name: terminal.name) }
            }.first
        }

        /// What to tell the person before opening: the folder used instead of the session's, or no terminal at all.
        var notes: [String] {
            guard terminal != nil else { return ["No encontré iTerm2, Ghostty ni Terminal para abrir"] }
            switch directory {
            case .cwd: return []
            case .project(let path): return ["\(missing(cwd)): abrí \(tilde(path))"]
            case .home: return ["\(missing(cwd)): abrí tu carpeta personal"]
            }
        }

        /// Opens the window; returns what went wrong, if anything.
        func open() async -> String? {
            guard let terminal else { return nil }
            let url = URL(fileURLWithPath: directory.path, isDirectory: true)
            do {
                _ = try await NSWorkspace.shared.open([url], withApplicationAt: terminal.url, configuration: NSWorkspace.OpenConfiguration())
                return nil
            } catch {
                return "No pude abrir \(terminal.name): \(error.localizedDescription)"
            }
        }
    }

    /// The app's visible windows other than its panels (the widget, the toasts), taken off the screen for the moment
    /// the app is active only to hand the focus on.
    private static func stepOutWindows() -> [NSWindow] {
        let windows = NSApp.windows.filter { $0.isVisible && !($0 is NSPanel) }
        for window in windows { window.orderOut(nil) }
        return windows
    }

    private static func missing(_ cwd: String) -> String {
        cwd.isEmpty ? "El run no dice en qué carpeta corre" : "Ya no existe \(tilde(cwd))"
    }

    private static func tilde(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }

    static func permissionText(_ terminal: String) -> String {
        "Wololo necesita permiso de Automatización para \(terminal): Ajustes del Sistema › Privacidad y seguridad › Automatización"
    }

    /// The first time a terminal refuses, an alert explains it and offers the settings pane; returns false when it
    /// was already explained, for a toast to remind it instead.
    private static func explainDenied(_ terminal: String) -> Bool {
        guard !explained.contains(terminal) else { return false }
        explained.insert(terminal)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Wololo no puede traer \(terminal) al frente"
        alert.informativeText = """
        \(permissionText(terminal)), y activá \(terminal) debajo de Wololo.

        Mientras tanto se abre una terminal nueva en la carpeta del run.
        """
        alert.addButton(withTitle: "Abrir Ajustes")
        alert.addButton(withTitle: "Cerrar")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
        return true
    }
}
