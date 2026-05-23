// Sources/ClaudeMenuBar/Views/MenuBarView.swift
import SwiftUI
import ServiceManagement

struct MenuBarView: View {
    let store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 辅助功能权限提示
            if !KeyboardSimulator.hasAccessibilityPermission() {
                VStack(alignment: .leading, spacing: 4) {
                    Label("授权功能需要辅助功能权限", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                    Button("授权") {
                        KeyboardSimulator.requestAccessibilityPermission()
                    }
                    .font(.caption)
                }
                .padding(.bottom, 4)

                Divider()
            }

            // Header
            HStack {
                Image(systemName: "terminal.fill")
                Text("Claude Code 会话")
                    .font(.headline)
            }

            Divider()

            if store.sessions.isEmpty {
                Text("暂无活跃会话")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                ForEach(store.sessions) { session in
                    SessionRowView(session: session)
                }
            }

            Divider()

            // Bottom actions
            HStack {
                if #available(macOS 14.0, *) {
                    Toggle("开机启动",
                           isOn: Binding(
                               get: { SMAppService.mainApp.status == .enabled },
                               set: { _ in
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
                           ))
                    .toggleStyle(.checkbox)
                    .font(.caption)
                }
                Button("刷新") {
                    Task { @MainActor in
                        try? store.refresh()
                    }
                }
                Spacer()
                Button("退出") {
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
            Image(systemName: session.status.iconName)
                .foregroundStyle(session.status.iconColor)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text(session.statusText)
                    .font(.caption)
                    .fontWeight(.medium)

                if let cwd = session.cwd {
                    Text(cwdAbbrev(cwd))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let tool = session.tool {
                    HStack(spacing: 4) {
                        Text(tool)
                            .font(.caption2)
                            .fontWeight(.medium)
                    }
                }

                if let detail = session.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            if session.status == .waiting && session.tool != nil {
                HStack(spacing: 4) {
                    Button {
                        authorize(approve: true, session: session)
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.borderless)
                    .help("批准")

                    Button {
                        authorize(approve: false, session: session)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                    .help("拒绝")
                }
            } else {
                Button {
                    _ = WindowManager.activateTerminal(for: session.pid)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.borderless)
                .help("跳转到终端")
            }
        }
        .padding(.vertical, 2)
    }

    private func cwdAbbrev(_ path: String) -> String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    private func authorize(approve: Bool, session: Session) {
        guard WindowManager.activateTerminal(for: session.pid) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if approve {
                KeyboardSimulator.sendApprove()
            } else {
                KeyboardSimulator.sendReject()
            }
        }
    }
}
