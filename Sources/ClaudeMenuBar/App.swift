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
                    try? store.refresh()
                    // Start a timer to periodically refresh
                    Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
                        try? store.refresh()
                    }
                }
        }
        .menuBarExtraStyle(.window)
    }
}
