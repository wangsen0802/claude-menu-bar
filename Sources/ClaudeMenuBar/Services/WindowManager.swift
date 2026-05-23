// Sources/ClaudeMenuBar/Services/WindowManager.swift
import Cocoa
@preconcurrency import ApplicationServices

/// Locate and activate terminal windows — tab targeting via process tree + Ghostty keyboard shortcuts
enum WindowManager {

    /// Activate the terminal tab that owns the Claude Code process
    static func activateTerminal(for claudePID: Int32) -> Bool {
        guard let terminalPID = findTerminalProcess(for: claudePID) else {
            return false
        }
        guard let app = NSRunningApplication(processIdentifier: terminalPID) else {
            return false
        }

        // Activate Ghostty first
        app.activate()
        app.unhide()

        // Calculate tab index from process tree
        let tabIndex = calculateTabIndex(claudePID: claudePID, ghosttyPID: terminalPID)

        // Send Cmd+N via osascript (Ghostty: Cmd+1..8 = goto_tab:1..8)
        if let tabIndex = tabIndex, tabIndex >= 1 {
            switchToTab(tabIndex)
        }

        return true
    }

    // MARK: - Tab switching via Ghostty keyboard shortcuts

    /// macOS virtual key codes for number keys 1-9
    private static let numberKeyCodes: [Int: Int] = [
        1: 18, 2: 19, 3: 20, 4: 21, 5: 22,
        6: 23, 7: 25, 8: 26, 9: 28,
    ]

    /// Activate Ghostty and send Cmd+N to switch tab, all in one osascript call
    private static func switchToTab(_ index: Int) {
        let targetIndex = min(index, 9)
        guard let keyCode = numberKeyCodes[targetIndex] else { return }

        // Use osascript: activate Ghostty, wait, then send Cmd+<N> by key code
        let script = """
        tell application "Ghostty" to activate
        delay 0.3
        tell application "System Events" to key code \(keyCode) using command down
        """
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", script]
        try? task.run()
    }

    // MARK: - Process tree → tab index

    /// Calculate 1-based tab index from process tree
    /// Ghostty creates one `login` child per tab, sorted by PID ≈ tab order
    private static func calculateTabIndex(claudePID: Int32, ghosttyPID: Int32) -> Int? {
        guard let loginPID = findAncestorLogin(claudePID: claudePID, ghosttyPID: ghosttyPID) else {
            return nil
        }
        let loginChildren = getLoginChildren(of: ghosttyPID).sorted()
        guard let index = loginChildren.firstIndex(of: loginPID) else {
            return nil
        }
        return index + 1 // 1-based for Ghostty's goto_tab
    }

    /// Walk up from Claude PID to find the process directly under Ghostty
    private static func findAncestorLogin(claudePID: Int32, ghosttyPID: Int32) -> Int32? {
        var currentPID = claudePID
        for _ in 0..<10 {
            guard let parent = getParentPid(of: currentPID), parent > 1 else { return nil }
            if parent == ghosttyPID {
                return currentPID
            }
            currentPID = parent
        }
        return nil
    }

    /// Get all direct child PIDs of Ghostty (one per tab)
    private static func getLoginChildren(of ghosttyPID: Int32) -> [Int32] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-eo", "pid=,ppid="]

        let pipe = Pipe()
        task.standardOutput = pipe

        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return [] }

            return output.split(separator: "\n").compactMap { line -> Int32? in
                let parts = line.split(whereSeparator: { $0.isWhitespace }).compactMap(String.init)
                guard parts.count >= 2,
                      let pid = Int32(parts[0]),
                      let ppid = Int32(parts[1]),
                      ppid == ghosttyPID else { return nil }
                return pid
            }
        } catch {
            return []
        }
    }

    // MARK: - Process tree traversal

    /// Walk up process tree to find terminal application
    private static func findTerminalProcess(for pid: Int32) -> pid_t? {
        var currentPID = pid
        let terminalBundleIDs: Set<String> = [
            "com.mitchellh.ghostty",
            "com.apple.Terminal",
            "com.googlecode.iterm2",
        ]

        for _ in 0..<10 {
            if let bundleID = getBundleID(for: currentPID),
               terminalBundleIDs.contains(bundleID) {
                return currentPID
            }
            guard let parent = getParentPid(of: currentPID), parent > 1 else {
                return nil
            }
            currentPID = parent
        }
        return nil
    }

    private static func getBundleID(for pid: Int32) -> String? {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }

    private static func getParentPid(of pid: Int32) -> Int32? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-o", "ppid=", "-p", "\(pid)"]

        let pipe = Pipe()
        task.standardOutput = pipe

        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Int32(output ?? "")
        } catch {
            return nil
        }
    }
}
