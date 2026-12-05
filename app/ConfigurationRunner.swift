import AppKit
import ApplicationServices
import Darwin

struct ConfigurationAssignment {
    let window: WindowInfo
    let element: AXUIElement
}

struct ConfigurationOutcome {
    let assignments: [UUID: ConfigurationAssignment]
    let message: String
    let error: Bool
}

final class ConfigurationRunner {
    private let queue = DispatchQueue(label: "local.jakubjanus.windowmover.configurations")
    private var scripts: [Process] = [] // Launch scripts can outlive the window-opening phase.

    private func pids(for path: String) -> [Int32] {
        guard let identifier = Bundle(path: path)?.bundleIdentifier else { return [] }
        return DispatchQueue.main.sync {
            NSRunningApplication.runningApplications(withBundleIdentifier: identifier).map(\.processIdentifier)
        }
    }

    private func windows(for path: String, displays: [DisplayInfo]) throws -> [WindowInfo] {
        let cgWindows = try readWindows(displays: displays)
        let getID = try loadWindowIDFunction()
        var result: [WindowInfo] = []
        for pid in pids(for: path) {
            for element in (try? queryAccessibilityWindows(pid)) ?? [] {
                AXUIElementSetMessagingTimeout(element, 0.2)
                var id: CGWindowID = 0
                guard getID(element, &id) == .success, id != 0,
                      let bounds = try? AccessibilityTarget(window: element).bounds() else { continue }
                let cgWindow = cgWindows.first { $0.windowId == id && $0.pid == pid }
                let title = ((try? axAttribute(element, kAXTitleAttribute as CFString)) as? String) ?? cgWindow?.title
                result.append(WindowInfo(windowId: id, application: FileManager.default.displayName(atPath: path),
                    pid: pid, title: title, bounds: bounds, isOnScreen: cgWindow?.isOnScreen ?? false,
                    monitor: monitorForWindow(bounds, displays: displays)))
            }
        }
        return result
    }

    private func isPresent(_ assignment: ConfigurationAssignment) -> Bool? {
        let key = WindowKey(assignment.window)
        if kill(key.pid, 0) != 0, errno == ESRCH { return false }
        var actualPID: pid_t = 0
        let pidError = AXUIElementGetPid(assignment.element, &actualPID)
        if pidError == .invalidUIElement { return false }
        guard pidError == .success, actualPID == key.pid,
              let getID = try? loadWindowIDFunction() else { return nil }
        var actualID: CGWindowID = 0
        let error = getID(assignment.element, &actualID)
        if error == .invalidUIElement { return false }
        guard error == .success else { return nil }
        // Validate the retained AX object, never resolve a potentially recycled window ID for closing.
        var role: CFTypeRef?
        let roleError = AXUIElementCopyAttributeValue(assignment.element, kAXRoleAttribute as CFString, &role)
        if roleError == .invalidUIElement { return false }
        guard roleError == .success else { return nil }
        return actualID == key.id
    }

