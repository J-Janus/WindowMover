import ApplicationServices
import Foundation

struct MinimizationObservation {
    let windowId: UInt32
    let minimized: Bool?
}

func readProcessMinimization(_ pid: Int32) -> [MinimizationObservation]? {
    guard let getID = try? loadWindowIDFunction() else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.1)
    guard let value = try? axAttribute(app, kAXWindowsAttribute as CFString),
          let windows = value as? [AXUIElement] else { return nil }
    return windows.compactMap { window in
        AXUIElementSetMessagingTimeout(window, 0.1)
        var id: CGWindowID = 0
        guard getID(window, &id) == .success, id != 0 else { return nil }
        let minimized = (try? axAttribute(window, kAXMinimizedAttribute as CFString)) as? Bool
        return MinimizationObservation(windowId: id, minimized: minimized)
    }
}

func readMinimizedStates(windows: [WindowInfo],
                         isTrusted: () -> Bool = { AXIsProcessTrusted() },
                         readProcess: (Int32) -> [MinimizationObservation]? = readProcessMinimization) -> [WindowKey: Bool] {
    guard isTrusted() else { return [:] }
    let requested = Set(windows.map(WindowKey.init))
    var states: [WindowKey: Bool] = [:]
    for pid in Set(windows.map(\.pid)).sorted() {
        guard let observations = readProcess(pid) else { continue }
        var seen = Set<WindowKey>()
        for observation in observations {
            let key = WindowKey(id: observation.windowId, pid: pid)
            guard requested.contains(key) else { continue }
            // Ambiguous AX mappings must not be reported as a known state.
            guard seen.insert(key).inserted else {
                states.removeValue(forKey: key)
                continue
            }
            if let minimized = observation.minimized { states[key] = minimized }
        }
    }
    return states
}

protocol WindowStateTarget: MoveTarget {
    func bounds() throws -> WindowBounds
    func validateResize() throws
    func setSize(width: Double, height: Double) throws
    func validateMinimization() throws
    func isMinimized() throws -> Bool
    func setMinimized(_ minimized: Bool) throws
}

extension AccessibilityTarget: WindowStateTarget {
    func requestClose() throws {
        let value = try axAttribute(window, kAXCloseButtonAttribute as CFString)
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else {
            throw ScriptError("Aplikacja nie udostępnia przycisku zamknięcia tego okna.")
        }
        let button = unsafeBitCast(value, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(button, 0.1)
        if let enabled = (try? axAttribute(button, kAXEnabledAttribute as CFString)) as? Bool, !enabled {
            throw ScriptError("Przycisk zamknięcia okna jest nieaktywny. Sprawdź, czy aplikacja oczekuje odpowiedzi w oknie dialogowym.")
        }
        let error = AXUIElementPerformAction(button, kAXPressAction as CFString)
        guard error == .success else {
            throw ScriptError("Nie udało się wysłać polecenia zamknięcia okna (Accessibility \(error.rawValue)).")
        }
    }

    private func requireSettable(_ attribute: CFString) throws {
        var settable = DarwinBoolean(false)
        let error = AXUIElementIsAttributeSettable(window, attribute, &settable)
        guard error == .success, settable.boolValue else {
            throw ScriptError("Aplikacja nie pozwala zmieniać \(attribute) (Accessibility \(error.rawValue)).")
        }
    }

    func validateResize() throws {
        try requireSettable(kAXSizeAttribute as CFString)
    }

    func bounds() throws -> WindowBounds {
        let point = try position()
        let value = try axAttribute(window, kAXSizeAttribute as CFString)
        guard CFGetTypeID(value) == AXValueGetTypeID() else {
            throw ScriptError("Niepoprawny typ rozmiaru okna.")
        }
        var size = CGSize.zero
        let axValue = unsafeBitCast(value, to: AXValue.self)
        guard AXValueGetValue(axValue, .cgSize, &size),
              size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            throw ScriptError("Nie można odczytać rozmiaru okna.")
        }
        return WindowBounds(x: point.x, y: point.y, width: size.width, height: size.height)
    }

    func setSize(width: Double, height: Double) throws {
        var size = CGSize(width: width, height: height)
        guard let value = AXValueCreate(.cgSize, &size) else { throw ScriptError("Niepoprawny rozmiar docelowy.") }
        let error = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
        guard error == .success else {
            throw ScriptError("Nie udało się zmienić rozmiaru okna (Accessibility \(error.rawValue)).")
        }
    }

