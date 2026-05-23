// Tests/ClaudeMenuBarTests/SessionMonitorTests.swift
import XCTest
import Foundation
@testable import ClaudeMenuBar

final class SessionMonitorTests: XCTestCase {

    func testDetectNewFile() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let monitor = SessionMonitor(sessionsDirectory: tempDir.path)
        let sessions = try monitor.readAllSessions()
        XCTAssertTrue(sessions.isEmpty)

        // Write a session file
        let sessionJSON = """
        {
            "pid": 12345,
            "tty": "/dev/ttys001",
            "status": "working",
            "updatedAt": "2026-05-23T14:30:00Z"
        }
        """
        let fileURL = tempDir.appendingPathComponent("12345.json")
        try sessionJSON.write(to: fileURL, atomically: true, encoding: .utf8)

        let updated = try monitor.readAllSessions()
        XCTAssertEqual(updated.count, 1)
        XCTAssertEqual(updated.first?.pid, 12345)
        XCTAssertEqual(updated.first?.status, .working)
    }

    func testIgnoreNonJSONFiles() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let badFile = tempDir.appendingPathComponent("readme.txt")
        try "not json".write(to: badFile, atomically: true, encoding: .utf8)

        let monitor = SessionMonitor(sessionsDirectory: tempDir.path)
        let sessions = try monitor.readAllSessions()
        XCTAssertTrue(sessions.isEmpty)
    }

    func testHandleMissingDirectory() {
        let monitor = SessionMonitor(sessionsDirectory: "/tmp/nonexistent-dir-\(UUID().uuidString)")
        let sessions = try? monitor.readAllSessions()
        // Should not crash, return empty
        XCTAssertNotNil(sessions)
        XCTAssertEqual(sessions?.count, 0)
    }

    func testFilterStaleSessions() {
        // Current process is alive, PID 999999999 doesn't exist
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let sessions = [
            Session(pid: currentPID, tty: "", status: .idle, updatedAt: Date()),
            Session(pid: 999999999, tty: "", status: .idle, updatedAt: Date()),
        ]
        let alive = sessions.filter { SessionMonitor.isProcessAlive(pid: $0.pid) }
        XCTAssertEqual(alive.count, 1)
        XCTAssertEqual(alive.first?.pid, currentPID)
    }
}
