
func expectError(_ body: () throws -> Void) {
    do {
        try body()
        fatalError("Expected an error")
    } catch { }
}

final class FakeTarget: MoveTarget {
    var current = Position(x: 10, y: 20)
    var requested: Position?
    var readCount = 0
    var applyOnRead = 2
    var validationFails = false
    var writeFails = false
    var readFailsAfterWrite = false

    func validate() throws {
        if validationFails { throw ScriptError("Not movable / minimized / fullscreen") }
    }

    func position() throws -> Position {
        readCount += 1
        if requested != nil && readFailsAfterWrite { throw ScriptError("Window closed / timeout") }
        if let requested = requested, readCount >= applyOnRead { current = requested }
        return current
    }

    func setPosition(_ position: Position) throws {
        if writeFails { throw ScriptError("AX write failed") }
        requested = position
    }
}

let destination = Position(x: -300, y: 100)
var refreshRequests = PendingRefresh()
assert(refreshRequests.take() == nil)
refreshRequests.request(keepingStatus: true)
refreshRequests.request(keepingStatus: true)
assert(refreshRequests.take() == true)
assert(refreshRequests.take() == nil) // A completed batch must not loop forever.
refreshRequests.request(keepingStatus: true)
refreshRequests.request(keepingStatus: false)
refreshRequests.request(keepingStatus: true)
assert(refreshRequests.take() == false) // Explicit reload takes precedence in a batch.
assert(refreshRequests.take() == nil)
diagnostic("PASS: queued refresh requests, coalescing, status policy and draining")
let options = try parseArguments(["--json", "--y", "+100.25", "--move", "42", "--x", "-300.5"])
assert(options.json && options.windowId == 42 && options.position == Position(x: -300.5, y: 100.25))
let list = try parseArguments(["--onscreen", "--json"])
assert(list.onScreen && list.json && list.windowId == nil)
let help = try parseArguments(["--help"])
assert(help.help)

let commandList = try parseArguments(["list", "--json"])
assert(commandList.command == .list && commandList.json && commandList.windowId == nil)
for command in ["minimize", "restore"] {
    let state = try parseArguments([command, "13843", "--json"])
    assert(state.command.rawValue == command && state.windowId == 13843 && state.json)
    assert(state.position == nil)
}
let commandMove = try parseArguments(["move", "42", "--x", "-300.5", "--y", "+100.25"])
assert(commandMove.command == .move && commandMove.windowId == options.windowId && commandMove.position == options.position)
let stateJSON = try JSONEncoder().encode(WindowStateResult(windowId: 42, command: "restore", success: false))
let stateObject = try JSONSerialization.jsonObject(with: stateJSON) as! [String: Any]
assert(stateObject["success"] as? Bool == false && stateObject["windowId"] as? Int == 42)
diagnostic("PASS: CLI subcommands, legacy move compatibility, state result JSON")

let firstWindow = AXUIElementCreateApplication(111)
let secondWindow = AXUIElementCreateApplication(222)
let selected = try selectWindow(id: 42, from: [firstWindow, secondWindow]) {
    CFEqual($0, secondWindow) ? 42 : 10
}
assert(CFEqual(selected, secondWindow))
// Regression: restoring a minimized window must not depend on Core Graphics visibility.
let minimizedResolved = try resolveWindowByID(42, expectedPID: 222,
    queryOwner: { _ in throw ScriptError("Window omitted from Core Graphics") },
    queryWindows: { pid in
        assert(pid == 222)
        return [firstWindow, secondWindow]
    },
    readID: { CFEqual($0, secondWindow) ? 42 : 10 },
    readPID: { _ in 222 })
assert(CFEqual(minimizedResolved, secondWindow))
var ownerQueries = 0
let cliResolved = try resolveWindowByID(42, expectedPID: nil,
    queryOwner: { id in assert(id == 42); ownerQueries += 1; return 222 },
    queryWindows: { _ in [secondWindow] }, readID: { _ in 42 }, readPID: { _ in 222 })
