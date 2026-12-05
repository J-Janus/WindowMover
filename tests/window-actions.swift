
final class FakeStateTarget: WindowStateTarget {
    var frame = WindowBounds(x: -1200, y: 100, width: 800, height: 600)
    var minimized = false
    var resizeAllowed = true
    var minimizeAllowed = true
    var fullScreen = false
    var constrainSize = false
    var rejectSize = false
    var minimizedReads = 0
    var applyMinimizeAfter = 0
    var minimizeRequested: Bool?
    var minimizedReadFailures: [Int: AXError] = [:]
    var failureAfterWrite: AXError?
    var writes: [String] = []

    func validate() throws {
        if minimized || fullScreen { throw ScriptError("Window minimized or fullscreen") }
    }
    func position() throws -> Position { Position(x: frame.x, y: frame.y) }
    func setPosition(_ position: Position) throws {
        writes.append("position")
        frame = WindowBounds(x: position.x, y: position.y, width: frame.width, height: frame.height)
    }
    func bounds() throws -> WindowBounds { frame }
    func validateResize() throws {
        if !resizeAllowed { throw ScriptError("Size unsupported") }
    }
    func setSize(width: Double, height: Double) throws {
        writes.append("size")
        if rejectSize { throw ScriptError("AX write error") }
        if !constrainSize { frame = WindowBounds(x: frame.x, y: frame.y, width: width, height: height) }
    }
    func validateMinimization() throws {
        if !minimizeAllowed || fullScreen { throw ScriptError("Cannot minimize") }
    }
    func isMinimized() throws -> Bool {
        minimizedReads += 1
        if let error = minimizedReadFailures[minimizedReads] ?? (minimizeRequested != nil ? failureAfterWrite : nil) {
            throw AccessibilityReadError(attribute: "AXMinimized", code: error)
        }
        if let requested = minimizeRequested, minimizedReads >= applyMinimizeAfter { minimized = requested }
        return minimized
    }
    func setMinimized(_ minimized: Bool) throws {
        writes.append(minimized ? "minimized" : "restored")
        minimizeRequested = minimized
    }
}

let actionDisplays = [
    DisplayInfo(monitor: MonitorInfo(id: 1, name: "Główny"),
                bounds: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                workBounds: CGRect(x: 0, y: 25, width: 1920, height: 1000)),
    DisplayInfo(monitor: MonitorInfo(id: 2, name: "Lewy"),
                bounds: CGRect(x: -1600, y: 0, width: 1600, height: 1000),
                workBounds: CGRect(x: -1560, y: 25, width: 1560, height: 975)),
    DisplayInfo(monitor: MonitorInfo(id: 3, name: "Górny"),
                bounds: CGRect(x: 0, y: -1000, width: 1600, height: 1000),
                workBounds: CGRect(x: 0, y: -975, width: 1600, height: 925))
]
let maxTarget = FakeStateTarget()
let maximizedState = try maximizeWindow(target: maxTarget, displays: actionDisplays)
assert(maximizedState.success && maximizedState.monitor.id == 2)
assert(maximizedState.actual.isNear(WindowBounds(x: -1560, y: 25, width: 1560, height: 975)))
assert(maxTarget.writes == ["position", "size", "position"])
assert(!maxTarget.minimized && !maxTarget.fullScreen)
let aboveTarget = FakeStateTarget()
aboveTarget.frame = WindowBounds(x: 100, y: -800, width: 800, height: 600)
let aboveResult = try maximizeWindow(target: aboveTarget, displays: actionDisplays)
assert(aboveResult.success && aboveResult.monitor.id == 3 && aboveResult.actual.y == -975)
let spanningTarget = FakeStateTarget()
spanningTarget.frame = WindowBounds(x: -600, y: 50, width: 800, height: 600)
let spanningResult = try maximizeWindow(target: spanningTarget, displays: actionDisplays)
assert(spanningResult.monitor.id == 2) // Largest intersection wins.
let noDisplay = FakeStateTarget()
expectError { _ = try maximizeWindow(target: noDisplay, displays: []) }
assert(noDisplay.writes.isEmpty)
let offscreen = FakeStateTarget()
offscreen.frame = WindowBounds(x: 10000, y: 10000, width: 800, height: 600)
expectError { _ = try maximizeWindow(target: offscreen, displays: actionDisplays) }
assert(offscreen.writes.isEmpty)
let unsupportedSize = FakeStateTarget()
unsupportedSize.resizeAllowed = false
expectError { _ = try maximizeWindow(target: unsupportedSize, displays: actionDisplays) }
assert(unsupportedSize.writes.isEmpty)
for state in ["minimized", "fullscreen"] {
    let blocked = FakeStateTarget()
    blocked.minimized = state == "minimized"
    blocked.fullScreen = state == "fullscreen"
    expectError { _ = try maximizeWindow(target: blocked, displays: actionDisplays) }
    assert(blocked.writes.isEmpty)
}
var actionClock: Double = 0
let limitedSize = FakeStateTarget()
limitedSize.constrainSize = true
let limitedResult = try maximizeWindow(target: limitedSize, displays: actionDisplays,
                                      now: { actionClock }, pause: { actionClock += $0 })
