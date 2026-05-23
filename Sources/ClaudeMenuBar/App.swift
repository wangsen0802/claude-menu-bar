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
                    store.startMonitoring()
                }
        }
        .menuBarExtraStyle(.window)
    }
}
