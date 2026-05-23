# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 项目概述

macOS 菜单栏应用，实时监控多个 Claude Code CLI 会话状态。通过文件系统（JSON 文件）与 Claude Code hooks 通信，支持远程授权操作（批准/拒绝）和终端窗口跳转。

## 构建与开发命令

```bash
swift build                  # 编译
swift build -c release       # Release 编译
swift run                    # 编译并运行
swift test                   # 运行所有测试
swift test --filter SessionTests  # 运行指定测试类
```

无第三方依赖，纯 Swift Package Manager 项目。需要 Swift 6.0+，macOS 14.0+。

## 架构

### 通信模式

```
Claude Code Hooks → ~/.claude-menu-bar/sessions/{pid}.json → App (DispatchSource 监听)
```

- **写入方**: `hooks/claude-hook.sh` — Claude Code hook 脚本，根据事件类型写入不同 status
- **读取方**: `SessionMonitor` — 用 `DispatchSource` 监听目录变化，解析 JSON 更新 UI

### 核心数据流

1. `SessionMonitor` 监听 `~/.claude-menu-bar/sessions/` 目录变化
2. `SessionStore`（@Observable）聚合所有会话状态，驱动 SwiftUI 刷新
3. `MenuBarView` 展示会话列表，提供授权/跳转操作
4. `WindowManager` 通过进程树遍历定位 Ghostty 终端窗口和 Tab
5. `KeyboardSimulator` 通过 CGEvent 模拟按键发送 y/n + Enter

### 状态聚合优先级

`waiting > error > working > idle` — 只要有会话在等待授权，菜单栏图标就显示为黄色闪烁。

### 关键设计决策

- **Session 以 PID 为唯一标识**（不是 TTY），因为一个终端 Tab 可能有多个进程
- **进程存活检查**: `kill(pid, 0)` 零信号探测，死亡进程的 session 文件会被自动清理
- **Tab 切换**: Ghostty 每个创建一个 `login` 子进程，按 PID 排序近似 Tab 顺序，通过 `Cmd+数字键` 切换
- **日期解码兼容**: `Session.Codable` 同时支持 ISO 8601 字符串和 `Date` 类型

## 权限需求

- **辅助功能 (Accessibility)**: CGEvent 按键模拟必需，`KeyboardSimulator` 中处理权限检查和引导

## Hook 配置

在 Claude Code 的 `settings.json` 中配置 hooks，指向 `hooks/claude-hook.sh`，支持的事件：`pre-tool-use`（waiting）、`post-tool-use`（working）、`stop`（idle）、`notification`（working）。

## 测试

测试位于 `Tests/ClaudeMenuBarTests/`，覆盖 Session 模型的编解码、状态聚合、以及 SessionMonitor 的文件读取逻辑。`SessionStore` 的 refresh/cleanup 逻辑也通过注入自定义 `sessionsDirectory` 路径进行测试。
