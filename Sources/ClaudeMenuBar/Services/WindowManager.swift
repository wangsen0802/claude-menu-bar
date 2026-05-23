// Sources/ClaudeMenuBar/Services/WindowManager.swift
import Cocoa

/// Locate and activate terminal windows
enum WindowManager {

    /// Activate the terminal that owns the Claude Code process
    /// Walks up the process tree: Claude Code -> shell -> Ghostty/Terminal
    static func activateTerminal(for claudePID: Int32) -> Bool {
        guard let terminalPID = findTerminalProcess(for: claudePID) else {
            return false
        }
        guard let app = NSRunningApplication(processIdentifier: terminalPID) else {
            return false
        }
        return app.activate()
    }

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
