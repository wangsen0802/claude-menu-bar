# Claude Menu Bar 实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建一个 macOS 菜单栏 App，实时监控多个 Claude Code 会话状态，支持 App 内授权操作。

**Architecture:** SwiftUI 菜单栏 App（MenuBarExtra），通过文件系统（`~/.claude-menu-bar/sessions/{pid}.json`）与 Claude Code hooks 通信。App 使用 DispatchSource 监听目录变化，Accessibility API 定位终端窗口，CGEvent 模拟按键完成远程授权。

**Tech Stack:** Swift 6.2 / SwiftUI / SPM（无 Xcode）/ DispatchSource / CGEvent / Accessibility API

**重要前提:** 系统未安装 Xcode，仅使用 Swift Package Manager 构建。所有构建通过 `swift build`，运行通过 `swift run`。

---

## 文件结构

```
claude-menu-bar/
├── Package.swift                          # SPM 配置
├── Sources/
│   └── ClaudeMenuBar/
│       ├── App.swift                      # @main 入口，MenuBarExtra
│       ├── Models/
│       │   └── Session.swift              # Session 数据模型 (Codable)
│       ├── Services/
│       │   ├── SessionMonitor.swift        # 文件系统目录监听 (DispatchSource)
│       │   ├── SessionStore.swift          # @Observable 会话管理
│       │   ├── WindowManager.swift         # 窗口定位 + 激活
│       │   └── KeyboardSimulator.swift     # CGEvent 按键模拟
│       └── Views/
│           └── MenuBarView.swift           # 菜单栏下拉 UI
├── Tests/
│   └── ClaudeMenuBarTests/
│       ├── SessionTests.swift             # 数据模型测试
│       ├── SessionMonitorTests.swift      # 文件监听测试
│       └── SessionStoreTests.swift        # 会话管理测试
├── hooks/
│   └── claude-hook.sh                    # Claude Code hook 脚本
└── docs/
    └── requirements.md                    # 需求文档
```

---

## Phase 1: 基础骨架 (M1)

### Task 1: SPM 项目初始化

**Files:**
- Create: `Package.swift`
- Create: `Sources/ClaudeMenuBar/App.swift`
- Create: `Tests/ClaudeMenuBarTests/SessionTests.swift`（占位）

- [ ] **Step 1: 初始化 SPM 项目**

```bash
cd /Users/wangsen/person_project/claude-menu-bar
mkdir -p Sources/ClaudeMenuBar/Models
mkdir -p Sources/ClaudeMenuBar/Services
mkdir -p Sources/ClaudeMenuBar/Views
mkdir -p Tests/ClaudeMenuBarTests
mkdir -p hooks
```

- [ ] **Step 2: 创建 Package.swift**

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudeMenuBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ClaudeMenuBar",
            path: "Sources/ClaudeMenuBar"
        ),
        .testTarget(
            name: "ClaudeMenuBarTests",
            dependencies: ["ClaudeMenuBar"],
            path: "Tests/ClaudeMenuBarTests"
        )
    ]
)
```

- [ ] **Step 3: 创建最小 App 入口**

```swift
// Sources/ClaudeMenuBar/App.swift
import SwiftUI

@main
struct ClaudeMenuBarApp: App {
    init() {
        // 隐藏 Dock 图标，仅显示菜单栏
        NSApp.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("Claude Menu Bar", systemImage: "circle.fill") {
            Text("Claude Menu Bar")
                .padding()
        }
        .menuBarExtraStyle(.window)
    }
}
```

- [ ] **Step 4: 验证构建**

Run: `swift build`
Expected: 编译成功，无错误

- [ ] **Step 5: 验证运行**

Run: `swift run`（在另一个终端启动，菜单栏应出现绿色圆点图标）
Expected: 菜单栏出现 "circle.fill" 图标，点击弹出窗口显示 "Claude Menu Bar"

- [ ] **Step 6: 提交**

```bash
git init
git add Package.swift Sources/ Tests/ hooks/
git commit -m "feat: init SPM project with SwiftUI MenuBarExtra skeleton"
```

---

### Task 2: Session 数据模型

**Files:**
- Create: `Sources/ClaudeMenuBar/Models/Session.swift`
- Create: `Tests/ClaudeMenuBarTests/SessionTests.swift`

- [ ] **Step 1: 编写 Session 模型测试**

```swift
// Tests/ClaudeMenuBarTests/SessionTests.swift
import Testing
import Foundation
@testable import ClaudeMenuBar

@Suite("Session Model")
struct SessionTests {

    @Test("Decode full session JSON")
    func decodeFullSession() throws {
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

        #expect(session.pid == 12345)
        #expect(session.tty == "/dev/ttys001")
        #expect(session.status == .waiting)
        #expect(session.tool == "Bash")
        #expect(session.detail == "npm run build")
    }

