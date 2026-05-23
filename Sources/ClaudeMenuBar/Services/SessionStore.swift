// Sources/ClaudeMenuBar/Services/SessionStore.swift
import Foundation
import Observation

/// Manages all Claude Code session states
@Observable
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

    /// Refresh: re-read files + remove dead processes
    func refresh() throws {
        var all = try monitor.readAllSessions()
        all.removeAll { session in
            !SessionMonitor.isProcessAlive(pid: session.pid)
        }
        self.sessions = all
    }

    /// Find session by PID
    func session(for pid: Int32) -> Session? {
        sessions.first { $0.pid == pid }
    }

    /// Start monitoring the sessions directory for changes
    func startMonitoring() {
        monitor.onSessionsChanged = { [weak self] in
            try? self?.refresh()
        }
        monitor.startMonitoring()
    }
}