assert(CFEqual(cliResolved, secondWindow) && ownerQueries == 1)
expectError {
    _ = try resolveWindowByID(42, expectedPID: 222,
        queryOwner: { _ in fatalError("Must not fall back to another process") },
        queryWindows: { _ in [] }, readID: { _ in 42 }, readPID: { _ in 222 })
}
expectError {
    _ = try resolveWindowByID(42, expectedPID: 222, queryOwner: { _ in 222 },
        queryWindows: { _ in [secondWindow] }, readID: { _ in 42 }, readPID: { _ in 333 })
}
diagnostic("PASS: minimized-window resolution without Core Graphics, CLI owner lookup, closed window and owner mismatch")
expectError { _ = try selectWindow(id: 42, from: [firstWindow]) { _ in nil } }
expectError { _ = try selectWindow(id: 42, from: [firstWindow, secondWindow]) { _ in 42 } }
expectError { _ = try loadWindowIDFunction(symbolName: "_TerminatorMissingAXSymbol_Test") }
// Checking permission is read-only. Never invoke a real movement in this suite.
if !AXIsProcessTrusted() {
    expectError { _ = try resolveWindow(42) }
}

let immediate = FakeTarget()
let (before, result) = try moveWindow(id: 42, to: destination, target: immediate)
assert(before == Position(x: 10, y: 20) && result.success && result.actualPosition == destination)

var elapsed: Double = 0
let delayed = FakeTarget()
delayed.applyOnRead = 4
let (_, delayedResult) = try moveWindow(id: 42, to: destination, target: delayed,
                                       now: { elapsed }, pause: { elapsed += $0 })
assert(delayedResult.success && elapsed > 0 && elapsed <= 1)

elapsed = 0
let constrained = FakeTarget()
constrained.applyOnRead = Int.max
let (_, constrainedResult) = try moveWindow(id: 42, to: destination, target: constrained,
                                           now: { elapsed }, pause: { elapsed += $0 })
assert(!constrainedResult.success && constrainedResult.actualPosition == Position(x: 10, y: 20))
assert(elapsed >= 1 && elapsed < 1.01 && constrained.readCount < 30)
assert(Position(x: -299, y: 99).isNear(destination))
assert(!Position(x: -298.9, y: 100).isNear(destination))

let invalidState = FakeTarget()
invalidState.validationFails = true
expectError { _ = try moveWindow(id: 42, to: destination, target: invalidState) }
assert(invalidState.requested == nil && invalidState.readCount == 0)
let writeFailure = FakeTarget()
writeFailure.writeFails = true
expectError { _ = try moveWindow(id: 42, to: destination, target: writeFailure) }
let readFailure = FakeTarget()
readFailure.readFailsAfterWrite = true
expectError { _ = try moveWindow(id: 42, to: destination, target: readFailure) }

func testWindow(id: UInt32, pid: Int32, onScreen: Bool = true) -> WindowInfo {
    WindowInfo(windowId: id, application: "Edytor", pid: pid, title: nil,
               bounds: WindowBounds(x: -300, y: 100, width: 800, height: 600),
               isOnScreen: onScreen, monitor: nil)
}
var model = WindowListModel(ownPID: 900)
assert(!model.onlyOnScreen && model.hideUnavailable)
model.setFilter(true)
model.setHideUnavailable(false)
let visible = testWindow(id: 1, pid: 100)
let hidden = testWindow(id: 2, pid: 100, onScreen: false)
model.update([visible, hidden, testWindow(id: 3, pid: 900)])
assert(model.visibleWindows.count == 1) // Default filter and own-window exclusion.
model.select(visible)
model.update([visible, hidden])
assert(model.selectedWindow?.windowId == 1)
model.setFilter(false)
assert(model.visibleWindows.count == 2)
model.select(hidden)
model.setFilter(true)
assert(model.selected == nil) // A filtered-out window cannot remain a move target.
model.select(visible)
model.update([testWindow(id: 1, pid: 200)])
assert(model.selected == nil) // Reused ID with a different process loses selection.
model.select(testWindow(id: 1, pid: 200))
model.update([])
assert(model.selected == nil && model.visibleWindows.isEmpty)
assert(positionFromFields(x: " -300.5 ", y: "+100") == Position(x: -300.5, y: 100))
for invalid in ["", "-", "NaN", "inf", "-inf", "1,5", "1e999"] {
    assert(positionFromFields(x: invalid, y: "0") == nil)
    assert(positionFromFields(x: "0", y: invalid) == nil)
}
try validateWindowOwner(actualPID: 100, expectedPID: 100)
try validateWindowOwner(actualPID: 100, expectedPID: nil)
expectError { try validateWindowOwner(actualPID: 200, expectedPID: 100) }

let rightScreen = DisplayInfo(monitor: MonitorInfo(id: 5, name: "Prawy"),
                              bounds: CGRect(x: 1920, y: 0, width: 1600, height: 1000),
                              workBounds: CGRect(x: 1920, y: 25, width: 1600, height: 925))
