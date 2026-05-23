// Sources/ClaudeMenuBar/Services/SessionMonitor.swift
import Foundation

/// Monitors ~/.claude-menu-bar/sessions/ directory, reads session files
final class SessionMonitor {
    let sessionsDirectory: String

    init(sessionsDirectory: String? = nil) {
        if let sessionsDirectory {
            self.sessionsDirectory = sessionsDirectory
        } else {
            let homeDir = FileManager.default.homeDirectoryForCurrentUser.path
            self.sessionsDirectory = "\(homeDir)/.claude-menu-bar/sessions"
        }
    }

    /// Read all session files from the directory
    func readAllSessions() throws -> [Session] {
        let fm = FileManager.default

        guard let files = try? fm.contentsOfDirectory(atPath: sessionsDirectory) else {
            return []
        }

        return files.compactMap { filename -> Session? in
            guard filename.hasSuffix(".json") else { return nil }
            let filePath = "\(sessionsDirectory)/\(filename)"
            guard let data = fm.contents(atPath: filePath) else { return nil }
            return try? JSONDecoder().decode(Session.self, from: data)
        }
    }

    /// Check if a process is alive
    static func isProcessAlive(pid: Int32) -> Bool {
        kill(pid, 0) == 0
    }

    /// Check if a session hasn't been updated for too long (10 min default)
    static func isSessionStale(_ session: Session, threshold: TimeInterval = 600) -> Bool {
        Date().timeIntervalSince(session.updatedAt) > threshold
    }

    /// Callback when directory contents change
    var onSessionsChanged: (() -> Void)?

    /// File descriptor for DispatchSource
    private var dirFd: Int32 = -1
    private var source: DispatchSourceFileSystemObject?

    /// Start monitoring directory for changes
    func startMonitoring() {
        let dirPath = sessionsDirectory

        // Ensure directory exists
        try? FileManager.default.createDirectory(
            atPath: dirPath,
            withIntermediateDirectories: true
        )

        dirFd = open(dirPath, O_EVTONLY)
        guard dirFd >= 0 else { return }

        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: dirFd,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )

        source?.setEventHandler { [weak self] in
            self?.onSessionsChanged?()
        }

        source?.setCancelHandler { [weak self] in
            guard let self, self.dirFd >= 0 else { return }
            close(self.dirFd)
            self.dirFd = -1
        }

        source?.resume()
    }

    /// Stop monitoring
    func stopMonitoring() {
        source?.cancel()
        source = nil
    }
}
