// Sources/ClaudeMenuBar/Services/SessionStore.swift
import Foundation
import Observation

/// Manages all Claude Code session states
@MainActor @Observable
final class SessionStore {
    /// Active sessions
    private(set) var sessions: [Session] = []

    /// Aggregate status across all sessions
    var aggregateStatus: SessionStatus {
        SessionStatus.aggregate(sessions.map(\.status))
    }

    /// Sessions waiting for authorization
    var waitingSessions: [Session] {
        sessions.filter { $0.status == .waiting }
    }

    /// Whether any session is waiting
    var hasWaitingSessions: Bool {
        sessions.contains { $0.status == .waiting }
    }

    private let monitor: SessionMonitor

    init(sessionsDirectory: String? = nil) {
        self.monitor = SessionMonitor(sessionsDirectory: sessionsDirectory)
    }

    /// Clean up session files for dead processes
    func cleanupStaleFiles() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: monitor.sessionsDirectory) else { return }

        for file in files where file.hasSuffix(".json") {
            let pidStr = file.replacingOccurrences(of: ".json", with: "")
            guard let pid = Int32(pidStr) else { continue }

            if !SessionMonitor.isProcessAlive(pid: pid) {
                let path = "\(monitor.sessionsDirectory)/\(file)"
                try? fm.removeItem(atPath: path)
            }
        }
    }

    /// Refresh: cleanup stale files, re-read sessions, remove dead processes, mark stale sessions
    func refresh() throws {
        cleanupStaleFiles()

        var sessions = try monitor.readAllSessions()

        sessions.removeAll { session in
            !SessionMonitor.isProcessAlive(pid: session.pid)
        }

        for i in sessions.indices {
            if SessionMonitor.isSessionStale(sessions[i]) && sessions[i].status == .working {
                sessions[i] = Session(
                    pid: sessions[i].pid,
                    tty: sessions[i].tty,
                    status: .error,
                    tool: sessions[i].tool,
                    detail: sessions[i].detail,
                    cwd: sessions[i].cwd,
                    updatedAt: sessions[i].updatedAt
                )
            }
        }

        self.sessions = sessions
    }

    /// Async refresh — yields to SwiftUI run loop so @Observable changes are picked up
    @MainActor
    func refreshAsync() async {
        try? refresh()
    }

    /// Find session by PID
    func session(for pid: Int32) -> Session? {
        sessions.first { $0.pid == pid }
    }

    /// Start monitoring the sessions directory for changes
    func startMonitoring() {
        monitor.onSessionsChanged = { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                try? self.refresh()
            }
        }
        monitor.startMonitoring()
    }
}
