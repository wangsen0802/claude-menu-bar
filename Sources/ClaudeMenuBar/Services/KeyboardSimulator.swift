// Sources/ClaudeMenuBar/Services/KeyboardSimulator.swift
import Cocoa
@preconcurrency import ApplicationServices

/// Simulate keyboard input via CGEvent
/// Requires Accessibility permission
enum KeyboardSimulator {

    /// macOS virtual key codes
    private enum KeyCode: CGKeyCode {
        case y = 0x1D
        case n = 0x2D
        case `return` = 0x24
    }

    /// Send "y" + Enter (approve)
    static func sendApprove() {
        sendKey(.y)
        usleep(50000) // 50ms delay
        sendKey(.return)
    }

    /// Send "n" + Enter (reject)
    static func sendReject() {
        sendKey(.n)
        usleep(50000)
        sendKey(.return)
    }

    /// Check accessibility permission
    static func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    /// Request accessibility permission
    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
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
