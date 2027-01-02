import AppKit
import Carbon
import Foundation
import Observation

struct KeyboardShortcutLabels: Equatable, Sendable {
    let t: String
    let i: String
    let j: String
    let g: String
    let f: String
    let v: String
    let p: String
    let x: String
    let u: String
    let z: String
    let e: String
    let a: String
    let c: String

    static func fallback(forInputLanguage code: String) -> KeyboardShortcutLabels {
        if code.lowercased().hasPrefix("ru") {
            return KeyboardShortcutLabels(
                t: "Е",
                i: "Ш",
                j: "О",
                g: "П",
                f: "А",
                v: "М",
                p: "З",
                x: "Ч",
                u: "Г",
                z: "Я",
                e: "У",
                a: "Ф",
                c: "С"
            )
        }
        return KeyboardShortcutLabels(
            t: "T",
            i: "I",
            j: "J",
            g: "G",
            f: "F",
            v: "V",
            p: "P",
            x: "X",
            u: "U",
            z: "Z",
            e: "E",
            a: "A",
            c: "C"
        )
    }
}

@MainActor
@Observable
final class KeyboardLayoutResolver {
    var currentInputLanguageCode: String = "en"
    var labels: KeyboardShortcutLabels = .fallback(forInputLanguage: "en")

    @ObservationIgnored
    nonisolated(unsafe) private var tisObserver: NSObjectProtocol?
    @ObservationIgnored
    nonisolated(unsafe) private var appActiveObserver: NSObjectProtocol?

    init() {
        refresh()

        tisObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        if let tisObserver {
            DistributedNotificationCenter.default().removeObserver(tisObserver)
        }
        if let appActiveObserver {
            NotificationCenter.default.removeObserver(appActiveObserver)
        }
    }

    func refresh() {
        var langCode = "en"
        if let currentSource = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           let langsPtr = TISGetInputSourceProperty(currentSource, kTISPropertyInputSourceLanguages) {
            let cfArray = Unmanaged<CFArray>.fromOpaque(langsPtr).takeUnretainedValue()
            if let langs = cfArray as? [String], let first = langs.first, !first.isEmpty {
                langCode = first
            }
        }
        currentInputLanguageCode = langCode

        let fallback = KeyboardShortcutLabels.fallback(forInputLanguage: langCode)

        guard let layoutSource = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let dataPtr = TISGetInputSourceProperty(layoutSource, kTISPropertyUnicodeKeyLayoutData) else {
            labels = fallback
            return
        }

        let cfData = Unmanaged<CFData>.fromOpaque(dataPtr).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(cfData) else {
            labels = fallback
            return
        }

        let keyboardLayout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboardType = UInt32(LMGetKbdType())

        func label(for keyCode: UInt16, fallback: String) -> String {
            Self.translateKeyCode(keyCode, layout: keyboardLayout, keyboardType: keyboardType) ?? fallback
        }

        labels = KeyboardShortcutLabels(
            t: label(for: ViewerKeyCode.keyT, fallback: fallback.t),
            i: label(for: ViewerKeyCode.keyI, fallback: fallback.i),
            j: label(for: ViewerKeyCode.keyJ, fallback: fallback.j),
            g: label(for: ViewerKeyCode.keyG, fallback: fallback.g),
            f: label(for: ViewerKeyCode.keyF, fallback: fallback.f),
            v: label(for: ViewerKeyCode.keyV, fallback: fallback.v),
            p: label(for: ViewerKeyCode.keyP, fallback: fallback.p),
            x: label(for: ViewerKeyCode.keyX, fallback: fallback.x),
            u: label(for: ViewerKeyCode.keyU, fallback: fallback.u),
            z: label(for: ViewerKeyCode.keyZ, fallback: fallback.z),
            e: label(for: ViewerKeyCode.keyE, fallback: fallback.e),
            a: label(for: ViewerKeyCode.keyA, fallback: fallback.a),
            c: label(for: ViewerKeyCode.keyC, fallback: fallback.c)
        )
    }

    private static func translateKeyCode(
        _ keyCode: UInt16,
        layout: UnsafePointer<UCKeyboardLayout>,
        keyboardType: UInt32
    ) -> String? {
        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var actualLength: Int = 0

        let status = UCKeyTranslate(
            layout,
            keyCode,
            UInt16(kUCKeyActionDisplay),
            0,
            keyboardType,
            OptionBits(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            chars.count,
            &actualLength,
            &chars
        )

        guard status == noErr, actualLength > 0 else { return nil }
        let string = String(utf16CodeUnits: chars, count: actualLength)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !string.isEmpty else { return nil }
        return string.uppercased()
    }
}