    @Test("Decode minimal session JSON (missing optional fields)")
    func decodeMinimalSession() throws {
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

        #expect(session.pid == 99999)
        #expect(session.status == .working)
        #expect(session.tool == nil)
        #expect(session.detail == nil)
    }

    @Test("Encode session to JSON")
    func encodeSession() throws {
        let session = Session(
            pid: 12345,
            tty: "/dev/ttys001",
            status: .idle,
            updatedAt: Date()
        )
        let data = try JSONEncoder().encode(session)
        let decoded = try JSONDecoder().decode(Session.self, from: data)

        #expect(decoded.pid == session.pid)
        #expect(decoded.tty == session.tty)
        #expect(decoded.status == session.status)
    }

    @Test("Session equality based on PID")
    func sessionEquality() {
        let s1 = Session(pid: 100, tty: "/dev/ttys001", status: .idle, updatedAt: Date())
        let s2 = Session(pid: 100, tty: "/dev/ttys002", status: .working, updatedAt: Date())
        let s3 = Session(pid: 200, tty: "/dev/ttys001", status: .idle, updatedAt: Date())

        #expect(s1.id == s2.id)
        #expect(s1.id != s3.id)
    }

    @Test("Aggregate status from multiple sessions")
    func aggregateStatus() {
        let sessions = [
            Session(pid: 1, tty: "", status: .working, updatedAt: Date()),
            Session(pid: 2, tty: "", status: .idle, updatedAt: Date()),
        ]
        #expect(SessionStatus.aggregate(sessions.map(\.status)) == .working)

        let waitingSessions = [
            Session(pid: 1, tty: "", status: .waiting, updatedAt: Date()),
            Session(pid: 2, tty: "", status: .working, updatedAt: Date()),
        ]
        #expect(SessionStatus.aggregate(waitingSessions.map(\.status)) == .waiting)

        let empty: [SessionStatus] = []
        #expect(SessionStatus.aggregate(empty) == .idle)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter SessionTests`
Expected: 编译失败（Session 类型不存在）

- [ ] **Step 3: 实现 Session 模型**

```swift
// Sources/ClaudeMenuBar/Models/Session.swift
import Foundation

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
}

/// 代表一个 Claude Code 会话
struct Session: Codable, Identifiable, Hashable {
    /// 使用 PID 作为唯一标识
    var id: Int32 { pid }

    let pid: Int32
    let tty: String
    var status: SessionStatus
    var tool: String?
    var detail: String?
    let updatedAt: Date

    /// 图标名称（SF Symbol）
    var iconName: String {
        switch status {
        case .working: "circle.fill"
        case .waiting: "exclamationmark.circle.fill"
        case .idle: "circle"
        case .error: "xmark.circle.fill"
        }
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter SessionTests`
Expected: 所有 5 个测试通过

- [ ] **Step 5: 提交**

```bash
git add Sources/ClaudeMenuBar/Models/Session.swift Tests/ClaudeMenuBarTests/SessionTests.swift
git commit -m "feat: add Session data model with Codable and aggregate status"
```

---

### Task 3: Hook 脚本

**Files:**
- Create: `hooks/claude-hook.sh`

- [ ] **Step 1: 编写 Hook 脚本**

Claude Code hooks 通过 stdin 传递 JSON。脚本负责提取关键信息并写入 session 文件。

```bash
#!/bin/bash
# hooks/claude-hook.sh
#
# Claude Code 菜单栏集成 Hook 脚本
# 在 Claude Code settings.json 的 hooks 中配置此脚本
#
# 使用方式：
#   事件通过 $CLAUDE_EVENT 环境变量区分
#   数据通过 stdin JSON 传入

set -euo pipefail

# 从环境变量或脚本名推断事件类型
EVENT="${CLAUDE_EVENT:-$(basename "$0" .sh)}"
SESSION_DIR="$HOME/.claude-menu-bar/sessions"
mkdir -p "$SESSION_DIR"

# 读取 stdin
INPUT=$(cat || true)

# 提取 PID (hook 是 Claude Code 的子进程，PPID 就是 Claude Code PID)
PID="${PPID:-$$}"
TTY=$(tty 2>/dev/null | sed 's/.*\///' || echo "unknown")
TIMESTAMP=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# 提取工具信息（从 stdin JSON）
TOOL=$(echo "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null || echo "")
DETAIL=""

if [ -n "$TOOL" ]; then
    # 尝试提取命令或文件路径
    DETAIL=$(echo "$INPUT" | jq -r '
        .tool_input.command //
        .tool_input.file_path //
        .tool_input.content //
        empty
    ' 2>/dev/null || echo "")
fi

# 根据事件类型设置状态
case "$EVENT" in
    "pre-tool-use"|"PreToolUse")
        STATUS="waiting"
        ;;
    "post-tool-use"|"PostToolUse")
        STATUS="working"
        ;;
    "stop"|"Stop")
        STATUS="waiting"
        ;;
    "notification"|"Notification")
        STATUS="working"
        ;;
    *)
        STATUS="working"
        ;;
esac

# 写入 session 文件
jq -n \
    --argjson pid "$PID" \
    --arg tty "$TTY" \
    --arg status "$STATUS" \
    --arg tool "$TOOL" \
    --arg detail "$DETAIL" \
    --arg updatedAt "$TIMESTAMP" \
    '{
        pid: $pid,
        tty: $tty,
        status: $status,
        tool: ($tool // null),
        detail: ($detail // null),
        updatedAt: $updatedAt
    }' > "$SESSION_DIR/${PID}.json"

# 如果是退出/清理事件，删除 session 文件
if [ "$EVENT" = "cleanup" ] || [ "$EVENT" = "exit" ]; then
    rm -f "$SESSION_DIR/${PID}.json"
fi
```

- [ ] **Step 2: 设置执行权限**

Run: `chmod +x hooks/claude-hook.sh`
Expected: 无输出

- [ ] **Step 3: 手动测试 Hook 脚本**

```bash
# 模拟 PreToolUse 事件
mkdir -p ~/.claude-menu-bar/sessions
echo '{"tool_name":"Bash","tool_input":{"command":"npm run build"}}' \
    | CLAUDE_EVENT=PreToolUse ./hooks/claude-hook.sh

# 验证输出文件
cat ~/.claude-menu-bar/sessions/*.json | jq .
```

Expected: 生成 JSON 文件，包含 pid、tty、status="waiting"、tool="Bash"、detail="npm run build"

- [ ] **Step 4: 创建 settings.json 配置片段**

创建 `hooks/README-config.md`，说明如何在 Claude Code settings.json 中配置 hooks：

```json
{
  "hooks": {
    "PreToolUse": [{
      "hooks": [{
        "type": "command",
        "command": "CLAUDE_EVENT=PreToolUse /absolute/path/to/claude-menu-bar/hooks/claude-hook.sh"
      }]
    }],
    "PostToolUse": [{
      "hooks": [{
        "type": "command",
        "command": "CLAUDE_EVENT=PostToolUse /absolute/path/to/claude-menu-bar/hooks/claude-hook.sh"
      }]
    }],
    "Stop": [{
      "hooks": [{
        "type": "command",
        "command": "CLAUDE_EVENT=Stop /absolute/path/to/claude-menu-bar/hooks/claude-hook.sh"
      }]
    }],
    "Notification": [{
      "hooks": [{
        "type": "command",
        "command": "CLAUDE_EVENT=Notification /absolute/path/to/claude-menu-bar/hooks/claude-hook.sh"
      }]
    }]
  }
}
```

- [ ] **Step 5: 提交**

```bash
git add hooks/
git commit -m "feat: add Claude Code hook script with stdin JSON parsing"
```

---

### Task 4: 文件系统 Session 监听器

**Files:**
- Create: `Sources/ClaudeMenuBar/Services/SessionMonitor.swift`
- Create: `Tests/ClaudeMenuBarTests/SessionMonitorTests.swift`

- [ ] **Step 1: 编写监听器测试**

```swift
// Tests/ClaudeMenuBarTests/SessionMonitorTests.swift
import Testing
import Foundation
@testable import ClaudeMenuBar

@Suite("Session Monitor")
struct SessionMonitorTests {

    /// 使用临时目录测试文件监听
    @Test("Detect new session file creation")
    func detectNewFile() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let monitor = SessionMonitor(sessionsDirectory: tempDir.path)
        let sessions = try await monitor.readAllSessions()

        #expect(sessions.isEmpty)

        // 写入一个 session 文件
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

        let updated = try await monitor.readAllSessions()
        #expect(updated.count == 1)
        #expect(updated.first?.pid == 12345)
        #expect(updated.first?.status == .working)
    }

    @Test("Ignore non-JSON files")
    func ignoreNonJSON() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 写入非 JSON 文件
        let badFile = tempDir.appendingPathComponent("readme.txt")
        try "not json".write(to: badFile, atomically: true, encoding: .utf8)

        let monitor = SessionMonitor(sessionsDirectory: tempDir.path)
        let sessions = try await monitor.readAllSessions()
        #expect(sessions.isEmpty)
    }

    @Test("Handle missing sessions directory")
    func handleMissingDirectory() async throws {
        let monitor = SessionMonitor(sessionsDirectory: "/tmp/nonexistent-dir-\(UUID().uuidString)")
        let sessions = try await monitor.readAllSessions()
        #expect(sessions.isEmpty)
    }

    @Test("Filter stale sessions by PID liveness")
    func filterStaleSessions() async throws {
        // PID 1 (launchd) 存活，PID 999999999 不存在
        let sessions = [
            Session(pid: 1, tty: "", status: .idle, updatedAt: Date()),
            Session(pid: 999999999, tty: "", status: .idle, updatedAt: Date()),
        ]
        let alive = sessions.filter { SessionMonitor.isProcessAlive(pid: $0.pid) }
        #expect(alive.count == 1)
        #expect(alive.first?.pid == 1)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter SessionMonitorTests`
Expected: 编译失败（SessionMonitor 不存在）

- [ ] **Step 3: 实现 SessionMonitor**

```swift
// Sources/ClaudeMenuBar/Services/SessionMonitor.swift
import Foundation

/// 监听 ~/.claude-menu-bar/sessions/ 目录，读取 session 文件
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

    /// 读取目录中所有 session 文件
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

    /// 检查进程是否存活
    static func isProcessAlive(pid: Int32) -> Bool {
        kill(pid, 0) == 0
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter SessionMonitorTests`
Expected: 所有 4 个测试通过

- [ ] **Step 5: 提交**

```bash
git add Sources/ClaudeMenuBar/Services/SessionMonitor.swift Tests/ClaudeMenuBarTests/SessionMonitorTests.swift
git commit -m "feat: add SessionMonitor to read session files from directory"
```

---

### Task 5: Session Store（状态管理）

**Files:**
- Create: `Sources/ClaudeMenuBar/Services/SessionStore.swift`
- Create: `Tests/ClaudeMenuBarTests/SessionStoreTests.swift`

- [ ] **Step 1: 编写 Store 测试**

```swift
// Tests/ClaudeMenuBarTests/SessionStoreTests.swift
import Testing
import Foundation
@testable import ClaudeMenuBar

@Suite("Session Store")
struct SessionStoreTests {

    @Test("Initial state has no sessions")
    func initialState() {
        let tempDir = "/tmp/claude-store-test-\(UUID().uuidString)"
        let store = SessionStore(sessionsDirectory: tempDir)
        #expect(store.sessions.isEmpty)
        #expect(store.aggregateStatus == .idle)
    }

    @Test("Refresh loads sessions from directory")
    func refreshLoads() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let json = """
        {"pid":42,"tty":"/dev/ttys001","status":"working","updatedAt":"2026-05-23T14:30:00Z"}
        """
        try json.write(to: tempDir.appendingPathComponent("42.json"), atomically: true, encoding: .utf8)

        let store = SessionStore(sessionsDirectory: tempDir.path)
        try await store.refresh()

        #expect(store.sessions.count == 1)
        #expect(store.sessions.first?.pid == 42)
        #expect(store.aggregateStatus == .working)
    }

    @Test("Remove stale sessions on refresh")
    func removeStale() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("claude-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // PID 1 存活，999999999 不存在
        let json1 = """
        {"pid":1,"tty":"","status":"idle","updatedAt":"2026-05-23T14:30:00Z"}
        """
        let json2 = """
        {"pid":999999999,"tty":"","status":"idle","updatedAt":"2026-05-23T14:30:00Z"}
        """
        try json1.write(to: tempDir.appendingPathComponent("1.json"), atomically: true, encoding: .utf8)
        try json2.write(to: tempDir.appendingPathComponent("999999999.json"), atomically: true, encoding: .utf8)

        let store = SessionStore(sessionsDirectory: tempDir.path)
        try await store.refresh()

        #expect(store.sessions.count == 1)
        #expect(store.sessions.first?.pid == 1)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter SessionStoreTests`

- [ ] **Step 3: 实现 SessionStore**

```swift
// Sources/ClaudeMenuBar/Services/SessionStore.swift
import Foundation
import Observation

/// 管理所有 Claude Code 会话的状态
@Observable
final class SessionStore {
    /// 当前活跃会话列表
    private(set) var sessions: [Session] = []

    /// 综合状态
    var aggregateStatus: SessionStatus {
        SessionStatus.aggregate(sessions.map(\.status))
    }

    /// 等待授权的会话
    var waitingSessions: [Session] {
        sessions.filter { $0.status == .waiting }
    }

    /// 是否有待授权会话
    var hasWaitingSessions: Bool {
        sessions.contains { $0.status == .waiting }
    }

    private let monitor: SessionMonitor

    init(sessionsDirectory: String? = nil) {
        self.monitor = SessionMonitor(sessionsDirectory: sessionsDirectory)
    }

    /// 刷新会话列表：重新读取文件 + 清理已死进程
    func refresh() async throws {
        var all = try monitor.readAllSessions()
        all.removeAll { session in
            !SessionMonitor.isProcessAlive(pid: session.pid)
        }
        self.sessions = all
    }

    /// 根据 PID 查找会话
    func session(for pid: Int32) -> Session? {
        sessions.first { $0.pid == pid }
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter SessionStoreTests`
Expected: 所有 3 个测试通过

- [ ] **Step 5: 提交**

```bash
git add Sources/ClaudeMenuBar/Services/SessionStore.swift Tests/ClaudeMenuBarTests/SessionStoreTests.swift
git commit -m "feat: add SessionStore with refresh and stale session cleanup"
```

---

### Task 6: 菜单栏 UI（基础版）

**Files:**
- Modify: `Sources/ClaudeMenuBar/App.swift`
- Create: `Sources/ClaudeMenuBar/Views/MenuBarView.swift`

- [ ] **Step 1: 创建 MenuBarView**

```swift
// Sources/ClaudeMenuBar/Views/MenuBarView.swift
import SwiftUI

struct MenuBarView: View {
    let store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 标题
            HStack {
                Image(systemName: "terminal.fill")
                Text("Claude Code Sessions")
                    .font(.headline)
            }

            Divider()

            if store.sessions.isEmpty {
                Text("No active sessions")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                // 会话列表
                ForEach(store.sessions) { session in
                    SessionRowView(session: session)
                }
            }

            Divider()

            // 底部操作
            HStack {
                Button("Refresh") {
                    Task { try? await store.refresh() }
                }
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(12)
        .frame(minWidth: 280)
    }
}

struct SessionRowView: View {
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            // 状态图标
            Image(systemName: session.status.iconName)
                .foregroundStyle(session.status.iconColor)
                .font(.title3)

            // 会话信息
            VStack(alignment: .leading, spacing: 2) {
                Text("PID: \(session.pid)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let tool = session.tool {
                    Text(tool)
                        .font(.caption)
                        .fontWeight(.medium)
                }

                if let detail = session.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()
        }
        .padding(.vertical, 2)
    }
}
```

- [ ] **Step 2: 为 SessionStatus 添加 iconColor**

在 `Session.swift` 的 `SessionStatus` enum 中添加：

```swift
/// 图标颜色
var iconColor: Color {
    switch self {
    case .working: .green
    case .waiting: .yellow
    case .idle: .gray
    case .error: .red
    }
}
```

- [ ] **Step 3: 更新 App.swift 集成 SessionStore**

```swift
// Sources/ClaudeMenuBar/App.swift
import SwiftUI

@main
struct ClaudeMenuBarApp: App {
    let store = SessionStore()

    init() {
        NSApp.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("Claude Menu Bar", systemImage: store.aggregateStatus.iconName) {
            MenuBarView(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}
```

- [ ] **Step 4: 添加定时刷新**

在 `App.swift` 中添加 `.onAppear` 自动刷新，用 Timer 每 2 秒刷新：

```swift
// Sources/ClaudeMenuBar/App.swift
import SwiftUI

@main
struct ClaudeMenuBarApp: App {
    let store = SessionStore()
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    init() {
        NSApp.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("Claude Menu Bar", systemImage: store.aggregateStatus.iconName) {
            MenuBarView(store: store)
                .onAppear {
            Task { try? await store.refresh() }
        }
        }
        .menuBarExtraStyle(.window)
    }
}
```

> 注意：SwiftUI MenuBarExtra 的 .onAppear 和 Timer 需要配合使用。这里先用 2 秒轮询作为简化方案，后续可优化为 DispatchSource 事件驱动。

- [ ] **Step 5: 验证构建和运行**

Run: `swift build`
Expected: 编译成功

- [ ] **Step 6: 手动测试**

1. 运行 `swift run`
2. 创建测试 session 文件：
```bash
mkdir -p ~/.claude-menu-bar/sessions
echo '{"pid":'$PPID',"tty":"'$(tty)'","status":"working","updatedAt":"'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}' > ~/.claude-menu-bar/sessions/$PPID.json
```
3. 点击菜单栏图标，验证会话显示
4. 删除测试文件，验证消失

- [ ] **Step 7: 提交**

```bash
git add Sources/ClaudeMenuBar/ Sources/ClaudeMenuBar/Views/
git commit -m "feat: add MenuBarView with session list and auto-refresh"
```

---

## Phase 2: 多会话 + 跳转 (M2)

### Task 7: DispatchSource 实时目录监听

**Files:**
- Modify: `Sources/ClaudeMenuBar/Services/SessionMonitor.swift`
- Modify: `Tests/ClaudeMenuBarTests/SessionMonitorTests.swift`

- [ ] **Step 1: 为 SessionMonitor 添加实时监听能力**

在 `SessionMonitor.swift` 中添加：

```swift
// 在 SessionMonitor 类中添加

/// 目录变化回调
var onSessionsChanged: (() -> Void)?

/// 文件描述符（用于 DispatchSource）
private var dirFd: Int32 = -1
private var source: DispatchSourceFileSystemObject?

/// 开始监听目录变化
func startMonitoring() {
    let dirPath = sessionsDirectory

    // 确保目录存在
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

/// 停止监听
func stopMonitoring() {
    source?.cancel()
    source = nil
}
```

- [ ] **Step 2: 更新 App.swift 使用事件驱动刷新**

替换 Timer 方案为 DispatchSource 事件驱动：

```swift
// Sources/ClaudeMenuBar/App.swift
import SwiftUI

@main
struct ClaudeMenuBarApp: App {
    let store = SessionStore()

    init() {
        NSApp.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("Claude Menu Bar", systemImage: store.aggregateStatus.iconName) {
            MenuBarView(store: store)
                .task {
                    // 初始加载
                    try? await store.refresh()
                    // 启动文件监听
                    store.startMonitoring()
                }
        }
        .menuBarExtraStyle(.window)
    }
}
```

在 `SessionStore` 中添加 `startMonitoring()`：

```swift
// SessionStore 中添加
func startMonitoring() {
    monitor.onSessionsChanged = { [weak self] in
        Task { [weak self] in
            try? await self?.refresh()
        }
    }
    monitor.startMonitoring()
}
```

- [ ] **Step 3: 构建验证**

Run: `swift build`
Expected: 编译成功

- [ ] **Step 4: 手动测试实时监听**

1. 运行 `swift run`
2. 在另一个终端创建/修改/删除 session 文件
3. 验证菜单栏实时更新（无需手动点击 Refresh）

- [ ] **Step 5: 提交**

```bash
git add Sources/
git commit -m "feat: add DispatchSource real-time directory monitoring"
```

---

### Task 8: 窗口定位与激活

**Files:**
- Create: `Sources/ClaudeMenuBar/Services/WindowManager.swift`

- [ ] **Step 1: 实现 WindowManager**

```swift
// Sources/ClaudeMenuBar/Services/WindowManager.swift
import Cocoa
import ApplicationServices

/// 定位并激活终端窗口
enum WindowManager {

    /// 通过进程链找到 Claude Code 所属的终端应用并激活
    /// Claude Code 进程 → shell → Ghostty/终端
    static func activateTerminal(for claudePID: Int32) -> Bool {
        // 1. 找到终端进程（沿进程树向上查找）
        guard let terminalPID = findTerminalProcess(for: claudePID) else {
            return false
        }

        // 2. 激活该应用
        guard let app = NSRunningApplication(processIdentifier: terminalPID) else {
            return false
        }
        return app.activate()
    }

    /// 沿进程树向上查找终端进程
    private static func findTerminalProcess(for pid: Int32) -> pid_t? {
        var currentPID = pid
        let terminalBundleIDs: Set<String> = [
            "com.mitchellh.ghostty",
            "com.apple.Terminal",
            "com.googlecode.iterm2",
            "dev.kdrag0n.MacVinci",
        ]

        // 最多向上查找 10 层
        for _ in 0..<10 {
            if let bundleID = getBundleID(for: currentPID),
               terminalBundleIDs.contains(bundleID) {
                return currentPID
            }
            guard let parent = getParentPID(of: currentPID), parent > 1 else {
                return nil
            }
            currentPID = parent
        }
        return nil
    }

    /// 获取进程的 Bundle ID
    private static func getBundleID(for pid: Int32) -> String? {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }

    /// 获取父进程 PID
    private static func getParentPID(of pid: Int32) -> Int32? {
        let task = Process()
        task.launchPath = "/bin/ps"
        task.arguments = ["-o", "ppid=", "-p", "\(pid)"]

        let pipe = Pipe()
        task.standardOutput = pipe

        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return Int32(output ?? "")
        } catch {
            return nil
        }
    }
}
```

- [ ] **Step 2: 在 MenuBarView 中添加跳转按钮**

更新 `SessionRowView`：

```swift
struct SessionRowView: View {
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: session.status.iconName)
                .foregroundStyle(session.status.iconColor)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text("PID: \(session.pid)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let tool = session.tool {
                    Text(tool)
                        .font(.caption)
                        .fontWeight(.medium)
                }

                if let detail = session.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            // 跳转到终端按钮
            Button {
                WindowManager.activateTerminal(for: session.pid)
            } label: {
                Image(systemName: "arrow.up.right.square")
            }
            .buttonStyle(.borderless)
            .help("Jump to terminal")
        }
        .padding(.vertical, 2)
    }
}
```

- [ ] **Step 3: 构建验证**

Run: `swift build`

- [ ] **Step 4: 手动测试**

1. 启动一个 Claude Code 会话
2. 运行 `swift run`
3. 点击跳转按钮，验证 Ghostty 窗口被激活

- [ ] **Step 5: 提交**

```bash
git add Sources/ClaudeMenuBar/Services/WindowManager.swift Sources/ClaudeMenuBar/Views/MenuBarView.swift
git commit -m "feat: add WindowManager to locate and activate terminal windows"
```

---

## Phase 3: 远程授权 (M3)

### Task 9: CGEvent 按键模拟

**Files:**
- Create: `Sources/ClaudeMenuBar/Services/KeyboardSimulator.swift`

- [ ] **Step 1: 实现 KeyboardSimulator**

```swift
// Sources/ClaudeMenuBar/Services/KeyboardSimulator.swift
import Cocoa
import ApplicationServices

/// 通过 CGEvent 模拟键盘输入
/// 需要辅助功能权限 (Accessibility)
enum KeyboardSimulator {

    /// macOS virtual key codes
    private enum KeyCode: CGKeyCode {
        case y = 0x1D
        case n = 0x2D
        case `return` = 0x24
    }

    /// 发送 "y" + Enter（批准）
    static func sendApprove() {
        sendKey(.y)
        usleep(50000) // 50ms 延迟
        sendKey(.return)
    }

    /// 发送 "n" + Enter（拒绝）
    static func sendReject() {
        sendKey(.n)
        usleep(50000)
        sendKey(.return)
    }

    /// 检查辅助功能权限
    static func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    /// 请求辅助功能权限
    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Private

    private static func sendKey(_ key: KeyCode) {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }

        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: key.rawValue, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: key.rawValue, keyDown: false)

        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}
```

- [ ] **Step 2: 构建验证**

Run: `swift build`

- [ ] **Step 3: 手动测试辅助功能权限**

1. 运行 `swift run`
2. 系统应弹出辅助功能权限请求
3. 在系统设置中授予权限
4. 在文本编辑器中测试按键模拟（可选）

- [ ] **Step 4: 提交**

```bash
git add Sources/ClaudeMenuBar/Services/KeyboardSimulator.swift
git commit -m "feat: add KeyboardSimulator with CGEvent key simulation"
```

---

### Task 10: 授权 UI

**Files:**
- Modify: `Sources/ClaudeMenuBar/Views/MenuBarView.swift`

- [ ] **Step 1: 更新 SessionRowView 添加授权按钮**

```swift
struct SessionRowView: View {
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: session.status.iconName)
                .foregroundStyle(session.status.iconColor)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text("PID: \(session.pid)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let tool = session.tool {
                    Text(tool)
                        .font(.caption)
                        .fontWeight(.medium)
                }

                if let detail = session.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            // 等待授权时显示批准/拒绝按钮
            if session.status == .waiting && session.tool != nil {
                HStack(spacing: 4) {
                    Button {
                        authorize(approve: true, session: session)
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.borderless)
                    .help("Approve")

                    Button {
                        authorize(approve: false, session: session)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                    .help("Reject")
                }
            } else {
                // 非授权状态显示跳转按钮
                Button {
                    WindowManager.activateTerminal(for: session.pid)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.borderless)
                .help("Jump to terminal")
            }
        }
        .padding(.vertical, 2)
    }

    private func authorize(approve: Bool, session: Session) {
        // 1. 先激活终端窗口
        guard WindowManager.activateTerminal(for: session.pid) else { return }

        // 2. 短暂延迟确保窗口在前台
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            // 3. 发送按键
            if approve {
                KeyboardSimulator.sendApprove()
            } else {
                KeyboardSimulator.sendReject()
            }
        }
    }
}
```

- [ ] **Step 2: 在 MenuBarView 中添加辅助功能权限提示**

在 `MenuBarView` 的 `VStack` 最前面添加：

```swift
// 辅助功能权限提示
if !KeyboardSimulator.hasAccessibilityPermission() {
    VStack(alignment: .leading, spacing: 4) {
        Label("Accessibility permission required", systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .font(.caption)
        Button("Grant Permission") {
            KeyboardSimulator.requestAccessibilityPermission()
        }
        .font(.caption)
    }
    .padding(.bottom, 4)

    Divider()
}
```

- [ ] **Step 3: 构建验证**

Run: `swift build`

- [ ] **Step 4: 端到端测试**

1. 配置 Claude Code hooks（使用 Task 3 中的配置）
2. 启动 Claude Code 会话（需要授权的工具调用）
3. 运行 `swift run`
4. 菜单栏显示等待授权状态 + 工具详情
5. 点击批准按钮 → 终端窗口激活 → 自动发送 y + Enter
6. 验证 Claude Code 收到授权

- [ ] **Step 5: 提交**

```bash
git add Sources/ClaudeMenuBar/Views/MenuBarView.swift
git commit -m "feat: add authorization UI with approve/reject buttons"
```

---

## Phase 4: 打磨 (M4)

### Task 11: 状态图标动画（黄色闪烁）

**Files:**
- Modify: `Sources/ClaudeMenuBar/App.swift`

- [ ] **Step 1: 实现闪烁效果**

SwiftUI MenuBarExtra 不原生支持图标动画。使用定时切换 SF Symbol 实现闪烁：

```swift
// Sources/ClaudeMenuBar/App.swift
import SwiftUI

@main
struct ClaudeMenuBarApp: App {
    let store = SessionStore()
    @State private var blinkVisible = true
    @State private var blinkTimer: Timer?

    init() {
        NSApp.setActivationPolicy(.accessory)
    }

    /// 菜单栏图标名称
    var menuBarIconName: String {
        let status = store.aggregateStatus
        switch status {
        case .waiting:
            return blinkVisible ? "exclamationmark.circle.fill" : "circle"
        case .working:
            return "circle.fill"
        case .idle:
            return "circle"
        case .error:
            return "xmark.circle.fill"
        }
    }

    var body: some Scene {
        MenuBarExtra("Claude Menu Bar", systemImage: menuBarIconName) {
            MenuBarView(store: store)
                .task {
                    try? await store.refresh()
                    store.startMonitoring()
                    startBlinkTimer()
                }
        }
        .menuBarExtraStyle(.window)
    }

    private func startBlinkTimer() {
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { _ in
            if store.hasWaitingSessions {
                blinkVisible.toggle()
            } else {
                blinkVisible = true
            }
        }
    }
}
```

- [ ] **Step 2: 构建并验证**

Run: `swift build`

- [ ] **Step 3: 手动测试**

1. 运行 `swift run`
2. 创建 waiting 状态的 session 文件
3. 验证菜单栏图标闪烁
4. 清除 session，验证停止闪烁

- [ ] **Step 4: 提交**

```bash
git add Sources/ClaudeMenuBar/App.swift
git commit -m "feat: add blinking menu bar icon for waiting status"
```

---

### Task 12: 开机自启动

**Files:**
- Modify: `Sources/ClaudeMenuBar/Views/MenuBarView.swift`

- [ ] **Step 1: 添加自启动管理**

使用 `SMAppService`（macOS 13+）管理登录项：

```swift
// 在 MenuBarView 的底部 HStack 中添加
if #available(macOS 13.0, *) {
    Toggle("Launch at Login",
           isOn: Binding(
               get: { SMAppService.mainApp.status == .enabled },
               set: { _ in toggleAutoLaunch() }
           ))
    .toggleStyle(.checkbox)
    .font(.caption)
}
```

添加辅助方法（可在 SessionStore 或独立 helper 中）：

```swift
import ServiceManagement

private func toggleAutoLaunch() {
    if #available(macOS 13.0, *) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            print("Failed to toggle auto-launch: \(error)")
        }
    }
}
```

> 注意：SMAppService 需要应用打包为 .app bundle 才能正常工作。SPM 构建的裸二进制可能不支持。可改为使用 LaunchAgent plist 方案。

- [ ] **Step 2: 提交**

```bash
git add Sources/ClaudeMenuBar/Views/MenuBarView.swift
git commit -m "feat: add launch-at-login toggle using SMAppService"
```

---

### Task 13: 异常处理与清理

**Files:**
- Modify: `Sources/ClaudeMenuBar/Services/SessionStore.swift`
- Modify: `Sources/ClaudeMenuBar/Services/SessionMonitor.swift`

- [ ] **Step 1: 添加会话文件自动清理**

在 `SessionStore.refresh()` 中添加已死进程的 session 文件删除：

```swift
/// 清理已死进程的 session 文件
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
```

在 `refresh()` 方法中调用 `cleanupStaleFiles()`。

- [ ] **Step 2: 添加错误状态检测**

在 `SessionMonitor` 中添加会话超时检测：

```swift
/// 检查会话是否超时（10 分钟无更新视为 error）
static func isSessionStale(_ session: Session, threshold: TimeInterval = 600) -> Bool {
    Date().timeIntervalSince(session.updatedAt) > threshold
}
```

在 `SessionStore.refresh()` 中标记超时会话：

```swift
// 在 refresh() 中，清理后标记超时
for i in sessions.indices {
    if SessionMonitor.isSessionStale(sessions[i]) && sessions[i].status == .working {
        sessions[i] = Session(
            pid: sessions[i].pid,
            tty: sessions[i].tty,
            status: .error,
            tool: sessions[i].tool,
            detail: sessions[i].detail,
            updatedAt: sessions[i].updatedAt
        )
    }
}
```

- [ ] **Step 3: 运行所有测试**

Run: `swift test`
Expected: 所有测试通过

- [ ] **Step 4: 最终构建验证**

Run: `swift build && swift run`
Expected: 应用正常启动，菜单栏图标显示，可正常退出

- [ ] **Step 5: 提交**

```bash
git add Sources/
git commit -m "feat: add stale session cleanup and error detection"
```

---

## 自检清单

### 1. 需求覆盖

| 需求 | 任务 |
|------|------|
| F1 状态展示 | Task 6（图标）+ Task 11（闪烁） |
| F2 多会话管理 | Task 4-5（文件监听+Store）+ Task 7（实时监听） |
| F3 跳转终端 | Task 8（WindowManager） |
| F4 App 内授权 | Task 9（键盘模拟）+ Task 10（授权 UI） |
| F5 开机自启动 | Task 12 |
| 文件系统通信 | Task 3（Hook 脚本）+ Task 4（监听） |
| 辅助功能权限 | Task 9（权限检查）+ Task 10（权限提示） |

### 2. 占位符检查

无 TBD/TODO/占位符。所有步骤包含完整代码。

### 3. 类型一致性

- `Session` 全局使用 `Int32` 作为 PID
- `SessionStatus` 枚举值一致使用 `.working/.waiting/.idle/.error`
- `SessionMonitor` 的 `sessionsDirectory` 为 `String` 类型
- `SessionStore` 使用 `@Observable` 宏（Swift 6.2 Observation）
