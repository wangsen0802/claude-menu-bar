// Tests/ClaudeMenuBarTests/SessionTests.swift
import XCTest
import Foundation
@testable import ClaudeMenuBar

final class SessionTests: XCTestCase {

    // MARK: - Decode

    func testDecodeFullSession() throws {
        let json = """
        {
            "pid": 12345,
            "tty": "/dev/ttys001",
            "status": "waiting",
            "tool": "Bash",
            "detail": "npm run build",
            "updatedAt": "2026-05-23T14:30:00Z"
        }
        """
        let data = Data(json.utf8)
        let session = try JSONDecoder().decode(Session.self, from: data)

        XCTAssertEqual(session.pid, 12345)
        XCTAssertEqual(session.tty, "/dev/ttys001")
        XCTAssertEqual(session.status, .waiting)
        XCTAssertEqual(session.tool, "Bash")
        XCTAssertEqual(session.detail, "npm run build")
    }

    func testDecodeMinimalSession() throws {
        let json = """
        {
            "pid": 99999,
            "tty": "/dev/ttys002",
            "status": "working",
            "updatedAt": "2026-05-23T14:30:00Z"
        }
        """
        let data = Data(json.utf8)
        let session = try JSONDecoder().decode(Session.self, from: data)

        XCTAssertEqual(session.pid, 99999)
        XCTAssertEqual(session.status, .working)
        XCTAssertNil(session.tool)
        XCTAssertNil(session.detail)
    }

    // MARK: - Encode

    func testEncodeSession() throws {
        let session = Session(
            pid: 12345,
            tty: "/dev/ttys001",
            status: .idle,
            updatedAt: Date()
        )
        let data = try JSONEncoder().encode(session)
        let decoded = try JSONDecoder().decode(Session.self, from: data)

        XCTAssertEqual(decoded.pid, session.pid)
        XCTAssertEqual(decoded.tty, session.tty)
        XCTAssertEqual(decoded.status, session.status)
    }

    // MARK: - Identity

    func testSessionEqualityBasedOnPID() {
        let s1 = Session(pid: 100, tty: "/dev/ttys001", status: .idle, updatedAt: Date())
        let s2 = Session(pid: 100, tty: "/dev/ttys002", status: .working, updatedAt: Date())
        let s3 = Session(pid: 200, tty: "/dev/ttys001", status: .idle, updatedAt: Date())

        XCTAssertEqual(s1.id, s2.id)
        XCTAssertNotEqual(s1.id, s3.id)
    }

    func testSessionEqualityOperator() {
        let s1 = Session(pid: 100, tty: "/dev/ttys001", status: .idle, updatedAt: Date())
        let s2 = Session(pid: 100, tty: "/dev/ttys002", status: .working, updatedAt: Date().addingTimeInterval(100))
        XCTAssertEqual(s1, s2)
    }

    // MARK: - Aggregate Status

    func testAggregateStatusWorking() {
        let statuses: [SessionStatus] = [.working, .idle]
        XCTAssertEqual(SessionStatus.aggregate(statuses), .working)
    }

    func testAggregateStatusWaitingTakesPriority() {
        let statuses: [SessionStatus] = [.waiting, .working]
        XCTAssertEqual(SessionStatus.aggregate(statuses), .waiting)
    }

    func testAggregateStatusEmpty() {
        let statuses: [SessionStatus] = []
        XCTAssertEqual(SessionStatus.aggregate(statuses), .idle)
    }

    func testAggregateStatusError() {
        let statuses: [SessionStatus] = [.error, .working]
        XCTAssertEqual(SessionStatus.aggregate(statuses), .error)
    }

    func testAggregateStatusIdleOnly() {
        let statuses: [SessionStatus] = [.idle, .idle]
        XCTAssertEqual(SessionStatus.aggregate(statuses), .idle)
    }

    func testAggregateStatusWaitingTakesPriorityOverError() {
        let statuses: [SessionStatus] = [.waiting, .error]
        XCTAssertEqual(SessionStatus.aggregate(statuses), .waiting)
    }
}
