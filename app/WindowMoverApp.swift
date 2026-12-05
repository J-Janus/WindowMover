import AppKit
import ApplicationServices

private enum WindowStateAction {
    case minimize, maximize, restore, close
}

final class WindowMoverController: NSObject, NSApplicationDelegate, NSTableViewDataSource,
                                   NSTableViewDelegate, NSTextFieldDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let table = NSTableView()
    private let refreshButton = NSButton(title: "Odśwież", target: nil, action: nil)
    private let filterButton = NSButton(checkboxWithTitle: "Tylko na ekranie", target: nil, action: nil)
    private let unavailableFilterButton = NSButton(checkboxWithTitle: "Ukryj niedostępne", target: nil, action: nil)
    private let settingsButton = NSButton(title: "Ustawienia Dostępności…", target: nil, action: nil)
    private let moveButton = NSButton(title: "Przesuń", target: nil, action: nil)
    private let monitorPicker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let transferButton = NSButton(title: "Przenieś na monitor", target: nil, action: nil)
    private let minimizeButton = NSButton(title: "Minimalizuj", target: nil, action: nil)
    private let restoreButton = NSButton(title: "Przywróć", target: nil, action: nil)
    private let maximizeButton = NSButton(title: "Maksymalizuj", target: nil, action: nil)
    private let closeButton = NSButton(title: "Zamknij", target: nil, action: nil)
    private let xField = NSTextField(string: "")
    private let yField = NSTextField(string: "")
    private let permissionLabel = NSTextField(labelWithString: "")
    private let captureLabel = NSTextField(wrappingLabelWithString: "")
    private let selectionLabel = NSTextField(labelWithString: "Wybierz okno z listy")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let worker = DispatchQueue(label: "local.jakubjanus.windowmover.operations")
    private var model = WindowListModel(ownPID: ProcessInfo.processInfo.processIdentifier)
    private var rows: [WindowInfo] = []
    private var busy = false
    private var pendingRefresh = PendingRefresh()
    private var reloading = false
    private var trusted = false
    private var displays: [DisplayInfo] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        buildWindow()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        updatePermissions()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refresh()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard window != nil else { return }
        refresh(keepingStatus: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func buildMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Zakończ WindowMover", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        menu.addItem(appItem)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edycja")
        editMenu.addItem(withTitle: "Cofnij", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Wytnij", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Kopiuj", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Wklej", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Zaznacz wszystko", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        menu.addItem(editItem)
        NSApp.mainMenu = menu
    }

    private func buildWindow() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 800),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "WindowMover"
        window.minSize = NSSize(width: 940, height: 780)
        window.delegate = self
        window.center()
        let content = window.contentView!

        let heading = NSTextField(labelWithString: "WindowMover")
        heading.font = .systemFont(ofSize: 24, weight: .semibold)
        let subtitle = NSTextField(labelWithString: "Wybierz okno i ustaw jego pozycję na monitorach.")
        subtitle.textColor = .secondaryLabelColor
        let headingStack = NSStackView(views: [heading, subtitle])
        headingStack.orientation = .vertical
        headingStack.alignment = .leading
        headingStack.spacing = 5

        permissionLabel.font = .systemFont(ofSize: 13, weight: .medium)
        settingsButton.target = self
        settingsButton.action = #selector(openSettings)
        let permissionRow = NSStackView(views: [permissionLabel, spacer(), settingsButton])
        permissionRow.spacing = 12
        captureLabel.font = .systemFont(ofSize: 12)
        captureLabel.textColor = .secondaryLabelColor

        refreshButton.target = self
        refreshButton.action = #selector(refreshClicked)
        refreshButton.bezelStyle = .rounded
        filterButton.state = model.onlyOnScreen ? .on : .off
        filterButton.target = self
        filterButton.action = #selector(filterChanged)
        unavailableFilterButton.state = model.hideUnavailable ? .on : .off
        unavailableFilterButton.target = self
        unavailableFilterButton.action = #selector(filterChanged)
        unavailableFilterButton.toolTip = "Ukrywa wiersze z niedostępne w kolumnie Zminimalizowane."
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        let toolbar = NSStackView(views: [refreshButton, filterButton, unavailableFilterButton, spacer(), progress, countLabel])
        toolbar.spacing = 14
        countLabel.textColor = .secondaryLabelColor

        let columns: [(String, String, CGFloat)] = [
            ("application", "Aplikacja", 160), ("id", "ID", 75), ("pid", "PID", 70),
            ("title", "Tytuł", 240), ("minimized", "Zminimalizowane", 145),
            ("monitor", "Monitor", 180), ("monitorId", "ID monitora", 100),
            ("x", "X", 80), ("y", "Y", 80), ("width", "Szer.", 80),
            ("height", "Wys.", 80), ("onScreen", "Na ekranie", 95)
        ]
        for (id, title, width) in columns {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.title = title
            column.width = width
            column.minWidth = 55
            table.addTableColumn(column)
        }
        table.dataSource = self
        table.delegate = self
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.rowHeight = 28
        table.setAccessibilityLabel("Okna aplikacji")
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.borderType = .bezelBorder

        selectionLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        selectionLabel.lineBreakMode = .byTruncatingMiddle
        for (field, label) in [(xField, "Pozycja X"), (yField, "Pozycja Y")] {
            field.placeholderString = "np. -300.5"
            field.delegate = self
            field.setAccessibilityLabel(label)
            field.widthAnchor.constraint(equalToConstant: 130).isActive = true
        }
        moveButton.target = self
        moveButton.action = #selector(moveClicked)
        moveButton.bezelStyle = .rounded
        moveButton.contentTintColor = .controlAccentColor
        minimizeButton.target = self
        minimizeButton.action = #selector(minimizeClicked)
        maximizeButton.target = self
        maximizeButton.action = #selector(maximizeClicked)
        restoreButton.target = self
        restoreButton.action = #selector(restoreClicked)
        for button in [minimizeButton, restoreButton, maximizeButton] { button.bezelStyle = .rounded }
        maximizeButton.toolTip = "Dopasuj do obszaru roboczego bieżącego monitora, bez trybu pełnoekranowego."
        minimizeButton.toolTip = "Zminimalizuj wybrane okno do Docka."
        restoreButton.toolTip = "Przywróć wybrane okno z Docka, zachowując jego monitor, pozycję i rozmiar."
        let positionRow = NSStackView(views: [NSTextField(labelWithString: "X"), xField,
                                             NSTextField(labelWithString: "Y"), yField, moveButton,
                                             spacer(), minimizeButton, restoreButton, maximizeButton])
        positionRow.spacing = 8
        monitorPicker.setAccessibilityLabel("Monitor docelowy")
        monitorPicker.widthAnchor.constraint(equalToConstant: 360).isActive = true
        transferButton.target = self
        transferButton.action = #selector(transferClicked)
        transferButton.bezelStyle = .rounded
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.bezelStyle = .rounded
        closeButton.contentTintColor = .systemRed
        closeButton.toolTip = "Zamknij wybrane okno. Pytanie aplikacji o zapis wymaga Twojej odpowiedzi."
        let monitorRow = NSStackView(views: [NSTextField(labelWithString: "Monitor"), monitorPicker,
                                            transferButton, spacer(), closeButton])
        monitorRow.spacing = 10
        let hint = NSTextField(wrappingLabelWithString: "X/Y ustawiają bezwzględną pozycję lewego górnego rogu w punktach (X w prawo, Y w dół). Przenoszenie na monitor centruje okno bez zmiany rozmiaru.")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.setAccessibilityLabel("Wynik operacji")

        let root = NSStackView(views: [headingStack, permissionRow, captureLabel, toolbar, scroll,
                                      selectionLabel, positionRow, monitorRow, hint, statusLabel])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -22),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 180),
            statusLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 38),
            progress.widthAnchor.constraint(equalToConstant: 16),
            progress.heightAnchor.constraint(equalToConstant: 16)
        ])
        for view in [permissionRow, captureLabel, toolbar, scroll, selectionLabel, positionRow, monitorRow, hint, statusLabel] {
            view.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        statusLabel.setContentHuggingPriority(.required, for: .vertical)
        updateControls()
    }

    private func spacer() -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }

    private func updatePermissions() {
        trusted = AXIsProcessTrusted()
        permissionLabel.stringValue = trusted ? "● Dostępność: włączona" : "● Dostępność: wymaga włączenia dla WindowMover"
        permissionLabel.textColor = trusted ? .systemGreen : .secondaryLabelColor
        captureLabel.stringValue = CGPreflightScreenCaptureAccess()
            ? "Tytuły okien: dostęp do nagrywania ekranu jest włączony."
            : "Tytuły innych aplikacji mogą być niedostępne. Opcjonalnie włącz nagrywanie ekranu dla WindowMover; nie jest wymagane do przesuwania."
        updateControls()
    }

    private func updateControls() {
        let hasSelection = model.selectedWindow != nil
        refreshButton.isEnabled = !busy
        filterButton.isEnabled = !busy
        unavailableFilterButton.isEnabled = !busy
        table.isEnabled = !busy
        xField.isEnabled = !busy && hasSelection
        yField.isEnabled = !busy && hasSelection
        moveButton.isEnabled = !busy && trusted && hasSelection && positionFromFields(x: xField.stringValue, y: yField.stringValue) != nil
        monitorPicker.isEnabled = !busy && !displays.isEmpty
        transferButton.isEnabled = !busy && trusted && hasSelection && !displays.isEmpty
        minimizeButton.isEnabled = !busy && trusted && hasSelection
        closeButton.isEnabled = !busy && trusted && hasSelection
        let minimized = model.selectedWindow.flatMap { model.minimizedStates[WindowKey($0)] }
        restoreButton.isEnabled = !busy && trusted && hasSelection && minimized != false
        maximizeButton.isEnabled = !busy && trusted && hasSelection && !displays.isEmpty
        if busy { progress.startAnimation(nil) } else { progress.stopAnimation(nil) }
    }

    private func showStatus(_ text: String, error: Bool = false) {
        statusLabel.stringValue = text
        statusLabel.textColor = error ? .systemRed : .labelColor
    }


    private var emptyListMessage: String {
        model.hideUnavailable
            ? "Brak okien spełniających filtry. Odznacz Ukryj niedostępne, aby zobaczyć także okna bez odczytanego stanu minimalizacji."
            : "Brak okien spełniających filtr."
    }

    private func reloadRows() {
        reloading = true
        rows = model.visibleWindows
        table.reloadData()
        if let index = rows.firstIndex(where: { WindowKey($0) == model.selected }) {
            table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        } else {
            table.deselectAll(nil)
        }
        reloading = false
        countLabel.stringValue = "Okna: \(rows.count)"
        updateSelectionFields()
    }

    private func updateSelectionFields() {
        if let selected = model.selectedWindow {
            selectionLabel.stringValue = "\(selected.application) · ID \(selected.windowId) · PID \(selected.pid)"
            xField.stringValue = String(selected.bounds.x)
            yField.stringValue = String(selected.bounds.y)
        } else {
            selectionLabel.stringValue = "Wybierz okno z listy"
            xField.stringValue = ""
            yField.stringValue = ""
        }
        updateControls()
    }

    private var chosenDisplayID: UInt32? {
        monitorPicker.selectedItem?.representedObject as? UInt32
    }

    private func updateDisplayMenu() {
        let previousID = chosenDisplayID ?? model.selectedWindow?.monitor?.id
        displays = connectedDisplays()
        monitorPicker.removeAllItems()
        for display in displays {
            let item = NSMenuItem(title: "\(display.monitor.name) · ID \(display.monitor.id)", action: nil, keyEquivalent: "")
            item.representedObject = display.monitor.id
            monitorPicker.menu?.addItem(item)
        }
        if let index = displays.firstIndex(where: { $0.monitor.id == previousID }) {
            monitorPicker.selectItem(at: index)
        }
        if displays.isEmpty {
            monitorPicker.addItem(withTitle: "Brak dostępnych monitorów")
        }
        updateControls()
    }

    @objc private func screensChanged() {
        refresh(keepingStatus: true)
    }

    private func refresh(keepingStatus: Bool = false) {
        guard !busy else {
            pendingRefresh.request(keepingStatus: keepingStatus)
            return
        }
        updatePermissions()
        let previousSelection = model.selected
        updateDisplayMenu()
        let displays = self.displays // NSScreen must be read on the main thread.
        let ownPID = model.ownPID
        busy = true
        updateControls()
        if !keepingStatus { showStatus("Pobieranie listy okien…") }
        worker.async {
            let result = Result { () throws -> ([WindowInfo], [WindowKey: Bool]) in
                let windows = try readWindows(displays: displays)
                let states = readMinimizedStates(windows: windows.filter { $0.pid != ownPID })
                return (windows, states)
            }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let (windows, states)):
                    self.model.update(windows, minimizedStates: states)
                    self.reloadRows()
                    if !keepingStatus {
                        if previousSelection != nil && self.model.selected == nil {
                            self.showStatus("Wybrane okno nie jest już dostępne. Wybierz inne okno.")
                        } else {
                            self.showStatus(self.rows.isEmpty ? self.emptyListMessage : "Wybierz okno, wpisz X i Y, a następnie kliknij Przesuń.")
                        }
                    }
                case .failure(let error):
                    self.model.update([])
                    self.reloadRows()
                    self.showStatus(String(describing: error), error: true)
                }
                self.updateControls()
                if let keepingStatus = self.pendingRefresh.take() {
                    self.refresh(keepingStatus: keepingStatus)
                }
            }
        }
    }

    private func finishAction() {
        // Let Dock/window animations settle before taking the next Core Graphics snapshot.
        // Keep controls locked and collect refresh requests during this non-blocking delay.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            self.busy = false
            let keepingStatus = self.pendingRefresh.take() ?? true
            self.refresh(keepingStatus: keepingStatus)
        }
    }

    @objc private func refreshClicked() { refresh() }

    @objc private func filterChanged() {
        guard !busy else { return }
        model.setFilter(filterButton.state == .on)
        model.setHideUnavailable(unavailableFilterButton.state == .on)
        reloadRows()
        showStatus(rows.isEmpty ? emptyListMessage : "Lista została przefiltrowana.")
        refresh(keepingStatus: true)
    }

    @objc private func openSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        if !NSWorkspace.shared.open(url) {
            showStatus("Otwórz Ustawienia systemowe → Prywatność i ochrona → Dostępność i włącz WindowMover.", error: true)
            refresh(keepingStatus: true)
        }
    }

    @objc private func moveClicked() {
        guard let requested = positionFromFields(x: xField.stringValue, y: yField.stringValue) else { return }
        performMove(position: requested)
    }

    @objc private func transferClicked() {
        guard !busy, let id = chosenDisplayID else { return }
        // Refresh usable areas immediately before transfer: the Dock or menu bar may have changed.
        let currentDisplays = connectedDisplays()
        guard let target = currentDisplays.first(where: { $0.monitor.id == id }) else {
            showStatus("Monitor został odłączony. Wybierz inny monitor.", error: true)
            refresh(keepingStatus: true)
            return
        }
        performMove(display: target)
    }

    @objc private func minimizeClicked() { performWindowStateAction(.minimize) }
    @objc private func maximizeClicked() { performWindowStateAction(.maximize) }
    @objc private func restoreClicked() { performWindowStateAction(.restore) }
    @objc private func closeClicked() { performWindowStateAction(.close) }

    private func performWindowStateAction(_ action: WindowStateAction) {
        guard !busy else { return }
        updatePermissions()
        guard trusted, let selected = model.selectedWindow else {
            refresh(keepingStatus: true)
            return
        }
        // Snapshot current usable areas on the main thread, independently of the monitor picker.
        let currentDisplays = connectedDisplays()
        busy = true
        updateControls()
        switch action {
        case .maximize: showStatus("Maksymalizowanie okna \(selected.windowId)…")
        case .minimize: showStatus("Minimalizowanie okna \(selected.windowId)…")
        case .restore: showStatus("Przywracanie okna \(selected.windowId)…")
        case .close: showStatus("Zamykanie okna \(selected.windowId)…")
        }
        worker.async {
            let result = Result { () throws -> (String, Bool) in
                let window: AXUIElement
                do {
                    window = try resolveWindow(selected.windowId, expectedPID: selected.pid)
                } catch {
                    // Resolution precedes all writes: distinguish it from a partial operation.
                    throw ScriptError("\(error) Nie zmieniono stanu okna; lista zostanie odświeżona.")
                }
                let target = AccessibilityTarget(window: window)
                if action == .close {
                    try target.requestClose()
                    return ("Wysłano polecenie zamknięcia okna \(selected.windowId). Jeśli aplikacja pyta o zapis zmian, odpowiedz w jej oknie dialogowym.", false)
                }
                if action == .maximize {
                    let activeDisplays = currentDisplays.filter { CGDisplayIsActive($0.monitor.id) != 0 }
                    let maximized = try maximizeWindow(target: target, displays: activeDisplays)
                    let bounds = maximized.actual
                    return maximized.success
                        ? ("Okno \(selected.windowId) dopasowano do monitora \(maximized.monitor.name) (ID \(maximized.monitor.id)).", false)
                        : ("Aplikacja lub macOS ograniczyły maksymalizację. Pozycja: (\(bounds.x), \(bounds.y)), rozmiar: \(bounds.width) × \(bounds.height).", true)
                }
                if action == .restore {
                    let restored = try restoreWindow(target: target)
                    return restored
                        ? ("Okno \(selected.windowId) przywrócono z Docka. Zachowano jego monitor i pulpit.", false)
                        : ("Wysłano polecenie przywrócenia okna \(selected.windowId), ale nie potwierdzono jeszcze jego stanu. Lista zostanie odświeżona.", true)
                }
                let minimized = try minimizeWindow(target: target)
                return minimized
                    ? ("Okno \(selected.windowId) zminimalizowano do Docka.", false)
                    : ("Wysłano polecenie minimalizacji okna \(selected.windowId), ale nie potwierdzono jeszcze jego stanu. Lista zostanie odświeżona.", true)
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let (message, isError)): self.showStatus(message, error: isError)
                case .failure(let error):
                    self.showStatus(String(describing: error), error: true)
                }
                self.finishAction()
            }
        }
    }

    private func performMove(position: Position? = nil, display: DisplayInfo? = nil) {
        guard !busy else { return }
        updatePermissions()
        guard trusted else {
            showStatus("Włącz Dostępność dla WindowMover w ustawieniach systemowych, a następnie wróć do aplikacji.", error: true)
            refresh(keepingStatus: true)
            return
        }
        guard let selected = model.selectedWindow else {
            refresh(keepingStatus: true)
            return
        }
        busy = true
        updateControls()
        showStatus("Ustawianie pozycji okna \(selected.windowId)…")
        worker.async {
            let result = Result { () throws -> (Position, MoveResult) in
                let requested: Position
                if let display = display {
                    guard CGDisplayIsActive(display.monitor.id) != 0 else {
                        throw ScriptError("Monitor został odłączony. Odśwież listę i spróbuj ponownie.")
                    }
                    // Re-read size: the selected window may have been resized since the last refresh.
                    let currentWindows = try readWindows(displays: [display])
                    guard let current = currentWindows.first(where: { WindowKey($0) == WindowKey(selected) }) else {
                        throw ScriptError("Wybrane okno nie jest już dostępne. Odśwież listę.")
                    }
                    requested = try centeredPosition(window: current.bounds, on: display)
                } else if let position = position {
                    requested = position
                } else {
                    throw ScriptError("Brak pozycji docelowej.")
                }
                let window = try resolveWindow(selected.windowId, expectedPID: selected.pid)
                return try moveWindow(id: selected.windowId, to: requested, target: AccessibilityTarget(window: window))
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let (before, moved)):
                    let actual = moved.actualPosition
                    self.showStatus(moved.success
                        ? "Okno \(moved.windowId): (\(before.x), \(before.y)) → (\(actual.x), \(actual.y))."
                        : "Nie osiągnięto (\(moved.requestedPosition.x), \(moved.requestedPosition.y)). Pozycja faktyczna: (\(actual.x), \(actual.y)). Aplikacja lub macOS ograniczyły ruch.", error: !moved.success)
                case .failure(let error):
                    self.showStatus(String(describing: error), error: true)
                }
                self.finishAction()
            }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let key = tableColumn?.identifier.rawValue else { return nil }
        let item = rows[row]
        let text: String
        switch key {
        case "application": text = item.application
        case "id": text = String(item.windowId)
        case "pid": text = String(item.pid)
        case "title": text = item.title ?? "(niedostępny)"
        case "minimized": text = model.minimizationLabel(for: item)
        case "monitor": text = item.monitor?.name ?? "(brak)"
        case "monitorId": text = item.monitor.map { String($0.id) } ?? "—"
        case "x": text = String(item.bounds.x)
        case "y": text = String(item.bounds.y)
        case "width": text = String(item.bounds.width)
        case "height": text = String(item.bounds.height)
        default: text = item.isOnScreen ? "tak" : "nie"
        }
        let identifier = NSUserInterfaceItemIdentifier("cell")
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = identifier
            let label = NSTextField(labelWithString: "")
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(label)
            cell.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
        }
        cell.textField?.stringValue = text.components(separatedBy: .newlines).joined(separator: " ")
        cell.toolTip = text
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !reloading, !busy else { return }
        model.select(rows.indices.contains(table.selectedRow) ? rows[table.selectedRow] : nil)
        updateSelectionFields()
    }

    func controlTextDidChange(_ obj: Notification) { updateControls() }
}

func runWindowMoverApp() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let controller = WindowMoverController()
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
}
