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

struct WindowConfiguration: Codable {
    let id: UUID
    var name: String
    var items: [ConfigurationItem]

    init(id: UUID = UUID(), name: String, items: [ConfigurationItem]) {
        self.id = id
        self.name = name
        self.items = items
    }
}

struct ConfigurationItem: Codable {
    enum Mode: String, Codable { case normal, maximized }
    let id: UUID
    let launcher: LauncherEntry
    let targetApplicationPath: String
    let monitorPosition: Int
    let mode: Mode
    let titleContains: String

    init(id: UUID = UUID(), launcher: LauncherEntry, targetApplicationPath: String,
         monitorPosition: Int, mode: Mode, titleContains: String = "") {
        self.id = id
        self.launcher = launcher
        self.targetApplicationPath = targetApplicationPath
        self.monitorPosition = monitorPosition
        self.mode = mode
        self.titleContains = titleContains
    }
}

func configurationLauncherChoices(_ available: [LauncherEntry], saved: LauncherEntry?) -> [LauncherEntry] {
    guard let saved = saved, !available.contains(where: { $0.id == saved.id }) else { return available }
    return available + [saved]
}

func configurationAssignmentIDsToKeep(previous: WindowConfiguration, updated: WindowConfiguration) -> Set<UUID> {
    Set(updated.items.compactMap { item in
        guard let old = previous.items.first(where: { $0.id == item.id }),
              old.launcher.kind == item.launcher.kind, old.launcher.value == item.launcher.value,
              old.targetApplicationPath == item.targetApplicationPath,
              old.titleContains == item.titleContains else { return nil }
        return item.id // Geometry changes preserve the same assigned window; target changes do not.
    })
}

func configurationWindowCandidate(_ windows: [WindowInfo], before: Set<WindowKey>,
                                  titleContains: String, allowExisting: Bool,
                                  excluded: Set<WindowKey> = []) -> WindowInfo? {
    let candidates = windows.filter {
        !excluded.contains(WindowKey($0)) && (titleContains.isEmpty ||
            ($0.title?.localizedCaseInsensitiveContains(titleContains) ?? false))
    }
    let newWindows = candidates.filter { !before.contains(WindowKey($0)) }
    if newWindows.count == 1 { return newWindows[0] }
    if newWindows.isEmpty, allowExisting, candidates.count == 1 { return candidates[0] }
    return nil // Never pick an arbitrary window when several match.
}

func configurationFrame(on display: DisplayInfo, mode: ConfigurationItem.Mode) throws -> WindowBounds {
    let area = display.workBounds
    guard !area.isEmpty, !area.isNull, !area.isInfinite else {
        throw ScriptError("The monitor has no usable area.")
    }
    let scale = mode == .maximized ? 1.0 : 0.7
    let width = area.width * scale
    let height = area.height * scale
    return WindowBounds(x: area.midX - width / 2, y: area.midY - height / 2,
                        width: width, height: height)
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

struct WindowTableSelectionRequest {
    let preferred: WindowKey?
    let fallbackRow: Int?

    init(preferred: WindowKey?, fallbackRow: Int? = nil) {
        self.preferred = preferred
        self.fallbackRow = fallbackRow
    }

    static func afterClosing(row: Int, windows: [WindowInfo]) -> WindowTableSelectionRequest {
        let previousRow = max(0, row - 1)
        let previous = row > 0 && windows.indices.contains(previousRow) ? WindowKey(windows[previousRow]) : nil
        return WindowTableSelectionRequest(preferred: previous, fallbackRow: previousRow)
    }

    func index(in windows: [WindowInfo]) -> Int? {
        if let preferred = preferred, let index = windows.firstIndex(where: { WindowKey($0) == preferred }) {
            return index
        }
        guard let fallbackRow = fallbackRow, !windows.isEmpty else { return nil }
        return min(max(0, fallbackRow), windows.count - 1)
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
        guard let minimized = minimizedStates[WindowKey(window)] else { return "unavailable" }
        return minimized ? "yes" : "no"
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
        throw ScriptError("Could not determine the position: invalid window size or monitor area.")
    }
    // Oversized windows keep their size; anchor the top-left corner in the usable area.
    return Position(x: max(area.minX, area.midX - window.width / 2),
                    y: max(area.minY, area.midY - window.height / 2))
}
