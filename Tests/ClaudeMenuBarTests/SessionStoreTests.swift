// Tests/ClaudeMenuBarTests/SessionStoreTests.swift
import XCTest
import Foundation
@testable import ClaudeMenuBar

final class SessionStoreTests: XCTestCase {

    func testInitialState() {
        let tempDir = "/tmp/claude-store-test-\(UUID().uuidString)"
        let store = SessionStore(sessionsDirectory: tempDir)
        XCTAssertTrue(store.sessions.isEmpty)
        XCTAssertEqual(store.aggregateStatus, .idle)
    }

    func testRefreshLoadsSessions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let alivePID = ProcessInfo.processInfo.processIdentifier
        let json = """
        {"pid":\(alivePID),"tty":"/dev/ttys001","status":"working","updatedAt":"2026-05-23T14:30:00Z"}
        """
        try json.write(to: tempDir.appendingPathComponent("\(alivePID).json"), atomically: true, encoding: .utf8)

        let store = SessionStore(sessionsDirectory: tempDir.path)
        try store.refresh()

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.aggregateStatus, .working)
    }

    func testRemoveStaleSessions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Use current process PID (alive) and 999999999 (dead)
        let alivePID = ProcessInfo.processInfo.processIdentifier
        let json1 = """
        {"pid":\(alivePID),"tty":"","status":"idle","updatedAt":"2026-05-23T14:30:00Z"}
        """
        let json2 = """
        {"pid":999999999,"tty":"","status":"idle","updatedAt":"2026-05-23T14:30:00Z"}
        """
        try json1.write(to: tempDir.appendingPathComponent("\(alivePID).json"), atomically: true, encoding: .utf8)
        try json2.write(to: tempDir.appendingPathComponent("999999999.json"), atomically: true, encoding: .utf8)

        let store = SessionStore(sessionsDirectory: tempDir.path)
        try store.refresh()

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.sessions.first?.pid, Int32(alivePID))
    }
}
