#!/usr/bin/env swift
import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

struct WindowBounds: Codable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}

struct MonitorInfo: Encodable {
    let id: UInt32
    let name: String
}

struct DisplayInfo {
    let monitor: MonitorInfo
    let bounds: CGRect
    let workBounds: CGRect

    init(monitor: MonitorInfo, bounds: CGRect, workBounds: CGRect? = nil) {
        self.monitor = monitor
        self.bounds = bounds
        self.workBounds = workBounds ?? bounds
    }
}

func quartzWorkBounds(displayBounds: CGRect, frame: CGRect, visibleFrame: CGRect) -> CGRect {
    // Convert local AppKit insets to Quartz without assuming a monitor's global origin.
    CGRect(x: displayBounds.minX + visibleFrame.minX - frame.minX,
           y: displayBounds.minY + frame.maxY - visibleFrame.maxY,
           width: visibleFrame.width, height: visibleFrame.height)
}

func connectedDisplays() -> [DisplayInfo] {
    NSScreen.screens.compactMap { screen in
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        let id = number.uint32Value
        let bounds = CGDisplayBounds(id)
        // Use Quartz coordinates for both displays and windows; AppKit's frame has a different origin.
        return DisplayInfo(monitor: MonitorInfo(id: id, name: screen.localizedName),
                           bounds: bounds,
                           workBounds: quartzWorkBounds(displayBounds: bounds, frame: screen.frame,
                                                        visibleFrame: screen.visibleFrame))
    }.sorted { $0.monitor.id < $1.monitor.id }
}

func monitorForWindow(_ bounds: WindowBounds, displays: [DisplayInfo]) -> MonitorInfo? {
    guard bounds.width > 0, bounds.height > 0 else { return nil }
    let rect = CGRect(x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height)
    var selected: MonitorInfo?
    var largestArea: CGFloat = 0
    for display in displays {
        let intersection = rect.intersection(display.bounds)
        guard !intersection.isNull, !intersection.isEmpty else { continue }
        let area = intersection.width * intersection.height
        if area > largestArea {
            largestArea = area
            selected = display.monitor
        }
    }
    return selected
}

struct WindowInfo: Encodable {
    let windowId: UInt32
    let application: String
    let pid: Int32
    let title: String?
    let bounds: WindowBounds
    let isOnScreen: Bool
    let monitor: MonitorInfo?

    enum CodingKeys: String, CodingKey {
        case windowId, application, pid, title, bounds, isOnScreen, monitor
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(windowId, forKey: .windowId)
        try container.encode(application, forKey: .application)
        try container.encode(pid, forKey: .pid)
        // encode(_:forKey:) preserves a missing title as JSON null.
        try container.encode(title, forKey: .title)
        try container.encode(bounds, forKey: .bounds)
        try container.encode(isOnScreen, forKey: .isOnScreen)
        try container.encode(monitor, forKey: .monitor)
    }
}