    func validateMinimization() throws {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value)
        if error != .attributeUnsupported {
            guard error == .success, let fullScreen = value as? Bool else {
                throw ScriptError("Nie można sprawdzić trybu pełnoekranowego (Accessibility \(error.rawValue)).")
            }
            if fullScreen { throw ScriptError("Najpierw wyjdź z trybu pełnoekranowego w aplikacji docelowej.") }
        }
        try requireSettable(kAXMinimizedAttribute as CFString)
    }

    func isMinimized() throws -> Bool {
        guard let minimized = try axAttribute(window, kAXMinimizedAttribute as CFString) as? Bool else {
            throw ScriptError("Nie można odczytać stanu minimalizacji.")
        }
        return minimized
    }

    func setMinimized(_ minimized: Bool) throws {
        let error = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString,
                                                minimized ? kCFBooleanTrue : kCFBooleanFalse)
        // A timeout does not establish whether the write was applied. Verify the state without repeating the write.
        guard error == .success || error == .cannotComplete else {
            throw ScriptError("Nie udało się \(minimized ? "zminimalizować" : "przywrócić") okna (Accessibility \(error.rawValue)).")
        }
    }
}

extension WindowBounds {
    func isNear(_ other: WindowBounds) -> Bool {
        Position(x: x, y: y).isNear(Position(x: other.x, y: other.y))
            && abs(width - other.width) <= 1 && abs(height - other.height) <= 1
    }
}

struct MaximizeResult {
    let monitor: MonitorInfo
    let requested: WindowBounds
    let actual: WindowBounds
    let success: Bool
}

func maximizeWindow(target: WindowStateTarget, displays: [DisplayInfo],
                    now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                    pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }) throws -> MaximizeResult {
    try target.validate()
    try target.validateResize() // Check both position and size before modifying either.
    let current = try target.bounds()
    guard let monitor = monitorForWindow(current, displays: displays),
          let display = displays.first(where: { $0.monitor.id == monitor.id }),
          !display.workBounds.isEmpty, !display.workBounds.isNull, !display.workBounds.isInfinite else {
        throw ScriptError("Nie można ustalić bieżącego monitora okna. Przenieś okno na dostępny ekran i spróbuj ponownie.")
    }
    let area = display.workBounds
    let requested = WindowBounds(x: area.minX, y: area.minY, width: area.width, height: area.height)
    let position = Position(x: requested.x, y: requested.y)
    try target.setPosition(position)
    try target.setSize(width: requested.width, height: requested.height)
    // Resizing can adjust position; reapply the origin once the new size is set.
    try target.setPosition(position)
    let deadline = now() + 1
    var actual = try target.bounds()
    while !actual.isNear(requested) {
        let remaining = deadline - now()
        if remaining <= 0 { break }
        pause(min(0.05, remaining))
        if now() >= deadline { break }
        actual = try target.bounds()
    }
    return MaximizeResult(monitor: monitor, requested: requested, actual: actual, success: actual.isNear(requested))
}

func minimizeWindow(target: WindowStateTarget,
                    now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                    pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }) throws -> Bool {
    try setWindowMinimized(true, target: target, now: now, pause: pause)
}

func restoreWindow(target: WindowStateTarget,
                   now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                   pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }) throws -> Bool {
    try setWindowMinimized(false, target: target, now: now, pause: pause)
}

private func setWindowMinimized(_ requested: Bool, target: WindowStateTarget,
                                now: () -> Double, pause: (Double) -> Void) throws -> Bool {
    try target.validateMinimization()
    let before = try retryAccessibilityRead(now: now, pause: pause) { try target.isMinimized() }
    if before == requested { return true }
    try target.setMinimized(requested)
    let deadline = now() + 1.5
    while true {
        do {
            if try target.isMinimized() == requested { return true }
        } catch let error as AccessibilityReadError where error.code == .cannotComplete {
            // Dock animations can temporarily prevent AXMinimized from responding.
            // An unconfirmed result is not proof that the action itself failed.
        }
        let remaining = deadline - now()
        if remaining <= 0 { return false }
        pause(min(0.05, remaining))
    }
}
