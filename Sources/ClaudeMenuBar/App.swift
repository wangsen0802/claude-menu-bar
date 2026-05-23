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

    /// Dynamic menu bar icon — blinks when waiting for authorization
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
                    try? store.refresh()
                    store.startMonitoring()
                    startBlinkTimer()
                }
        }
        .menuBarExtraStyle(.window)
    }

    private func startBlinkTimer() {
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { _ in
            Task { @MainActor in
                if store.hasWaitingSessions {
                    blinkVisible.toggle()
                } else {
                    blinkVisible = true
                }
            }
        }
    }
}