func diagnostic(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func parseWindows(_ dictionaries: [[String: Any]], displays: [DisplayInfo]) -> [WindowInfo] {
    dictionaries.compactMap { entry in
        guard let layer = entry[kCGWindowLayer as String] as? NSNumber,
              layer.intValue == 0,
              let id = entry[kCGWindowNumber as String] as? NSNumber,
              let pid = entry[kCGWindowOwnerPID as String] as? NSNumber,
              let bounds = entry[kCGWindowBounds as String] as? [String: Any],
              let x = bounds["X"] as? NSNumber,
              let y = bounds["Y"] as? NSNumber,
              let width = bounds["Width"] as? NSNumber,
              let height = bounds["Height"] as? NSNumber else { return nil }

        let windowBounds = WindowBounds(x: x.doubleValue, y: y.doubleValue,
                                        width: width.doubleValue, height: height.doubleValue)
        return WindowInfo(
            windowId: id.uint32Value,
            application: entry[kCGWindowOwnerName as String] as? String ?? "(nieznana)",
            pid: pid.int32Value,
            title: entry[kCGWindowName as String] as? String,
            bounds: windowBounds,
            isOnScreen: (entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false,
            monitor: monitorForWindow(windowBounds, displays: displays)
        )
    }.sorted {
        let order = $0.application.compare($1.application)
        return order == .orderedSame ? $0.windowId < $1.windowId : order == .orderedAscending
    }
}

func tableCell(_ value: String, width: Int) -> String {
    let clean = String(value.unicodeScalars.map {
        CharacterSet.controlCharacters.contains($0) ? " " : String($0)
    }.joined())
    let clipped = clean.count > width ? String(clean.prefix(width - 1)) + "…" : clean
    return clipped + String(repeating: " ", count: max(0, width - clipped.count))
}

func printTable(_ windows: [WindowInfo]) {
    guard !windows.isEmpty else {
        print("Brak standardowych okien aplikacji.")
        return
    }
    let headers = ["ID", "APLIKACJA", "PID", "TYTUŁ", "X", "Y", "SZER.", "WYS.", "NA EKRANIE", "MONITOR", "ID MONITORA"]
    let rows = windows.map { window -> [String] in
        let b = window.bounds
        return [String(window.windowId), window.application, String(window.pid),
                window.title ?? "(niedostępny)",
                String(b.x), String(b.y), String(b.width), String(b.height),
                window.isOnScreen ? "tak" : "nie",
                window.monitor?.name ?? "(brak)",
                window.monitor.map { String($0.id) } ?? "—"]
    }
    let widths = headers.indices.map { index in
        let maximum = ([headers[index]] + rows.map { $0[index] }).map(\.count).max() ?? 0
        return min(maximum, index == 1 ? 24 : index == 3 ? 48 : index == 9 ? 28 : 20)
    }
    func row(_ cells: [String]) -> String {
        cells.indices.map { tableCell(cells[$0], width: widths[$0]) }.joined(separator: "  ")
    }
    print(row(headers))
    print(widths.map { String(repeating: "-", count: $0) }.joined(separator: "  "))
    rows.forEach { print(row($0)) }
}

struct ScriptError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct Position: Codable, Equatable {
    let x: Double
    let y: Double

    func isNear(_ other: Position) -> Bool {
        abs(x - other.x) <= 1 && abs(y - other.y) <= 1
    }
}

enum WindowCommand: String {
    case list, move, minimize, restore
}

struct Options {
    var command: WindowCommand = .list
    var json = false
    var onScreen = false
    var help = false
    var windowId: UInt32?
    var position: Position?
}

func parseArguments(_ arguments: [String]) throws -> Options {
    var options = Options()
    var seen = Set<String>()
    var x: Double?
    var y: Double?
    var index = 0
    if let first = arguments.first, let command = WindowCommand(rawValue: first) {
        options.command = command
        index = 1
        if command != .list {
            if arguments.dropFirst().first == "--help" || arguments.dropFirst().first == "-h" {
                options.help = true
                index = 2
            } else {
                guard index < arguments.count else { throw ScriptError("Brak ID okna dla \(first).") }
                let value = arguments[index]
                guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }),
                      let id = UInt32(value), id != kCGNullWindowID else {
                    throw ScriptError("Niepoprawne ID okna: \(value).")
                }
                options.windowId = id
                index += 1
            }
        }
    }
    let explicitCommand = index > 0
    while index < arguments.count {
        let argument = arguments[index]
        let key = argument == "-h" ? "--help" : argument
        guard seen.insert(key).inserted else { throw ScriptError("Powtórzona opcja: \(argument).") }
        switch key {
        case "--json": options.json = true
        case "--onscreen": options.onScreen = true
        case "--help": options.help = true
        case "--move", "--x", "--y":
            index += 1
            guard index < arguments.count else { throw ScriptError("Brak wartości dla \(key).") }
            let value = arguments[index]
            if key == "--move" {
                guard !explicitCommand else { throw ScriptError("Nie można łączyć podkomendy z --move.") }
                options.command = .move
                guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }),
                      let id = UInt32(value), id != kCGNullWindowID else {
                    throw ScriptError("Niepoprawne ID okna: \(value).")
                }
                options.windowId = id
            } else {
                guard let number = Double(value), number.isFinite else {
                    throw ScriptError("Niepoprawna współrzędna dla \(key): \(value).")
                }
                if key == "--x" { x = number } else { y = number }
            }
        default: throw ScriptError("Nieznany argument: \(argument). Użyj --help.")
        }
        index += 1
    }
    if options.help { return options }
    if options.command == .minimize || options.command == .restore {
        guard !options.onScreen, x == nil, y == nil else {
            throw ScriptError("Ta operacja nie obsługuje --onscreen, --x ani --y.")
        }
    } else if options.windowId != nil {
        guard let x = x, let y = y else { throw ScriptError("--move wymaga --x i --y.") }
        guard !options.onScreen else { throw ScriptError("Nie można łączyć --move z --onscreen.") }
        options.position = Position(x: x, y: y)
    } else if x != nil || y != nil {
        throw ScriptError("--x i --y wymagają --move ID.")
    }
    return options
}

