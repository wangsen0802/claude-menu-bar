// Sources/ClaudeMenuBar/Views/MenuBarView.swift
import SwiftUI

struct MenuBarView: View {
    let store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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

            // Jump to terminal button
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
