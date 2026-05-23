// Sources/ClaudeMenuBar/App.swift
import SwiftUI

@main
struct ClaudeMenuBarApp: App {
    init() {
        // Hide Dock icon, menu bar only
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