// Private API is loaded at runtime so listing also works if it disappears.
typealias AXWindowIDFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

func loadWindowIDFunction(symbolName: String = "_AXUIElementGetWindow") throws -> AXWindowIDFunction {
    guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY) else {
        throw ScriptError("Nie można załadować ApplicationServices.")
    }
    defer { dlclose(handle) }
    guard let symbol = dlsym(handle, symbolName) else {
        throw ScriptError("Ten macOS nie udostępnia _AXUIElementGetWindow; przesuwanie według ID jest niedostępne.")
    }
    // ApplicationServices remains loaded through the framework import above.
    return unsafeBitCast(symbol, to: AXWindowIDFunction.self)
}

func selectWindow(id: UInt32, from windows: [AXUIElement],
                  readID: (AXUIElement) -> UInt32?) throws -> AXUIElement {
    let matches = windows.filter { readID($0) == id }
    guard matches.count == 1, let window = matches.first else {
        throw ScriptError("Nie znaleziono jednoznacznego okna Accessibility dla ID \(id).")
    }
    return window
}

struct AccessibilityReadError: Error, CustomStringConvertible {
    let attribute: String
    let code: AXError
    var description: String { "Nie można odczytać \(attribute): błąd Accessibility \(code.rawValue)." }
}

func retryAccessibilityRead<T>(timeout: Double = 0.75,
                               now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                               pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) },
                               read: () throws -> T) throws -> T {
    let deadline = now() + timeout
    while true {
        do { return try read() }
        catch let error as AccessibilityReadError where error.code == .cannotComplete {
            let remaining = deadline - now()
            guard remaining > 0 else { throw error }
            pause(min(0.05, remaining))
        }
    }
}

func axAttribute(_ element: AXUIElement, _ attribute: CFString) throws -> CFTypeRef {
    var value: CFTypeRef?
    let error = AXUIElementCopyAttributeValue(element, attribute, &value)
    guard error == .success, let value = value else {
        throw AccessibilityReadError(attribute: attribute as String, code: error == .success ? .noValue : error)
    }
    return value
}

func queryWindowOwner(_ id: UInt32) throws -> Int32 {
    guard let entries = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
        throw ScriptError("Nie można pobrać okna z sesji graficznej macOS.")
    }
    guard let entry = entries.first(where: { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value == id }),
          let pid = entry[kCGWindowOwnerPID as String] as? NSNumber else {
        throw ScriptError("Nie znaleziono okna o ID \(id); mogło zostać zamknięte.")
    }
    return pid.int32Value
}

