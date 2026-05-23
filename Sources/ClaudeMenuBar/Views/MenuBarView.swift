// Sources/ClaudeMenuBar/Views/MenuBarView.swift
import SwiftUI
import ServiceManagement

struct MenuBarView: View {
    let store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Accessibility permission warning
            if !KeyboardSimulator.hasAccessibilityPermission() {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Accessibility permission required for authorization", systemImage: "exclamationmark.triangle.fill")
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

            // Header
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
                ForEach(store.sessions) { session in
                    SessionRowView(session: session)
                }
            }

            Divider()

            // Bottom actions
            HStack {
                if #available(macOS 14.0, *) {
                    Toggle("Launch at Login",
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
                Button("Refresh") {
                    try? store.refresh()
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
                // Jump to terminal button
                Button {
                    _ = WindowManager.activateTerminal(for: session.pid)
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
        // 1. Activate terminal window first
        guard WindowManager.activateTerminal(for: session.pid) else { return }

        // 2. Short delay to ensure window is in foreground
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if approve {
                KeyboardSimulator.sendApprove()
            } else {
                KeyboardSimulator.sendReject()
            }
        }
    }
}