let normalSize = WindowBounds(x: 10, y: 20, width: 800, height: 600)
let centered = try centeredPosition(window: normalSize, on: rightScreen)
assert(centered == Position(x: 2320, y: 187.5))
let leftScreen = DisplayInfo(monitor: MonitorInfo(id: 6, name: "Lewy"),
                             bounds: CGRect(x: -1600, y: -100, width: 1600, height: 1000))
let onLeft = try centeredPosition(window: normalSize, on: leftScreen)
assert(onLeft == Position(x: -1200, y: 100))
let upperScreen = DisplayInfo(monitor: MonitorInfo(id: 7, name: "Górny"),
                              bounds: CGRect(x: 0, y: -1000, width: 1600, height: 1000))
let onUpper = try centeredPosition(window: normalSize, on: upperScreen)
assert(onUpper == Position(x: 400, y: -800))
let oversized = try centeredPosition(window: WindowBounds(x: 0, y: 0, width: 2000, height: 1200), on: rightScreen)
assert(oversized == Position(x: 1920, y: 25))
let work = quartzWorkBounds(displayBounds: CGRect(x: -1600, y: -100, width: 1600, height: 1000),
                            frame: CGRect(x: -1600, y: 180, width: 1600, height: 1000),
                            visibleFrame: CGRect(x: -1560, y: 180, width: 1560, height: 975))
assert(work == CGRect(x: -1560, y: -75, width: 1560, height: 975))
expectError { _ = try centeredPosition(window: WindowBounds(x: 0, y: 0, width: 0, height: 100), on: rightScreen) }
let transferTarget = FakeTarget()
let (_, transferResult) = try moveWindow(id: 42, to: centered, target: transferTarget)
assert(transferResult.success && transferResult.actualPosition == centered)
diagnostic("PASS: monitor transfer, left/upper screens, usable area conversion, oversized windows, zero-size rejection")

let stateWindows = [visible, hidden, testWindow(id: 3, pid: 200)]
var queriedPIDs: [Int32] = []
let minimizedStates = readMinimizedStates(windows: stateWindows, isTrusted: { true }) { pid in
    queriedPIDs.append(pid)
    if pid == 200 { return nil } // An unresponsive app does not break other rows.
    return [MinimizationObservation(windowId: 1, minimized: true),
            MinimizationObservation(windowId: 2, minimized: false),
            MinimizationObservation(windowId: 999, minimized: true)]
}
assert(queriedPIDs == [100, 200]) // Query each process only once.
model.update(stateWindows, minimizedStates: minimizedStates)
assert(model.minimizationLabel(for: visible) == "tak")
assert(model.minimizationLabel(for: hidden) == "nie") // Offscreen is not minimized.
assert(model.minimizationLabel(for: testWindow(id: 3, pid: 200)) == "niedostępne")
assert(model.minimizationLabel(for: testWindow(id: 1, pid: 200)) == "niedostępne")
let untrustedStates = readMinimizedStates(windows: stateWindows, isTrusted: { false }) { _ in
    fatalError("No Accessibility calls without permission")
}
assert(untrustedStates.isEmpty)
let ambiguousStates = readMinimizedStates(windows: [visible], isTrusted: { true }) { _ in
    [MinimizationObservation(windowId: 1, minimized: true),
     MinimizationObservation(windowId: 1, minimized: false)]
}
assert(ambiguousStates.isEmpty)
model.update(stateWindows)
assert(model.minimizationLabel(for: visible) == "niedostępne") // No stale state after refresh.
assert(!model.hideUnavailable && model.visibleWindows.count == 2)
model.setFilter(false)
model.update(stateWindows, minimizedStates: minimizedStates)
model.setHideUnavailable(true)
assert(model.visibleWindows.map(\.windowId) == [1, 2]) // Keep both true and false.
model.setFilter(true)
assert(model.visibleWindows.map(\.windowId) == [1])
model.select(visible)
model.update(stateWindows)
assert(model.visibleWindows.isEmpty && model.selected == nil)
model.setHideUnavailable(false)
assert(model.visibleWindows.count == 2) // Turning the filter off reveals unknown states again.
diagnostic("PASS: minimized state, missing permission, PID isolation, offscreen state, per-process queries, failed/ambiguous reads")

try writeJSON(result)
diagnostic("PASS: app field validation, filtering, own windows, selection preservation, closed window and owner changes")
diagnostic("PASS: parsing, exact ID, ambiguous/missing ID, missing symbol, permission, immediate/delayed movement, constraints, tolerance, AX errors")