func resolveWindowByID(_ id: UInt32, expectedPID: Int32?,
                       queryOwner: (UInt32) throws -> Int32,
                       queryWindows: (Int32) throws -> [AXUIElement],
                       readID: (AXUIElement) -> UInt32?,
                       readPID: (AXUIElement) throws -> Int32) throws -> AXUIElement {
    // The GUI already knows the process. Minimized windows need not be returned by Core Graphics.
    let pid: Int32
    if let expectedPID = expectedPID { pid = expectedPID } else { pid = try queryOwner(id) }
    guard pid > 0 else { throw ScriptError("Niepoprawny PID właściciela okna.") }
    let windows = try queryWindows(pid)
    let window = try selectWindow(id: id, from: windows, readID: readID)
    try validateWindowOwner(actualPID: readPID(window), expectedPID: pid)
    return window
}

func queryAccessibilityWindows(_ pid: Int32) throws -> [AXUIElement] {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 1)
    let value = try axAttribute(app, kAXWindowsAttribute as CFString)
    guard let windows = value as? [AXUIElement] else {
        throw ScriptError("Aplikacja nie udostępnia listy okien Accessibility.")
    }
    return windows
}

func resolveWindow(_ id: UInt32, expectedPID: Int32? = nil) throws -> AXUIElement {
    guard AXIsProcessTrusted() else {
        throw ScriptError("Brak uprawnienia Dostępność. Włącz je dla aplikacji uruchamiającej operację w Ustawienia systemowe → Prywatność i ochrona → Dostępność, a następnie uruchom aplikację ponownie.")
    }
    let getID = try loadWindowIDFunction()
    let window = try resolveWindowByID(id, expectedPID: expectedPID,
                                      queryOwner: queryWindowOwner, queryWindows: queryAccessibilityWindows,
                                      readID: { window in
        var candidate: CGWindowID = 0
        return getID(window, &candidate) == .success ? candidate : nil
    }, readPID: { window in
        var pid: pid_t = 0
        let error = AXUIElementGetPid(window, &pid)
        guard error == .success else {
            throw ScriptError("Nie można potwierdzić właściciela okna (Accessibility \(error.rawValue)).")
        }
        return pid
    })
    AXUIElementSetMessagingTimeout(window, 0.5)
    return window
}

func validateWindowOwner(actualPID: Int32, expectedPID: Int32?) throws {
    if let expectedPID = expectedPID, actualPID != expectedPID {
        throw ScriptError("Właściciel okna zmienił się. Odśwież listę i wybierz okno ponownie.")
    }
}

func readWindows(displays: [DisplayInfo]) throws -> [WindowInfo] {
    guard let dictionaries = CGWindowListCopyWindowInfo(
        [.optionAll, .excludeDesktopElements], kCGNullWindowID
    ) as? [[String: Any]] else {
        throw ScriptError("Nie udało się pobrać listy okien. Uruchom program w aktywnej sesji graficznej macOS.")
    }
    return parseWindows(dictionaries, displays: displays)
}

protocol MoveTarget {
    func validate() throws
    func position() throws -> Position
    func setPosition(_ position: Position) throws
}

struct AccessibilityTarget: MoveTarget {
    let window: AXUIElement

