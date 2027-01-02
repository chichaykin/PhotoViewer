import AppKit
import Foundation

@MainActor
final class KeyboardMonitor {
    nonisolated(unsafe) private var monitor: Any?
    nonisolated(unsafe) private var flagsMonitor: Any?

    /// Installs a local keyDown monitor matching physical macOS key codes so shortcuts work
    /// identically on both English and Russian keyboard layouts, plus an optional flagsChanged monitor.
    func start(
        handler: @escaping @MainActor (NSEvent) -> Bool,
        onFlagsChanged: (@MainActor (NSEvent.ModifierFlags) -> Void)? = nil
    ) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Let text inputs (if any appear in future stages) handle typing normally.
            if let responder = event.window?.firstResponder, responder is NSTextView {
                return event
            }

            // Leave Command/Control/Option shortcuts to SwiftUI .commands and macOS menus.
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers.contains(.command) || modifiers.contains(.control) || modifiers.contains(.option) {
                return event
            }

            let handled = MainActor.assumeIsolated {
                handler(event)
            }
            return handled ? nil : event
        }

        if let onFlagsChanged {
            onFlagsChanged(NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask))
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                MainActor.assumeIsolated {
                    onFlagsChanged(flags)
                }
                return event
            }
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
    }
}

enum ViewerKeyCode {
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
    static let home: UInt16 = 115
    static let end: UInt16 = 119
    static let tab: UInt16 = 48
    static let keyT: UInt16 = 17      // EN: T / RU: Е
    static let keyZ: UInt16 = 6       // EN: Z / RU: Я
    static let keyI: UInt16 = 34      // EN: I / RU: Ш
    static let keyJ: UInt16 = 38      // EN: J / RU: О
    static let keyG: UInt16 = 5       // EN: G / RU: П
    static let keyF: UInt16 = 3       // EN: F / RU: А
    static let keyV: UInt16 = 9       // EN: V / RU: М
    static let keyP: UInt16 = 35      // EN: P / RU: З
    static let keyX: UInt16 = 7       // EN: X / RU: Ч
    static let keyU: UInt16 = 32      // EN: U / RU: Г
    static let keyE: UInt16 = 14      // EN: E / RU: У
    static let keyA: UInt16 = 0       // EN: A / RU: Ф
    static let keyC: UInt16 = 8       // EN: C / RU: С
    static let keyReturn: UInt16 = 36
    static let keypadEnter: UInt16 = 76
    static let space: UInt16 = 49
    static let keyBackslash: UInt16 = 42 // EN: \ / RU: Ё (or \)
    static let key0: UInt16 = 29
    static let key1: UInt16 = 18
    static let equalPlus: UInt16 = 24
    static let minus: UInt16 = 27
    static let escape: UInt16 = 53
}