    private func openApplication(_ path: String) throws {
        let semaphore = DispatchSemaphore(value: 0)
        var launchError: Error?
        DispatchQueue.main.async {
            let options = NSWorkspace.OpenConfiguration()
            options.activates = true
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: options) { _, error in
                launchError = error
                semaphore.signal()
            }
        }
        guard semaphore.wait(timeout: .now() + 15) == .success else {
            throw ScriptError("The application did not confirm launch within 15 seconds.")
        }
        if let error = launchError { throw error }
    }

    private func openScript(_ command: String) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", command]
        process.environment = launcherScriptEnvironment(ProcessInfo.processInfo.environment)
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        scripts.append(process)
        return process
    }

    func run(_ configuration: WindowConfiguration, displays: [DisplayInfo],
             existing: [UUID: ConfigurationAssignment], excluded: Set<WindowKey>,
             progress: @escaping (String) -> Void, completion: @escaping (ConfigurationOutcome) -> Void) {
        queue.async {
            var assignments = existing
            self.scripts.removeAll { !$0.isRunning }
            do {
                guard !configuration.items.isEmpty else { throw ScriptError("The configuration contains no items.") }
                // Validate every monitor and application before launching anything.
                for item in configuration.items {
                    guard displays.indices.contains(item.monitorPosition - 1) else {
                        throw ScriptError("No monitor at position \(item.monitorPosition).")
                    }
                    guard let bundle = Bundle(path: item.targetApplicationPath), bundle.executableURL != nil,
                          bundle.bundleIdentifier != nil else {
                        throw ScriptError("Target application not found: \(item.targetApplicationPath).")
                    }
                }
                for (index, item) in configuration.items.enumerated() {
                    DispatchQueue.main.async { progress("\(configuration.name): \(index + 1)/\(configuration.items.count) — \(item.launcher.displayName)…") }
                    let display = displays[item.monitorPosition - 1]
                    guard CGDisplayIsActive(display.monitor.id) != 0 else {
                        throw ScriptError("Monitor \(item.monitorPosition) was disconnected.")
                    }
                    let assignment: ConfigurationAssignment
                    if let previous = assignments[item.id], self.isPresent(previous) == true {
                        assignment = previous
                    } else {
                        assignments.removeValue(forKey: item.id)
                        let before = Set(try self.windows(for: item.targetApplicationPath, displays: displays).map(WindowKey.init))
                        let process: Process?
                        if item.launcher.kind == .application {
                            try self.openApplication(item.launcher.value)
                            process = nil
                        } else { process = try self.openScript(item.launcher.value) }
                        let deadline = ProcessInfo.processInfo.systemUptime + 10
                        var selected: WindowInfo?
                        repeat {
                            if let process = process, !process.isRunning, process.terminationStatus != 0 {
                                throw ScriptError("Script \(item.launcher.name) exited with code \(process.terminationStatus).")
                            }
                            let candidates = try self.windows(for: item.targetApplicationPath, displays: displays)
                            let reserved = excluded.union(assignments.values.map { WindowKey($0.window) })
                            selected = configurationWindowCandidate(candidates, before: before,
                                titleContains: item.titleContains, allowExisting: ProcessInfo.processInfo.systemUptime >= deadline,
                                excluded: reserved)
                            if selected != nil { break }
                            if ProcessInfo.processInfo.systemUptime >= deadline { break }
                            Thread.sleep(forTimeInterval: 0.15)
                        } while true
                        guard let selected = selected else {
                            throw ScriptError("No unique window was found for \(item.launcher.displayName). If there are multiple windows, fill in “Title contains” in the configuration.")
                        }
                        assignment = ConfigurationAssignment(window: selected,
                            element: try resolveWindow(selected.windowId, expectedPID: selected.pid))
                        assignments[item.id] = assignment // Keep the exact assignment even if resizing fails.
                    }
                    let target = AccessibilityTarget(window: assignment.element)
                    if try retryAccessibilityRead(read: { try target.isMinimized() }) {
                        guard try restoreWindow(target: target) else { throw ScriptError("Restoration of the window from the Dock was not confirmed.") }
                    }
                    let currentDisplays = DispatchQueue.main.sync { connectedDisplays() }
                    guard let currentDisplay = currentDisplays.first(where: { $0.monitor.id == display.monitor.id }) else {
                        throw ScriptError("The monitor was disconnected before the window could be arranged.")
                    }
                    let frame = try configurationFrame(on: currentDisplay, mode: item.mode)
                    guard try restoreWindowFrame(frame, target: target) else {
                        throw ScriptError("The application constrained the size or position of window \(assignment.window.windowId).")
                    }
                }
                let result = ConfigurationOutcome(assignments: assignments,
                    message: "Launched configuration \(configuration.name).", error: false)
                DispatchQueue.main.async { completion(result) }
            } catch {
                let result = ConfigurationOutcome(assignments: assignments,
                    message: "Configuration \(configuration.name): \(error). Windows assigned so far remain available for closing.", error: true)
                DispatchQueue.main.async { completion(result) }
            }
        }
    }

    func close(_ configuration: WindowConfiguration, assignments: [UUID: ConfigurationAssignment],
               completion: @escaping (ConfigurationOutcome) -> Void) {
        queue.async {
            let byKey = assignments.values.reduce(into: [WindowKey: ConfigurationAssignment]()) {
                $0[WindowKey($1.window)] = $1
            }
            let closed = closeConfigurationWindowKeys(Set(byKey.keys), isPresent: {
                guard let assignment = byKey[$0] else { return nil }
                return self.isPresent(assignment)
            }, requestClose: { key in
                guard let assignment = byKey[key] else { throw ScriptError("No assigned window.") }
                return try AccessibilityTarget(window: assignment.element).requestClose(windowID: key.id, pid: key.pid)
            })
            let remaining = assignments.filter { closed.remaining.contains(WindowKey($0.value.window)) }
            let issues = closed.issues
            let result = ConfigurationOutcome(assignments: remaining,
                message: issues.isEmpty ? "Closed the windows assigned to configuration \(configuration.name)."
                    : "\(configuration.name): \(issues.joined(separator: " "))", error: !issues.isEmpty)
            DispatchQueue.main.async { completion(result) }
        }
    }
}