    func validate() throws {
        for attribute in [kAXMinimizedAttribute as CFString, "AXFullScreen" as CFString] {
            let value: CFTypeRef
            do {
                value = try retryAccessibilityRead { try axAttribute(window, attribute) }
            } catch let error as AccessibilityReadError where attribute as String == "AXFullScreen" && error.code == .attributeUnsupported {
                continue
            }
            guard let flag = value as? Bool else {
                throw ScriptError("Nie można sprawdzić stanu \(attribute): niepoprawny typ atrybutu.")
            }
            if flag { throw ScriptError("Nie można przesuwać okna zminimalizowanego lub pełnoekranowego.") }
        }
        var settable = DarwinBoolean(false)
        let error = AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable)
        guard error == .success, settable.boolValue else {
            throw ScriptError("Aplikacja nie pozwala zmieniać pozycji okna (Accessibility \(error.rawValue)).")
        }
    }

    func position() throws -> Position {
        let value = try axAttribute(window, kAXPositionAttribute as CFString)
        guard CFGetTypeID(value) == AXValueGetTypeID() else {
            throw ScriptError("Niepoprawny typ pozycji okna.")
        }
        let axValue = unsafeBitCast(value, to: AXValue.self)
        var point = CGPoint.zero
        guard AXValueGetValue(axValue, .cgPoint, &point), point.x.isFinite, point.y.isFinite else {
            throw ScriptError("Nie można odczytać pozycji okna.")
        }
        return Position(x: point.x, y: point.y)
    }

    func setPosition(_ position: Position) throws {
        var point = CGPoint(x: position.x, y: position.y)
        guard let value = AXValueCreate(.cgPoint, &point) else { throw ScriptError("Niepoprawna pozycja docelowa.") }
        let error = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        guard error == .success else {
            throw ScriptError("Nie udało się przesunąć okna: błąd Accessibility \(error.rawValue). Okno mogło zostać zamknięte lub aplikacja nie odpowiada.")
        }
    }
}

struct MoveResult: Encodable {
    let windowId: UInt32
    let requestedPosition: Position
    let actualPosition: Position
    let success: Bool
}

func moveWindow(id: UInt32, to requested: Position, target: MoveTarget,
                now: () -> Double = { ProcessInfo.processInfo.systemUptime },
                pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }) throws -> (Position, MoveResult) {
    try target.validate()
    let before = try target.position()
    try target.setPosition(requested)
    let deadline = now() + 1
    var actual = try target.position()
    while !actual.isNear(requested) {
        let remaining = deadline - now()
        if remaining <= 0 { break }
        pause(min(0.05, remaining))
        if now() >= deadline { break }
        actual = try target.position()
    }
    return (before, MoveResult(windowId: id, requestedPosition: requested,
                               actualPosition: actual, success: actual.isNear(requested)))
}

func writeJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    var data = try encoder.encode(value)
    data.append(0x0A)
    FileHandle.standardOutput.write(data)
}

struct WindowStateResult: Encodable {
    let windowId: UInt32
    let command: String
    let success: Bool
}

#if WINDOW_MOVER_CLI
func queryCLIWindowOwner(_ id: UInt32) throws -> Int32 {
    if let pid = try? queryWindowOwner(id) { return pid }
    // Core Graphics may omit minimized windows. Match the exact AX ID across running apps.
    let getID = try loadWindowIDFunction()
    var matches: [Int32] = []
    for app in NSWorkspace.shared.runningApplications where app.processIdentifier > 0 {
        guard let windows = try? queryAccessibilityWindows(app.processIdentifier) else { continue }
        for window in windows {
            var candidate: CGWindowID = 0
            if getID(window, &candidate) == .success && candidate == id {
                matches.append(app.processIdentifier)
            }
        }
    }
    guard matches.count == 1, let pid = matches.first else {
        throw ScriptError("Nie znaleziono jednoznacznego okna Accessibility o ID \(id).")
    }
    return pid
}
#endif

