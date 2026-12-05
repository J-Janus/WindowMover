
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
    DisplayInfo(monitor: MonitorInfo(id: 1, name: "Primary"),
                bounds: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                workBounds: CGRect(x: 0, y: 25, width: 1920, height: 1000)),
    DisplayInfo(monitor: MonitorInfo(id: 2, name: "Left"),
                bounds: CGRect(x: -1600, y: 0, width: 1600, height: 1000),
                workBounds: CGRect(x: -1560, y: 25, width: 1560, height: 975)),
    DisplayInfo(monitor: MonitorInfo(id: 3, name: "Upper"),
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

let normalFrame = WindowBounds(x: -1100, y: 120, width: 850, height: 620)
let normalizingTarget = FakeStateTarget()
normalizingTarget.frame = WindowBounds(x: -1920, y: 25, width: 1920, height: 1000)
let normalized = try restoreWindowFrame(normalFrame, target: normalizingTarget)
assert(normalized && normalizingTarget.frame.isNear(normalFrame))
assert(normalizingTarget.writes == ["size", "position"])
let constrainedNormalizingTarget = FakeStateTarget()
constrainedNormalizingTarget.constrainSize = true
var normalizationClock = 0.0
let constrainedNormalized = try restoreWindowFrame(normalFrame, target: constrainedNormalizingTarget,
                                                   now: { normalizationClock }, pause: { normalizationClock += $0 })
assert(!constrainedNormalized && normalizationClock >= 1 && normalizationClock < 1.1)
let unsupportedNormalizingTarget = FakeStateTarget()
unsupportedNormalizingTarget.resizeAllowed = false
expectError { _ = try restoreWindowFrame(normalFrame, target: unsupportedNormalizingTarget) }
assert(unsupportedNormalizingTarget.writes.isEmpty)
let minimizedNormalizingTarget = FakeStateTarget()
minimizedNormalizingTarget.minimized = true
expectError { _ = try restoreWindowFrame(normalFrame, target: minimizedNormalizingTarget) }
assert(minimizedNormalizingTarget.writes.isEmpty)
let invalidNormalizingTarget = FakeStateTarget()
expectError {
    _ = try restoreWindowFrame(WindowBounds(x: 0, y: 0, width: -1, height: 600), target: invalidNormalizingTarget)
}
assert(invalidNormalizingTarget.writes.isEmpty)
diagnostic("PASS: normalization restores saved frame, reports size constraints, rejects invalid/minimized/unsupported windows before writes")

var closePresses = 0
var closeReads = 0
var closeClock = 0.0
let delayedClose = try sendCloseRequest(press: {
    closePresses += 1
    return .cannotComplete
}, isWindowPresent: {
    closeReads += 1
    return closeReads < 3
}, now: { closeClock }, pause: { closeClock += $0 })
assert(delayedClose == .closed && closePresses == 1 && closeReads == 3)
for present: Bool? in [true, nil] {
    closePresses = 0
    closeClock = 0
    let pendingClose = try sendCloseRequest(press: {
        closePresses += 1
        return .cannotComplete
    }, isWindowPresent: { present }, now: { closeClock }, pause: { closeClock += $0 })
    assert(pendingClose == .unconfirmed && closePresses == 1)
    assert(closeClock >= 1 && closeClock < 1.1)
}
let acceptedClose = try sendCloseRequest(press: { .success }, isWindowPresent: {
    fatalError("An acknowledged request need not probe window state")
})
assert(acceptedClose == .submitted)
for error: AXError in [.actionUnsupported, .invalidUIElement, .apiDisabled] {
    closePresses = 0
    expectError {
        _ = try sendCloseRequest(press: {
            closePresses += 1
            return error
        }, isWindowPresent: { fatalError("Permanent errors must be reported") })
    }
    assert(closePresses == 1)
}
diagnostic("PASS: close timeout, delayed disappearance, unconfirmed state, no repeated close, permanent errors")

let migratedLaunchers = LauncherEntry.decodeSaved(nil, legacyPaths: ["/Applications/Visual Studio Code.app"])
assert(migratedLaunchers.count == 1 && migratedLaunchers[0].kind == .application)
assert(migratedLaunchers[0].value == "/Applications/Visual Studio Code.app")
let savedScript = LauncherEntry(kind: .script, name: "VS Code — folder", value: "open -a \"Visual Studio Code\" \"/x/y/z\"")
let mixedLaunchers = migratedLaunchers + [savedScript]
let encodedLaunchers = try JSONEncoder().encode(mixedLaunchers)
let decodedLaunchers = LauncherEntry.decodeSaved(encodedLaunchers, legacyPaths: [])
assert(decodedLaunchers.map(\.id) == mixedLaunchers.map(\.id))
assert(decodedLaunchers[1].kind == .script && decodedLaunchers[1].name == savedScript.name)
assert(decodedLaunchers[1].value == savedScript.value)
let emptyLaunchers = LauncherEntry.decodeSaved(try JSONEncoder().encode([LauncherEntry]()), legacyPaths: ["/old.app"])
assert(emptyLaunchers.isEmpty) // Removing every entry must not resurrect the legacy application list.
let successfulScript = try runLauncherScript("printf '%s' 'folder with spaces /x/y/z'")
assert(successfulScript.exitCode == 0 && successfulScript.output == "folder with spaces /x/y/z")
let failedScript = try runLauncherScript("printf 'out'; printf 'err' >&2; exit 7")
assert(failedScript.exitCode == 7 && failedScript.output.contains("out") && failedScript.output.contains("err"))
let verboseScript = try runLauncherScript("/usr/bin/yes x | /usr/bin/head -c 20000")
assert(verboseScript.exitCode == 0 && verboseScript.output.utf8.count == 8192)
diagnostic("PASS: launcher migration, saved script commands and IDs, empty list, quoted arguments, script exit status and bounded output")

let finderEnvironment = launcherScriptEnvironment(["PATH": "/usr/bin:/bin", "LAUNCHER_TEST": "preserved"])
let finderPaths = finderEnvironment["PATH"]!.split(separator: ":").map(String.init)
assert(finderPaths.contains("/usr/local/bin") && finderPaths.contains("/opt/homebrew/bin"))
assert(finderEnvironment["LAUNCHER_TEST"] == "preserved")
let customEnvironment = launcherScriptEnvironment(["PATH": "/custom/bin:/usr/local/bin"])
assert(customEnvironment["PATH"]!.hasPrefix("/custom/bin:/usr/local/bin:"))
assert(customEnvironment["PATH"]!.components(separatedBy: "/usr/local/bin").count == 2)
let finderScript = try runLauncherScript("case :$PATH: in *:/usr/local/bin:*) printf 'found';; *) exit 1;; esac",
                                        environment: ["PATH": "/usr/bin:/bin"])
assert(finderScript.exitCode == 0 && finderScript.output == "found")
diagnostic("PASS: script PATH from Finder, standard CLI directories, inherited environment and custom PATH precedence")

let configurationNormal = try configurationFrame(on: actionDisplays[1], mode: .normal)
let configurationMaximum = try configurationFrame(on: actionDisplays[1], mode: .maximized)
assert(abs(configurationNormal.width - actionDisplays[1].workBounds.width * 0.7) < 0.001)
assert(abs(configurationNormal.height - actionDisplays[1].workBounds.height * 0.7) < 0.001)
assert(abs(configurationNormal.x + configurationNormal.width / 2 - actionDisplays[1].workBounds.midX) < 0.001)
assert(configurationMaximum.x == actionDisplays[1].workBounds.minX)
assert(configurationMaximum.y == actionDisplays[1].workBounds.minY)
assert(configurationMaximum.width == actionDisplays[1].workBounds.width)
let layoutItem = ConfigurationItem(launcher: savedScript,
    targetApplicationPath: "/Applications/Visual Studio Code.app", monitorPosition: 2, mode: .normal, titleContains: "addon_wow")
let workspaceConfiguration = WindowConfiguration(name: "Work", items: [layoutItem])
let storedConfiguration = try JSONDecoder().decode(WindowConfiguration.self, from: JSONEncoder().encode(workspaceConfiguration))
assert(storedConfiguration.id == workspaceConfiguration.id && storedConfiguration.items[0].id == layoutItem.id)
assert(storedConfiguration.items[0].monitorPosition == 2 && storedConfiguration.items[0].titleContains == "addon_wow")
assert(storedConfiguration.items[0].launcher.value == savedScript.value)
func layoutWindow(_ id: UInt32, pid: Int32 = 123, title: String = "addon_wow") -> WindowInfo {
    WindowInfo(windowId: id, application: "Code", pid: pid, title: title,
               bounds: normalFrame, isOnScreen: true, monitor: nil)
}
let oldLayoutWindow = layoutWindow(800)
let newLayoutWindow = layoutWindow(801)
let layoutBefore = Set([WindowKey(oldLayoutWindow)])
assert(configurationWindowCandidate([oldLayoutWindow, newLayoutWindow], before: layoutBefore,
    titleContains: "addon_wow", allowExisting: false)?.windowId == 801)
assert(configurationWindowCandidate([oldLayoutWindow], before: layoutBefore,
    titleContains: "ADDON_WOW", allowExisting: false) == nil)
assert(configurationWindowCandidate([oldLayoutWindow], before: layoutBefore,
    titleContains: "ADDON_WOW", allowExisting: true)?.windowId == 800)
assert(configurationWindowCandidate([oldLayoutWindow, newLayoutWindow], before: [],
    titleContains: "", allowExisting: true) == nil)
assert(configurationWindowCandidate([oldLayoutWindow], before: [], titleContains: "other folder", allowExisting: true) == nil)
assert(configurationWindowCandidate([oldLayoutWindow], before: [], titleContains: "", allowExisting: true,
    excluded: [WindowKey(oldLayoutWindow)]) == nil)
let assignedKey = WindowKey(oldLayoutWindow)
let unrelatedKey = WindowKey(layoutWindow(999))
var closeConfigurationCalls: [WindowKey] = []
let scopedClose = closeConfigurationWindowKeys([assignedKey], isPresent: { _ in true }, requestClose: {
    closeConfigurationCalls.append($0)
    return .closed
}, pause: { _ in })
assert(scopedClose.remaining.isEmpty && scopedClose.issues.isEmpty)
assert(closeConfigurationCalls == [assignedKey] && !closeConfigurationCalls.contains(unrelatedKey))
let ambiguousClose = closeConfigurationWindowKeys([assignedKey], isPresent: { _ in nil }, requestClose: { _ in
    fatalError("An unverified window must never receive close")
}, pause: { _ in })
assert(ambiguousClose.remaining == [assignedKey] && ambiguousClose.issues.count == 1)
let alreadyClosed = closeConfigurationWindowKeys([assignedKey], isPresent: { _ in false }, requestClose: { _ in
    fatalError("A disappeared window must not receive close")
}, pause: { _ in })
assert(alreadyClosed.remaining.isEmpty)
let waitingForSave = closeConfigurationWindowKeys([assignedKey], isPresent: { _ in true }, requestClose: { _ in .submitted }, pause: { _ in })
assert(waitingForSave.remaining == [assignedKey] && !waitingForSave.issues.isEmpty)
diagnostic("PASS: configuration persistence, normal/maximized layout, unique window matching, reserved windows, scoped close, save dialogs and unknown identity")

let preflightRunner = ConfigurationRunner()
var preflightOutcome: ConfigurationOutcome?
preflightRunner.run(workspaceConfiguration, displays: [actionDisplays[0]], existing: [:], excluded: [],
    progress: { _ in fatalError("A missing monitor must be rejected before starting any item") },
    completion: { preflightOutcome = $0 })
let preflightDeadline = Date(timeIntervalSinceNow: 3)
while preflightOutcome == nil && Date() < preflightDeadline {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
}
assert(preflightOutcome?.error == true && preflightOutcome?.assignments.isEmpty == true)
assert(preflightOutcome?.message.contains("No monitor at position 2") == true)
let invalidTargetItem = ConfigurationItem(launcher: savedScript, targetApplicationPath: "/does-not-exist.app",
                                          monitorPosition: 1, mode: .normal)
preflightOutcome = nil
preflightRunner.run(WindowConfiguration(name: "Missing application", items: [invalidTargetItem]),
    displays: [actionDisplays[0]], existing: [:], excluded: [],
    progress: { _ in fatalError("An invalid target app must be rejected before executing scripts") },
    completion: { preflightOutcome = $0 })
let targetDeadline = Date(timeIntervalSinceNow: 3)
while preflightOutcome == nil && Date() < targetDeadline {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
}
assert(preflightOutcome?.error == true && preflightOutcome?.message.contains("Target application not found") == true)
diagnostic("PASS: configuration preflight rejects missing monitors and invalid target applications before any launch")

let sameNameScriptA = LauncherEntry(kind: .script, name: "Projekt", value: "code /project-a")
let sameNameScriptB = LauncherEntry(kind: .script, name: "Projekt", value: "code /project-b")
let launcherChoices = configurationLauncherChoices([sameNameScriptA, sameNameScriptB], saved: nil)
assert(launcherChoices.map(\.id) == [sameNameScriptA.id, sameNameScriptB.id])
let savedChoice = configurationLauncherChoices([sameNameScriptA], saved: sameNameScriptB)
assert(savedChoice.map(\.id) == [sameNameScriptA.id, sameNameScriptB.id])
assert(configurationLauncherChoices([sameNameScriptA], saved: sameNameScriptA).count == 1)
let changedGeometryItem = ConfigurationItem(id: layoutItem.id, launcher: layoutItem.launcher,
    targetApplicationPath: layoutItem.targetApplicationPath, monitorPosition: 1, mode: .maximized,
    titleContains: layoutItem.titleContains)
let changedGeometryConfiguration = WindowConfiguration(id: workspaceConfiguration.id, name: "New name",
                                                       items: [changedGeometryItem])
assert(configurationAssignmentIDsToKeep(previous: workspaceConfiguration, updated: changedGeometryConfiguration) == [layoutItem.id])
let changedCommandItem = ConfigurationItem(id: layoutItem.id, launcher: sameNameScriptA,
    targetApplicationPath: layoutItem.targetApplicationPath, monitorPosition: 1, mode: .normal,
    titleContains: layoutItem.titleContains)
let changedCommandConfiguration = WindowConfiguration(id: workspaceConfiguration.id, name: "Work", items: [changedCommandItem])
assert(configurationAssignmentIDsToKeep(previous: workspaceConfiguration, updated: changedCommandConfiguration).isEmpty)
let changedTitleItem = ConfigurationItem(id: layoutItem.id, launcher: layoutItem.launcher,
    targetApplicationPath: layoutItem.targetApplicationPath, monitorPosition: 2, mode: .normal, titleContains: "other folder")
assert(configurationAssignmentIDsToKeep(previous: workspaceConfiguration,
    updated: WindowConfiguration(id: workspaceConfiguration.id, name: "Work", items: [changedTitleItem])).isEmpty)
assert(configurationAssignmentIDsToKeep(previous: workspaceConfiguration,
    updated: WindowConfiguration(id: workspaceConfiguration.id, name: "Work", items: [])).isEmpty)
diagnostic("PASS: configuration launcher choices preserve duplicate names and saved entries; editing retains geometry assignments and detaches changed or removed targets")

let closeSelectionRows = [layoutWindow(901), layoutWindow(902), layoutWindow(903)]
let returnAboveMiddle = WindowTableSelectionRequest.afterClosing(row: 1, windows: closeSelectionRows)
assert(returnAboveMiddle.index(in: [closeSelectionRows[0], closeSelectionRows[2]]) == 0)
let returnAboveLast = WindowTableSelectionRequest.afterClosing(row: 2, windows: closeSelectionRows)
assert(returnAboveLast.index(in: Array(closeSelectionRows.prefix(2))) == 1)
let returnFromFirst = WindowTableSelectionRequest.afterClosing(row: 0, windows: closeSelectionRows)
assert(returnFromFirst.index(in: Array(closeSelectionRows.dropFirst())) == 0)
assert(returnFromFirst.index(in: []) == nil)
assert(returnAboveLast.index(in: [closeSelectionRows[0]]) == 0)
// Preserve the preceding window by identity if other rows are inserted during refresh.
assert(returnAboveLast.index(in: [layoutWindow(900), closeSelectionRows[0], closeSelectionRows[1]]) == 2)
// Cancelling the confirmation or actions panel keeps its existing selection policy.
let cancelledCloseSelection = WindowTableSelectionRequest(preferred: WindowKey(closeSelectionRows[1]))
assert(cancelledCloseSelection.index(in: closeSelectionRows) == 1)
assert(cancelledCloseSelection.index(in: [closeSelectionRows[0]]) == nil)
diagnostic("PASS: close confirmation returns to preceding/first row, handles empty or shortened lists, preserves preceding identity and cancellation selection")