assert(!limitedResult.success && limitedResult.actual.width == 800 && actionClock >= 1)
let failedSize = FakeStateTarget()
failedSize.rejectSize = true
expectError { _ = try maximizeWindow(target: failedSize, displays: actionDisplays) }
assert(failedSize.writes == ["position", "size"])
let minTarget = FakeStateTarget()
let originalMinFrame = minTarget.frame
let minSuccess = try minimizeWindow(target: minTarget)
assert(minSuccess && minTarget.writes == ["minimized"] && minTarget.frame.isNear(originalMinFrame))
let alreadyMinimized = FakeStateTarget()
alreadyMinimized.minimized = true
let alreadySuccess = try minimizeWindow(target: alreadyMinimized)
assert(alreadySuccess && alreadyMinimized.writes.isEmpty)
let unsupportedMinimize = FakeStateTarget()
unsupportedMinimize.minimizeAllowed = false
expectError { _ = try minimizeWindow(target: unsupportedMinimize) }
assert(unsupportedMinimize.writes.isEmpty)
let fullScreenMinimize = FakeStateTarget()
fullScreenMinimize.fullScreen = true
expectError { _ = try minimizeWindow(target: fullScreenMinimize) }
assert(fullScreenMinimize.writes.isEmpty)
actionClock = 0
let delayedMinimize = FakeStateTarget()
delayedMinimize.applyMinimizeAfter = 4
let delayedMinSuccess = try minimizeWindow(target: delayedMinimize,
                                          now: { actionClock }, pause: { actionClock += $0 })
assert(delayedMinSuccess && actionClock > 0 && actionClock < 1)
actionClock = 0
let rejectedMinimize = FakeStateTarget()
rejectedMinimize.applyMinimizeAfter = Int.max
let rejectedMinSuccess = try minimizeWindow(target: rejectedMinimize,
                                           now: { actionClock }, pause: { actionClock += $0 })
assert(!rejectedMinSuccess && actionClock >= 1)
diagnostic("PASS: maximize on current monitor, usable areas, spanning/upper screens, size limits, preflight errors, minimization and timeout")

let restoreTarget = FakeStateTarget()
restoreTarget.minimized = true
let originalRestoreFrame = restoreTarget.frame
let restoreSuccess = try restoreWindow(target: restoreTarget)
assert(restoreSuccess && !restoreTarget.minimized && restoreTarget.writes == ["restored"])
assert(restoreTarget.frame.isNear(originalRestoreFrame))
let visibleRestoreTarget = FakeStateTarget()
let visibleRestoreSuccess = try restoreWindow(target: visibleRestoreTarget)
assert(visibleRestoreSuccess && visibleRestoreTarget.writes.isEmpty)
actionClock = 0
let delayedRestoreTarget = FakeStateTarget()
delayedRestoreTarget.minimized = true
delayedRestoreTarget.applyMinimizeAfter = 4
let delayedRestoreSuccess = try restoreWindow(target: delayedRestoreTarget,
                                              now: { actionClock }, pause: { actionClock += $0 })
assert(delayedRestoreSuccess && actionClock > 0 && actionClock < 1)
actionClock = 0
let rejectedRestoreTarget = FakeStateTarget()
rejectedRestoreTarget.minimized = true
rejectedRestoreTarget.applyMinimizeAfter = Int.max
let rejectedRestoreSuccess = try restoreWindow(target: rejectedRestoreTarget,
                                               now: { actionClock }, pause: { actionClock += $0 })
assert(!rejectedRestoreSuccess && rejectedRestoreTarget.minimized && actionClock >= 1)
let unsupportedRestoreTarget = FakeStateTarget()
unsupportedRestoreTarget.minimized = true
unsupportedRestoreTarget.minimizeAllowed = false
expectError { _ = try restoreWindow(target: unsupportedRestoreTarget) }
assert(unsupportedRestoreTarget.writes.isEmpty)
diagnostic("PASS: restore from Dock, frame preservation, already restored, delayed restoration, timeout, unsupported operation")

for restoring in [false, true] {
    actionClock = 0
    let animatingTarget = FakeStateTarget()
    animatingTarget.minimized = restoring
    animatingTarget.minimizedReadFailures = [1: .cannotComplete, 3: .cannotComplete, 4: .cannotComplete]
    let confirmed = try restoring
        ? restoreWindow(target: animatingTarget, now: { actionClock }, pause: { actionClock += $0 })
        : minimizeWindow(target: animatingTarget, now: { actionClock }, pause: { actionClock += $0 })
    assert(confirmed && animatingTarget.minimized == !restoring)
    assert(animatingTarget.writes == [restoring ? "restored" : "minimized"])
    assert(actionClock > 0 && actionClock < 1)
}
actionClock = 0
let unconfirmedTarget = FakeStateTarget()
unconfirmedTarget.failureAfterWrite = .cannotComplete
let unconfirmedResult = try minimizeWindow(target: unconfirmedTarget,
                                           now: { actionClock }, pause: { actionClock += $0 })
assert(!unconfirmedResult && actionClock >= 1.5 && actionClock < 1.6)
assert(unconfirmedTarget.writes == ["minimized"])
let invalidatedTarget = FakeStateTarget()
invalidatedTarget.failureAfterWrite = .invalidUIElement
expectError { _ = try minimizeWindow(target: invalidatedTarget) }
assert(invalidatedTarget.writes == ["minimized"])
actionClock = 0
let unavailableBeforeAction = FakeStateTarget()
unavailableBeforeAction.minimizedReadFailures = Dictionary(uniqueKeysWithValues: (1...30).map { ($0, AXError.cannotComplete) })
expectError {
    _ = try minimizeWindow(target: unavailableBeforeAction,
                           now: { actionClock }, pause: { actionClock += $0 })
}
assert(unavailableBeforeAction.writes.isEmpty && actionClock >= 0.75 && actionClock < 0.85)
diagnostic("PASS: transient AXMinimized failures before/after action, no repeated writes, bounded retries, permanent errors preserved")