func printHelp() {
    print("""
    Użycie: windowmover list [--json] [--onscreen]
            windowmover minimize ID [--json]
            windowmover restore ID [--json]
            windowmover move ID --x X --y Y [--json]

    Zgodność: swift windows.swift [--json] [--onscreen] [--help]
            swift windows.swift --move ID --x X --y Y [--json]

    Wyświetla jednorazową listę standardowych okien bieżącej sesji macOS.
      --json      Zwraca tablicę JSON zamiast tabeli (pełne tytuły).
      --onscreen  Pokazuje tylko okna z isOnScreen równym true.
      --move ID   Ustawia bezwzględną pozycję jednego okna według windowId.
      --x X       Docelowe X lewego górnego rogu (rośnie w prawo).
      --y Y       Docelowe Y lewego górnego rogu (rośnie w dół).
      --help      Wyświetla pomoc (również -h).

    Lista obejmuje okna warstwy 0 udostępnione przez system, także poza ekranem.
    „Na ekranie” nie oznacza, że okno nie jest zasłonięte przez inne okno.
    Brak obecności na ekranie nie oznacza automatycznie minimalizacji.
    Monitor jest ustalany z położenia: wybierany jest największy obszar przecięcia.
    Tytuły mogą wymagać uprawnienia do nagrywania ekranu.
    Przesuwanie wymaga uprawnienia Dostępność i używa prywatnego API macOS.
    Przykład: swift windows.swift --move 15271 --x -300 --y 100
    """)
}

// Command-line entry point.
#if WINDOW_MOVER_APP
runWindowMoverApp()
#else
let options: Options
do {
    options = try parseArguments(Array(CommandLine.arguments.dropFirst()))
} catch {
    diagnostic(String(describing: error))
    exit(2)
}
if options.help {
    printHelp()
    exit(0)
}
if options.command == .minimize || options.command == .restore, let id = options.windowId {
    #if WINDOW_MOVER_CLI
    do {
        guard AXIsProcessTrusted() else {
            throw ScriptError("Brak uprawnienia Dostępność dla terminala uruchamiającego windowmover.")
        }
        let owner = try queryCLIWindowOwner(id)
        let target = AccessibilityTarget(window: try resolveWindow(id, expectedPID: owner))
        let success = try options.command == .minimize ? minimizeWindow(target: target) : restoreWindow(target: target)
        let result = WindowStateResult(windowId: id, command: options.command.rawValue, success: success)
        if options.json {
            try writeJSON(result)
        } else if success {
            print("Okno \(id): \(options.command == .minimize ? "zminimalizowane" : "przywrócone").")
        }
        if !success { diagnostic("Nie można potwierdzić zmiany stanu okna \(id).") }
        exit(success ? 0 : 1)
    } catch {
        diagnostic(String(describing: error))
        exit(1)
    }
    #else
    diagnostic("Ta operacja wymaga CLI: zbuduj je przez bash build-cli.sh i uruchom dist/windowmover.")
    exit(2)
    #endif
}
if let id = options.windowId, let position = options.position {
    do {
        let target = AccessibilityTarget(window: try resolveWindow(id))
        let (before, result) = try moveWindow(id: id, to: position, target: target)
        if options.json {
            try writeJSON(result)
        } else {
            print("Okno \(id): (\(before.x), \(before.y)) → (\(result.actualPosition.x), \(result.actualPosition.y)).")
        }
        if !result.success {
            diagnostic("Nie osiągnięto pozycji (\(position.x), \(position.y)); faktyczna pozycja: (\(result.actualPosition.x), \(result.actualPosition.y)). Aplikacja lub macOS mogły ograniczyć ruch.")
            exit(1)
        }
        exit(0)
    } catch {
        diagnostic(String(describing: error))
        exit(1)
    }
}

if !CGPreflightScreenCaptureAccess() {
    diagnostic("Uwaga: brak uprawnienia do nagrywania ekranu; tytuły okien innych aplikacji mogą być niedostępne. Instrukcja: README.md.")
}
let allWindows: [WindowInfo]
do {
    allWindows = try readWindows(displays: connectedDisplays())
} catch {
    diagnostic(String(describing: error))
    exit(1)
}
let windows = allWindows.filter {
    !options.onScreen || $0.isOnScreen
}
if options.json {
    do {
        try writeJSON(windows)
    } catch {
        diagnostic("Nie udało się utworzyć JSON: \(error.localizedDescription)")
        exit(1)
    }
} else {
    printTable(windows)
}
#endif
