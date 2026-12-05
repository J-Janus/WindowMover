import Foundation

struct LauncherEntry: Codable {
    enum Kind: String, Codable { case application, script }
    let id: UUID
    let kind: Kind
    let name: String
    let value: String

    init(kind: Kind, name: String, value: String) {
        id = UUID()
        self.kind = kind
        self.name = name
        self.value = value
    }

    var displayName: String {
        kind == .application ? FileManager.default.displayName(atPath: value) : name
    }

    static func decodeSaved(_ data: Data?, legacyPaths: [String]) -> [LauncherEntry] {
        if let data = data, let entries = try? JSONDecoder().decode([LauncherEntry].self, from: data) {
            return entries
        }
        return legacyPaths.map { LauncherEntry(kind: .application, name: "", value: $0) }
    }
}

// Used only on the main thread. Multiple requests during one operation collapse into one refresh.
struct PendingRefresh {
    private var keepingStatus: Bool?

    mutating func request(keepingStatus: Bool) {
        self.keepingStatus = (self.keepingStatus ?? true) && keepingStatus
    }

    mutating func take() -> Bool? {
        defer { keepingStatus = nil }
        return keepingStatus
    }
}

struct WindowKey: Hashable {
    let id: UInt32
    let pid: Int32

    init(_ window: WindowInfo) {
        id = window.windowId
        pid = window.pid
    }

    init(id: UInt32, pid: Int32) {
        self.id = id
        self.pid = pid
    }
}

struct WindowListModel {
    private(set) var windows: [WindowInfo] = []
    private(set) var selected: WindowKey?
    private(set) var minimizedStates: [WindowKey: Bool] = [:]
    var onlyOnScreen = false
    private(set) var hideUnavailable = true
    let ownPID: Int32

    var visibleWindows: [WindowInfo] {
        windows.filter {
            $0.pid != ownPID && (!onlyOnScreen || $0.isOnScreen)
                && (!hideUnavailable || minimizedStates[WindowKey($0)] != nil)
        }
    }

    var selectedWindow: WindowInfo? {
        visibleWindows.first { WindowKey($0) == selected }
    }

    mutating func update(_ windows: [WindowInfo], minimizedStates: [WindowKey: Bool] = [:]) {
        self.windows = windows
        self.minimizedStates = minimizedStates
        if selectedWindow == nil { selected = nil }
    }

    func minimizationLabel(for window: WindowInfo) -> String {
        guard let minimized = minimizedStates[WindowKey(window)] else { return "niedostępne" }
        return minimized ? "tak" : "nie"
    }

    mutating func select(_ window: WindowInfo?) {
        selected = window.map(WindowKey.init)
    }

    mutating func setFilter(_ onlyOnScreen: Bool) {
        self.onlyOnScreen = onlyOnScreen
        if selectedWindow == nil { selected = nil }
    }

    mutating func setHideUnavailable(_ enabled: Bool) {
        hideUnavailable = enabled
        if selectedWindow == nil { selected = nil }
    }
}

func positionFromFields(x: String, y: String) -> Position? {
    guard let x = Double(x.trimmingCharacters(in: .whitespacesAndNewlines)),
          let y = Double(y.trimmingCharacters(in: .whitespacesAndNewlines)),
          x.isFinite, y.isFinite else { return nil }
    return Position(x: x, y: y)
}

func centeredPosition(window: WindowBounds, on display: DisplayInfo) throws -> Position {
    let area = display.workBounds
    guard window.width.isFinite, window.height.isFinite, window.width > 0, window.height > 0,
          !area.isEmpty, !area.isNull, !area.isInfinite else {
        throw ScriptError("Nie można ustalić położenia: niepoprawny rozmiar okna lub obszar monitora.")
    }
    // Oversized windows keep their size; anchor the top-left corner in the usable area.
    return Position(x: max(area.minX, area.midX - window.width / 2),
                    y: max(area.minY, area.midY - window.height / 2))
}
