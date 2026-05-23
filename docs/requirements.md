---
date: 2026-05-23
tags: [工具/claude-code, 开发/macos-app, 开发/swift]
source: conversation
status: draft
related: ""
---

# Claude Code Menu Bar - 需求文档

> macOS 菜单栏 App，实时显示多个 Claude Code 会话状态，支持 App 内授权操作。

## 背景

重度使用 Claude Code CLI 时，经常需要从终端切换到其他窗口。无法直观判断 Claude Code 当前是：
- 正在思考/写代码（不需要干预）
- 等待用户授权（需要立即处理）
- 已空闲

现有方案（系统通知）容易淹没在通知中心，需要一个**持续可见**的状态指示器。

## 目标用户

- macOS 系统的 Claude Code CLI 重度用户
- 同时开启多个 Claude Code 会话（多个终端窗口/Tab）
- 使用 Ghostty 终端

## 功能需求

### F1. 状态展示

菜单栏图标实时反映所有会话的综合状态：

| 状态 | 图标 | 触发条件 |
|------|------|---------|
| working | 🟢 绿色 | Claude Code 正在思考/执行 |
| waiting | 🟡 黄色闪烁 | Claude Code 等待用户授权 |
| idle | ⚪ 灰色 | Claude Code 空闲/无会话 |
| error | 🔴 红色 | 会话异常终止 |

下拉菜单显示每个会话的独立状态。

### F2. 多会话管理

- 同时跟踪 N 个 Claude Code 实例
- 每个实例按 PID 和 TTY 区分
- 会话启动时自动注册，退出时自动清理
- 下拉菜单列出所有活跃会话

### F3. 跳转到终端窗口

- 点击会话条目的"跳转"按钮，激活对应的 Ghostty 窗口
- 通过 PID + TTY 定位进程所属终端窗口
- 使用 macOS Accessibility API 激活窗口（不依赖 AppleScript）

### F4. App 内授权（核心功能）

Claude Code 等待用户输入时，在菜单栏 App 中直接操作：

1. 展示待授权的命令详情（工具类型 + 具体命令/文件路径）
2. 用户点击「批准」→ App 激活 Ghostty 窗口 → 发送 `y` + Enter
3. 用户点击「拒绝」→ App 激活 Ghostty 窗口 → 发送 `n` + Enter

**授权时必须展示命令详情，用户确认后才发送按键。**

### F5. 开机自启动（可选）

- 支持设置为登录时自动启动
- 通过 macOS Login Items 或 LaunchAgent 实现

## 技术方案

### 架构

```
Claude Code (N 个实例)          菜单栏 App (SwiftUI)
─────────────────────         ─────────────────────

Hooks 配置:
  Notification → 写文件          监听文件变化:
  Stop → 写文件        ────►      FSEvent / DispatchSource
  SubagentStop → 写文件          解析 JSON → 更新 UI
                               定位窗口 → Accessibility API
~/.claude-menu-bar/             发送按键 → CGEvent
└── sessions/
    ├── {pid}.json
    └── {pid}.json
```

### 通信方式：文件系统

每个 Claude Code 会话维护一个 JSON 文件：

- 路径：`~/.claude-menu-bar/sessions/{pid}.json`
- 写入方：Claude Code hooks（shell 脚本）
- 读取方：菜单栏 App（监听文件变化）

JSON 格式：

```json
{
  "pid": 12345,
  "tty": "/dev/ttys001",
  "status": "waiting",
  "tool": "Bash",
  "detail": "npm run build",
  "updatedAt": "2026-05-23T14:30:00Z"
}
```

字段说明：

| 字段 | 类型 | 说明 |
|------|------|------|
| pid | number | Claude Code 进程 ID |
| tty | string | 终端设备号，用于定位窗口 |
| status | string | `working` / `waiting` / `idle` |
| tool | string | 触发授权的工具名（Bash/Edit/Write 等） |
| detail | string | 命令内容或文件路径 |
| updatedAt | string | ISO 8601 时间戳 |

### Hook 配置

