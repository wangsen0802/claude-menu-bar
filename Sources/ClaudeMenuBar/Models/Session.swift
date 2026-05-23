// Sources/ClaudeMenuBar/Models/Session.swift
import Foundation
import SwiftUI

/// Claude Code 会话状态
enum SessionStatus: String, Codable, CaseIterable {
    case working
    case waiting
    case idle
    case error

    /// 从多个会话状态中推导全局状态
    /// 优先级：waiting > error > working > idle
    static func aggregate(_ statuses: [SessionStatus]) -> SessionStatus {
        if statuses.isEmpty { return .idle }
        if statuses.contains(.waiting) { return .waiting }
        if statuses.contains(.error) { return .error }
        if statuses.contains(.working) { return .working }
        return .idle
    }

    /// 图标名称（SF Symbol）
    var iconName: String {
        switch self {
        case .working: "circle.fill"
        case .waiting: "exclamationmark.circle.fill"
        case .idle: "circle"
        case .error: "xmark.circle.fill"
        }
    }

    /// Icon color for status
    var iconColor: Color {
        switch self {
        case .working: .green
        case .waiting: .yellow
        case .idle: .gray
        case .error: .red
        }
    }

    /// 中文状态描述
    var displayText: String {
        switch self {
        case .working: "工作中"
        case .waiting: "等待授权"
        case .idle: "空闲"
        case .error: "异常"
        }
    }
}

/// 代表一个 Claude Code 会话
struct Session: Identifiable, Hashable {
    /// 使用 PID 作为唯一标识
    var id: Int32 { pid }

    /// 状态描述文本：中文状态 + PID
    var statusText: String {
        "\(status.displayText) · PID \(pid)"
    }

    let pid: Int32
    let tty: String
    var status: SessionStatus
    var tool: String?
    var detail: String?
    var cwd: String?
    let updatedAt: Date

    static func == (lhs: Session, rhs: Session) -> Bool {
        lhs.pid == rhs.pid
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(pid)
    }
}

// MARK: - Codable（支持 ISO 8601 日期字符串）

extension Session: Codable {
    private enum CodingKeys: String, CodingKey {
        case pid, tty, status, tool, detail, cwd, updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pid = try container.decode(Int32.self, forKey: .pid)
        tty = try container.decode(String.self, forKey: .tty)
        status = try container.decode(SessionStatus.self, forKey: .status)
        tool = try container.decodeIfPresent(String.self, forKey: .tool).nilIfEmpty
        detail = try container.decodeIfPresent(String.self, forKey: .detail).nilIfEmpty
        cwd = try container.decodeIfPresent(String.self, forKey: .cwd).nilIfEmpty

        // 兼容 ISO 8601 字符串和 Double（时间戳）
        if let dateString = try? container.decode(String.self, forKey: .updatedAt) {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: dateString) {
                updatedAt = date
            } else {
                formatter.formatOptions = [.withInternetDateTime]
                updatedAt = formatter.date(from: dateString)
                    ?? Date(timeIntervalSince1970: 0)
            }
        } else {
            updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pid, forKey: .pid)
        try container.encode(tty, forKey: .tty)
        try container.encode(status, forKey: .status)
        try container.encodeIfPresent(tool, forKey: .tool)
        try container.encodeIfPresent(detail, forKey: .detail)
        try container.encodeIfPresent(cwd, forKey: .cwd)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

// MARK: - Helper

extension Optional where Wrapped == String {
    var nilIfEmpty: String? {
        switch self {
        case .some(let s): s.isEmpty ? nil : s
        case .none: nil
        }
    }
}