在 Claude Code 的 `settings.json` 中配置 hooks：

```json
{
  "hooks": {
    "Notification": [{
      "command": "cat > ~/.claude-menu-bar/sessions/$(echo $PPID).json << EOF\n{\"pid\":$PPID,\"tty\":\"$(tty)\",\"status\":\"working\",\"updatedAt\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"}\nEOF"
    }],
    "Stop": [{
      "command": "STATUS_FILE=~/.claude-menu-bar/sessions/$(echo $PPID).json && echo '{\"pid\":'$PPID',\"tty\":\"$(tty)\",\"status\":\"waiting\",\"updatedAt\":\"'$(date -u +%Y-%m-%dT%H:%M:%SZ)'\"}' > $STATUS_FILE"
    }]
  }
}
```

> 注：Hook 的具体命令需要根据 Claude Code 实际提供的 hook 参数调整，包括 stdin 传入的工具信息。

### 窗口定位方案

Ghostty 可能不支持 AppleScript，使用 macOS 底层 API：

1. **定位窗口**：通过 PID → `NSWorkspace` / Accessibility API 找到进程所属窗口
2. **激活窗口**：`NSRunningApplication.activate()` 将窗口带到前台
3. **发送按键**：`CGEvent` 模拟键盘事件，发送 `y` + Enter 或 `n` + Enter

### 系统权限需求

| 权限 | 用途 | 申请时机 |
|------|------|---------|
| 辅助功能 (Accessibility) | 发送模拟按键、定位窗口 | 首次运行时 |
| 通知 (Notification) | 可选，状态变化时发送通知 | 首次运行时 |

## 技术栈

| 组件 | 技术 | 说明 |
|------|------|------|
| App 框架 | SwiftUI | 菜单栏 App，无主窗口 |
| 语言 | Swift 6.2 | 系统 Swift 版本 |
| 文件监听 | DispatchSource | 监控 session 文件变化 |
| 窗口管理 | Accessibility API | 定位和激活 Ghostty 窗口 |
| 按键模拟 | CGEvent | 发送授权按键 |
| 构建 | Xcode | 开发和调试 |

## 项目结构

```
claude-menu-bar/
├── docs/
│   └── requirements.md        # 本文件
├── ClaudeMenuBar/             # Swift 源码
│   ├── ClaudeMenuBarApp.swift # App 入口
│   ├── StatusMonitor.swift    # 文件监听 + 状态解析
│   ├── SessionManager.swift   # 多会话管理
│   ├── WindowManager.swift    # 窗口定位 + 按键发送
│   ├── MenuBarController.swift # 菜单栏 UI 逻辑
│   └── Assets.xcassets/       # 图标资源
├── hooks/                     # Claude Code hook 脚本
│   └── claude-hook.sh
└── README.md
```

## 里程碑

### M1. 基础骨架

- [ ] Xcode 项目创建
- [ ] SwiftUI 菜单栏 App 骨架（图标 + 下拉菜单）
- [ ] 文件监听机制想
- [ ] 单会话状态展示

### M2. 多会话 + 跳转

- [ ] 多会话管理（sessions/ 目录监听）
- [ ] 会话自动注册/清理
- [ ] 点击跳转到 Ghostty 窗口

### M3. 远程授权

- [ ] 展示待授权命令详情
- [ ] 批准/拒绝按钮
- [ ] CGEvent 按键发送
- [ ] 辅助功能权限引导

### M4. 打磨

- [ ] 状态图标动画（黄色闪烁）
- [ ] 开机自启动
- [ ] 异常处理（会话崩溃清理）
- [ ] UI 美化

## 开放问题

1. **Hook 参数**：Claude Code hooks 的 Stop 事件能否获取到待授权的工具信息（工具名、命令内容）？需要实际验证。
2. **Ghostty Tab 区分**：同一 Ghostty 窗口多个 Tab 时，能否精确定位到特定 Tab？可能只能定位到窗口级别。
3. **安全性**：App 内授权跳过了终端中的确认展示，需要确保命令详情足够清晰，避免误操作。
