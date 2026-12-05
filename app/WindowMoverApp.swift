import AppKit
import ApplicationServices

enum TerminalTheme {
    static let background = NSColor(srgbRed: 0.045, green: 0.06, blue: 0.055, alpha: 1)
    static let panel = NSColor(srgbRed: 0.075, green: 0.095, blue: 0.085, alpha: 1)
    static let text = NSColor(srgbRed: 0.79, green: 0.87, blue: 0.81, alpha: 1)
    static let muted = NSColor(srgbRed: 0.57, green: 0.67, blue: 0.60, alpha: 1)
    static let accent = NSColor(srgbRed: 0.40, green: 0.91, blue: 0.58, alpha: 1)
    static let selection = NSColor(srgbRed: 0.13, green: 0.27, blue: 0.19, alpha: 1)
    static let warning = NSColor(srgbRed: 0.96, green: 0.74, blue: 0.40, alpha: 1)
    static let error = NSColor(srgbRed: 1, green: 0.47, blue: 0.47, alpha: 1)

    static func style(_ view: NSView) {
        if let field = view as? NSTextField {
            field.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            field.textColor = text
            if field.isEditable {
                field.backgroundColor = panel
                field.focusRingType = .default
            }
        } else if let button = view as? NSButton {
            button.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
            button.contentTintColor = accent
        }
        for child in view.subviews { style(child) }
    }
}

private final class TerminalHeaderCell: NSTableHeaderCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        TerminalTheme.panel.setFill()
        cellFrame.fill()
        let title = NSAttributedString(string: stringValue, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: TerminalTheme.accent
        ])
        title.draw(in: NSRect(x: cellFrame.minX + 6,
                             y: cellFrame.midY - title.size().height / 2,
                             width: max(0, cellFrame.width - 12), height: title.size().height))
    }
}

private final class TerminalRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        (isEmphasized ? TerminalTheme.selection : TerminalTheme.panel).setFill()
        bounds.fill()
        (isEmphasized ? TerminalTheme.accent : TerminalTheme.muted).setFill()
        NSRect(x: bounds.minX, y: bounds.minY, width: 3, height: bounds.height).fill()
    }
}

private final class ScriptEditorView: NSView, NSTextFieldDelegate, NSTextViewDelegate {
    let nameField = NSTextField(string: "")
    let commandView = NSTextView()
    var validityChanged: ((Bool) -> Void)?

    var scriptName: String { nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    var command: String { commandView.string.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isValid: Bool { !scriptName.isEmpty && !command.isEmpty }

    override init(frame: NSRect) {
        super.init(frame: frame)
        let nameLabel = NSTextField(labelWithString: "Name")
        nameField.placeholderString = "e.g. VS Code — project"
        nameField.delegate = self
        nameField.setAccessibilityLabel("Script name")
        let commandLabel = NSTextField(labelWithString: "Command / script")
        commandView.isRichText = false
        commandView.isAutomaticQuoteSubstitutionEnabled = false
        commandView.isAutomaticDashSubstitutionEnabled = false
        commandView.isAutomaticSpellingCorrectionEnabled = false
        commandView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        commandView.textColor = TerminalTheme.text
        commandView.backgroundColor = TerminalTheme.panel
        commandView.insertionPointColor = TerminalTheme.accent
        commandView.textContainerInset = NSSize(width: 8, height: 8)
        commandView.isVerticallyResizable = true
        commandView.isHorizontallyResizable = false
        commandView.textContainer?.widthTracksTextView = true
        commandView.delegate = self
        commandView.setAccessibilityLabel("Command or script contents")
        let scroll = NSScrollView()
        scroll.documentView = commandView
        scroll.hasVerticalScroller = true
        scroll.borderType = .lineBorder
        commandView.frame = NSRect(x: 0, y: 0, width: frame.width, height: 110)
        let example = NSTextField(wrappingLabelWithString: "Example: code \"/path/to/project\"\nAlternatively: open -a \"Visual Studio Code\" \"/path/to/project\"\nEnter the command directly. Use bash for a .sh file: bash \"/path/to/script.sh\".")
        let stack = NSStackView(views: [nameLabel, nameField, commandLabel, scroll, example])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            nameField.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 110),
            example.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        TerminalTheme.style(stack)
        example.textColor = TerminalTheme.muted
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func controlTextDidChange(_ obj: Notification) { validityChanged?(isValid) }
    func textDidChange(_ notification: Notification) { validityChanged?(isValid) }
}

private enum WindowStateAction {
    case focus, minimize, maximize, restore, normalize
}

private final class WindowActionPickerView: NSView {
    struct Option {
        let title: String
        let action: WindowStateAction
        let enabled: Bool
    }

    var chooseAction: ((WindowStateAction) -> Void)?
    var cancel: (() -> Void)?
    var transferToMonitor: ((Int) -> Void)?
    private var options: [Option]
    private let resultLabel = NSTextField(wrappingLabelWithString: "Choose an action for this window.")
    private var interactionEnabled = true
    private var buttons: [NSButton] = []
    private var selectedIndex: Int
    private var completed = false
    override var acceptsFirstResponder: Bool { true }

    init(windowDescription: String, options: [Option]) {
        self.options = options
        selectedIndex = options.firstIndex(where: { $0.enabled }) ?? 0
        super.init(frame: NSRect(x: 0, y: 0, width: 540, height: 400))
        let heading = NSTextField(labelWithString: ">_ Window actions")
        let description = NSTextField(labelWithString: windowDescription)
        description.lineBreakMode = .byTruncatingMiddle
        let hint = NSTextField(wrappingLabelWithString: "↑/↓ select   Enter run   Esc cancel\nCmd+1…Cmd+9 move to monitor")
        let stack = NSStackView(views: [heading, description])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        for (index, option) in options.enumerated() {
            let button = NSButton(title: option.title, target: self, action: #selector(actionClicked(_:)))
            button.tag = index
            button.isEnabled = option.enabled
            button.bezelStyle = .rounded
            button.alignment = .left
            button.setAccessibilityLabel(option.title)
            buttons.append(button)
            stack.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        stack.addArrangedSubview(hint)
        stack.addArrangedSubview(resultLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -20),
            description.widthAnchor.constraint(equalTo: stack.widthAnchor),
            hint.widthAnchor.constraint(equalTo: stack.widthAnchor),
            resultLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            resultLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 55)
        ])
        TerminalTheme.style(stack)
        heading.textColor = TerminalTheme.accent
        hint.textColor = TerminalTheme.muted
        updateSelection()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateEnabledActions(busy: Bool, isEnabled: (WindowStateAction) -> Bool) {
        interactionEnabled = !busy
        options = options.map { Option(title: $0.title, action: $0.action, enabled: isEnabled($0.action)) }
        for (index, button) in buttons.enumerated() {
            button.isEnabled = !busy && options[index].enabled
        }
        if !busy, !options[selectedIndex].enabled,
           let index = options.firstIndex(where: { $0.enabled }) { selectedIndex = index }
        updateSelection()
    }

    func showStatus(_ text: String, error: Bool) {
        resultLabel.stringValue = text
        resultLabel.textColor = error ? TerminalTheme.error : TerminalTheme.text
    }

    func handleMonitorShortcut(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard modifiers == .command, let digits = event.charactersIgnoringModifiers,
              let position = Int(digits), (1...9).contains(position) else { return false }
        if !completed, interactionEnabled, !event.isARepeat { transferToMonitor?(position) }
        return true
    }

    private func updateSelection() {
        for (index, button) in buttons.enumerated() {
            button.title = (index == selectedIndex ? "> " : "  ") + options[index].title
            button.contentTintColor = index == selectedIndex ? TerminalTheme.accent : TerminalTheme.text
            button.setAccessibilityValue(index == selectedIndex ? "Selected" : "")
        }
    }

    private func choose(_ index: Int) {
        guard !completed, interactionEnabled, options.indices.contains(index), options[index].enabled else { return }
        if options[index].action == .focus { completed = true }
        window?.makeFirstResponder(self)
        chooseAction?(options[index].action)
    }

    @objc private func actionClicked(_ sender: NSButton) { choose(sender.tag) }

    override func cancelOperation(_ sender: Any?) {
        guard !completed else { return }
        completed = true
        cancel?()
    }

    override func keyDown(with event: NSEvent) {
        if handleMonitorShortcut(event) { return }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard modifiers.isEmpty else { super.keyDown(with: event); return }
        switch event.keyCode {
        case 125, 126:
            let step = event.keyCode == 125 ? 1 : -1
            for offset in 1...options.count {
                let index = (selectedIndex + step * offset + options.count) % options.count
                if options[index].enabled {
                    selectedIndex = index
                    updateSelection()
                    break
                }
            }
        case 36, 76:
            if !event.isARepeat { choose(selectedIndex) }
        case 53: cancelOperation(nil)
        default: super.keyDown(with: event)
        }
    }
}

private final class WindowActionPanel: NSPanel {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard attachedSheet == nil else { return super.performKeyEquivalent(with: event) }
        if let picker = contentView as? WindowActionPickerView, picker.handleMonitorShortcut(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

private final class KeyboardWindow: NSWindow {
    var selectTable: ((Int) -> Void)?
    var refreshWindows: (() -> Void)?
    var transferToMonitor: ((Int) -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard attachedSheet == nil else { return super.performKeyEquivalent(with: event) }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers == .command,
           let characters = event.charactersIgnoringModifiers,
           let position = Int(characters), (1...9).contains(position),
           let transferToMonitor = transferToMonitor {
            if !event.isARepeat { transferToMonitor(position) }
            return true
        }
        if modifiers == .shift, event.keyCode == 15, let refreshWindows = refreshWindows {
            if !event.isARepeat { refreshWindows() }
            return true
        }
        let isEditingText = (firstResponder as? NSTextView)?.isEditable == true
            || (firstResponder as? NSTextField)?.isEditable == true
        if modifiers.isEmpty, !isEditingText,
           let digit = event.charactersIgnoringModifiers, ["1", "2", "3"].contains(digit),
           let selectTable = selectTable {
            if !event.isARepeat { selectTable(Int(digit)!) }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class KeyboardTableView: NSTableView {
    var switchTable: (() -> Void)?
    var selectTable: ((Int) -> Void)?
    var confirmSelection: (() -> Void)?
    var closeSelection: (() -> Void)?
    var showActions: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers == .shift, event.keyCode == 36 || event.keyCode == 76,
           let showActions = showActions {
            if !event.isARepeat { showActions() }
            return
        }
        // Plain digits arrive here without necessarily going through key equivalents.
        // Consume them before NSTableView's incremental row search can use them.
        if modifiers.isEmpty, let digit = event.charactersIgnoringModifiers,
           ["1", "2", "3", "4", "5"].contains(digit) {
            if !event.isARepeat, let position = Int(digit), (1...3).contains(position) {
                selectTable?(position)
            }
            return
        }
        if event.keyCode == 49, modifiers.isEmpty {
            if !event.isARepeat { switchTable?() }
            return
        }
        if (event.keyCode == 51 || event.keyCode == 117), modifiers.isEmpty,
           let closeSelection = closeSelection {
            if !event.isARepeat { closeSelection() }
            return
        }
        if (event.keyCode == 36 || event.keyCode == 76), modifiers.isEmpty {
            if !event.isARepeat { confirmSelection?() }
            return
        }
        super.keyDown(with: event)
    }
}

final class WindowMoverController: NSObject, NSApplicationDelegate, NSTableViewDataSource,
                                   NSTableViewDelegate, NSTextFieldDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var window: NSWindow!
    private var actionPanel: NSPanel?
    private var actionPicker: WindowActionPickerView?
    private var actionWindow: WindowInfo?
    private var actionPanelClosing = false
    private var pendingTableReturn: (selection: WindowTableSelectionRequest, scrollOrigin: NSPoint, activate: Bool)?
    private let table = KeyboardTableView()
    private let applicationsTable = KeyboardTableView()
    private let configurationsTable = KeyboardTableView()
    private let addConfigurationButton = NSButton(title: "Add configuration…", target: nil, action: nil)
    private let editConfigurationButton = NSButton(title: "Edit…", target: nil, action: nil)
    private let runConfigurationButton = NSButton(title: "Run", target: nil, action: nil)
    private let closeConfigurationButton = NSButton(title: "Close configuration", target: nil, action: nil)
    private let removeConfigurationButton = NSButton(title: "Remove", target: nil, action: nil)
    private var configurations: [WindowConfiguration] = {
        guard let data = UserDefaults.standard.data(forKey: "windowConfigurations") else { return [] }
        return (try? JSONDecoder().decode([WindowConfiguration].self, from: data)) ?? []
    }()
    private let configurationRunner = ConfigurationRunner()
    private var configurationSessions: [UUID: [UUID: ConfigurationAssignment]] = [:]
    private var configurationRunning = false
    private var pendingConfigurationReturn = false
    private let addApplicationButton = NSButton(title: "Add application…", target: nil, action: nil)
    private let addScriptButton = NSButton(title: "Add script…", target: nil, action: nil)
    private let openApplicationButton = NSButton(title: "Open", target: nil, action: nil)
    private let removeApplicationButton = NSButton(title: "Remove from list", target: nil, action: nil)
    private var launcherEntries = LauncherEntry.decodeSaved(UserDefaults.standard.data(forKey: "launcherEntries"),
        legacyPaths: UserDefaults.standard.stringArray(forKey: "launcherApplicationPaths") ?? [])
    private var runningScripts = Set<UUID>()
    private var openingApplication = false
    private let refreshButton = NSButton(title: "Refresh", target: nil, action: nil)
    private let helpButton = NSButton(title: "?", target: nil, action: nil)
    private let filterMenuItem = NSMenuItem(title: "On-screen only", action: nil, keyEquivalent: "")
    private let unavailableFilterMenuItem = NSMenuItem(title: "Hide unavailable", action: nil, keyEquivalent: "")
    private let moveButton = NSButton(title: "Move", target: nil, action: nil)
    private let monitorPicker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let transferButton = NSButton(title: "Move to monitor", target: nil, action: nil)
    private let minimizeButton = NSButton(title: "Minimize", target: nil, action: nil)
    private let restoreButton = NSButton(title: "Restore", target: nil, action: nil)
    private let normalizeButton = NSButton(title: "Normalize", target: nil, action: nil)
    private let maximizeButton = NSButton(title: "Maximize", target: nil, action: nil)
    private let closeButton = NSButton(title: "Close", target: nil, action: nil)
    private let xField = NSTextField(string: "")
    private let yField = NSTextField(string: "")
    private let permissionLabel = NSTextField(labelWithString: "")
    private let captureLabel = NSTextField(wrappingLabelWithString: "")
    private let selectionLabel = NSTextField(labelWithString: "Select a window from the list")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let worker = DispatchQueue(label: "local.jakubjanus.windowmover.operations")
    // Access only on worker; repeated maximization preserves the first saved frame.
    private var framesBeforeMaximizing: [WindowKey: WindowBounds] = [:]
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
        window.makeFirstResponder(table)
        NSApp.activate(ignoringOtherApps: true)
        refresh()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard window != nil else { return }
        refresh(keepingStatus: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowDidBecomeKey(_ notification: Notification) {
        if pendingTableReturn != nil { restorePendingTableFocus() }
    }

    private func buildMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit WindowMover", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        menu.addItem(appItem)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let refreshItem = NSMenuItem(title: "Refresh", action: #selector(refreshClicked), keyEquivalent: "r")
        refreshItem.keyEquivalentModifierMask = [.shift]
        refreshItem.target = self
        editMenu.addItem(refreshItem)
        for item in [filterMenuItem, unavailableFilterMenuItem] {
            item.target = self
            item.action = #selector(filterChanged(_:))
            editMenu.addItem(item)
        }
        filterMenuItem.state = model.onlyOnScreen ? .on : .off
        unavailableFilterMenuItem.state = model.hideUnavailable ? .on : .off
        unavailableFilterMenuItem.toolTip = "Hide rows with an unavailable Minimized state."
        editMenu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Accessibility Settings…", action: #selector(openSettings), keyEquivalent: "")
        settingsItem.target = self
        editMenu.addItem(settingsItem)
        editItem.submenu = editMenu
        menu.addItem(editItem)
        NSApp.mainMenu = menu
    }

    private func buildWindow() {
        let keyboardWindow = KeyboardWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 940),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        keyboardWindow.selectTable = { [weak self] position in
            self?.focusTable(at: position)
        }
        keyboardWindow.refreshWindows = { [weak self] in self?.refreshClicked() }
        keyboardWindow.transferToMonitor = { [weak self] position in
            self?.transferToMonitor(at: position)
        }
        window = keyboardWindow
        window.title = "WindowMover"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = TerminalTheme.background
        window.minSize = NSSize(width: 940, height: 900)
        window.delegate = self
        window.center()
        let content = window.contentView!

        let heading = NSTextField(labelWithString: ">_ WindowMover")
        heading.font = .systemFont(ofSize: 24, weight: .semibold)
        let subtitle = NSTextField(labelWithString: "Select a window and arrange it across your monitors.")
        subtitle.textColor = .secondaryLabelColor
        let headingStack = NSStackView(views: [heading, subtitle])
        headingStack.orientation = .vertical
        headingStack.alignment = .leading
        headingStack.spacing = 5
        helpButton.target = self
        helpButton.action = #selector(showKeyboardShortcuts)
        helpButton.bezelStyle = .circular
        helpButton.toolTip = "Show keyboard shortcuts"
        helpButton.setAccessibilityLabel("Keyboard shortcuts")
        helpButton.widthAnchor.constraint(equalToConstant: 30).isActive = true
        helpButton.heightAnchor.constraint(equalToConstant: 30).isActive = true
        let headingRow = NSStackView(views: [headingStack, spacer(), helpButton])
        headingRow.alignment = .centerY
        headingRow.spacing = 12

        permissionLabel.font = .systemFont(ofSize: 13, weight: .medium)
        let permissionRow = NSStackView(views: [permissionLabel, spacer()])
        permissionRow.spacing = 12
        captureLabel.font = .systemFont(ofSize: 12)
        captureLabel.textColor = .secondaryLabelColor

        refreshButton.target = self
        refreshButton.action = #selector(refreshClicked)
        refreshButton.bezelStyle = .rounded
        refreshButton.toolTip = "Refresh the window list (Shift+R)."
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        let toolbar = NSStackView(views: [refreshButton, spacer(), progress, countLabel])
        toolbar.spacing = 14
        countLabel.textColor = .secondaryLabelColor

        let columns: [(String, String, CGFloat)] = [
            ("application", "Application", 160), ("id", "ID", 75),
            ("minimized", "Minimized", 145), ("monitor", "Monitor", 180),
            ("x", "X", 80), ("y", "Y", 80), ("width", "Width", 80),
            ("height", "Height", 80), ("pid", "PID", 70),
            ("onScreen", "On screen", 95), ("title", "Title", 240),
            ("monitorId", "Monitor ID", 100)
        ]
        for (id, title, width) in columns {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.title = title
            column.headerCell = TerminalHeaderCell(textCell: title)
            column.width = width
            column.minWidth = 55
            table.addTableColumn(column)
        }
        table.dataSource = self
        table.delegate = self
        table.usesAlternatingRowBackgroundColors = false
        table.backgroundColor = TerminalTheme.background
        table.gridStyleMask = [.solidHorizontalGridLineMask]
        table.gridColor = TerminalTheme.panel
        table.headerView?.frame.size.height = 30
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.rowHeight = 28
        table.setAccessibilityLabel("Application windows")
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.borderType = .lineBorder
        scroll.backgroundColor = TerminalTheme.background
        scroll.contentView.backgroundColor = TerminalTheme.background

        selectionLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        selectionLabel.lineBreakMode = .byTruncatingMiddle
        for (field, label) in [(xField, "Position X"), (yField, "Position Y")] {
            field.placeholderString = "e.g. -300.5"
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
        normalizeButton.target = self
        normalizeButton.action = #selector(normalizeClicked)
        for button in [minimizeButton, restoreButton, normalizeButton, maximizeButton] { button.bezelStyle = .rounded }
        maximizeButton.toolTip = "Fit the window to its current monitor's usable area without entering fullscreen."
        minimizeButton.toolTip = "Minimize the selected window to the Dock."
        restoreButton.toolTip = "Restore the selected window from the Dock, preserving its monitor, position, and size."
        normalizeButton.toolTip = "Restore the frame saved before maximizing in WindowMover, or toggle the window's native zoom."
        let positionRow = NSStackView(views: [NSTextField(labelWithString: "X"), xField,
                                             NSTextField(labelWithString: "Y"), yField, moveButton,
                                             spacer(), minimizeButton, restoreButton, normalizeButton, maximizeButton])
        positionRow.spacing = 8
        monitorPicker.setAccessibilityLabel("Monitor docelowy")
        monitorPicker.widthAnchor.constraint(equalToConstant: 360).isActive = true
        transferButton.target = self
        transferButton.action = #selector(transferClicked)
        transferButton.bezelStyle = .rounded
        transferButton.toolTip = "Move the selected window to a monitor. Cmd+1…Cmd+9 selects its position in the list."
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.bezelStyle = .rounded
        closeButton.toolTip = "Close the selected window after confirmation (Delete)."
        let monitorRow = NSStackView(views: [NSTextField(labelWithString: "Monitor"), monitorPicker,
                                            transferButton, spacer(), closeButton])
        monitorRow.spacing = 10
        let hint = NSTextField(wrappingLabelWithString: "X/Y set the absolute top-left position in points (X rightward, Y downward). Moving to a monitor centers the window without resizing it.")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.setAccessibilityLabel("Operation result")

        let applicationsHeading = NSTextField(labelWithString: ">_ Applications to launch")
        let applicationsHint = NSTextField(wrappingLabelWithString: "Add an application or script, select an entry, and click Open.")
        for (id, title, width) in [("name", "Application / script", CGFloat(240)), ("path", "Path / command", CGFloat(700))] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.headerCell = TerminalHeaderCell(textCell: title)
            column.width = width
            column.minWidth = 100
            applicationsTable.addTableColumn(column)
        }
        applicationsTable.dataSource = self
        applicationsTable.delegate = self
        applicationsTable.backgroundColor = TerminalTheme.background
        applicationsTable.gridStyleMask = [.solidHorizontalGridLineMask]
        applicationsTable.gridColor = TerminalTheme.panel
        applicationsTable.rowHeight = 28
        applicationsTable.allowsMultipleSelection = false
        applicationsTable.setAccessibilityLabel("Applications to launch")
        let applicationsScroll = NSScrollView()
        applicationsScroll.documentView = applicationsTable
        applicationsScroll.hasVerticalScroller = true
        applicationsScroll.hasHorizontalScroller = true
        applicationsScroll.borderType = .lineBorder
        applicationsScroll.backgroundColor = TerminalTheme.background
        applicationsScroll.contentView.backgroundColor = TerminalTheme.background
        for (button, action) in [(addApplicationButton, #selector(addApplicationClicked)),
                                 (addScriptButton, #selector(addScriptClicked)),
                                 (openApplicationButton, #selector(openApplicationClicked)),
                                 (removeApplicationButton, #selector(removeApplicationClicked))] {
            button.target = self
            button.action = action
            button.bezelStyle = .rounded
        }
        removeApplicationButton.toolTip = "Remove the saved entry without deleting files from disk."
        let addLauncherRow = NSStackView(views: [addApplicationButton, addScriptButton, spacer()])
        addLauncherRow.spacing = 10
        let applicationsToolbar = NSStackView(views: [openApplicationButton, spacer(), removeApplicationButton])
        applicationsToolbar.spacing = 10
        let configurationsHeading = NSTextField(labelWithString: ">_ Configurations")
        let configurationsHint = NSTextField(wrappingLabelWithString: "Launch a set of applications on selected monitors.")
        for (id, title, width) in [("name", "Configuration", CGFloat(180)), ("layout", "Layout / windows", CGFloat(400))] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.headerCell = TerminalHeaderCell(textCell: title)
            column.width = width
            column.minWidth = 100
            configurationsTable.addTableColumn(column)
        }
        configurationsTable.dataSource = self
        configurationsTable.delegate = self
        configurationsTable.backgroundColor = TerminalTheme.background
        configurationsTable.gridStyleMask = [.solidHorizontalGridLineMask]
        configurationsTable.gridColor = TerminalTheme.panel
        configurationsTable.rowHeight = 28
        configurationsTable.allowsMultipleSelection = false
        configurationsTable.setAccessibilityLabel("Application configurations")
        let configurationsScroll = NSScrollView()
        configurationsScroll.documentView = configurationsTable
        configurationsScroll.hasVerticalScroller = true
        configurationsScroll.hasHorizontalScroller = true
        configurationsScroll.borderType = .lineBorder
        configurationsScroll.backgroundColor = TerminalTheme.background
        configurationsScroll.contentView.backgroundColor = TerminalTheme.background
        for (button, action) in [(addConfigurationButton, #selector(addConfigurationClicked)),
                                 (editConfigurationButton, #selector(editConfigurationClicked)),
                                 (runConfigurationButton, #selector(runConfigurationClicked)),
                                 (closeConfigurationButton, #selector(closeConfigurationClicked)),
                                 (removeConfigurationButton, #selector(removeConfigurationClicked))] {
            button.target = self
            button.action = action
            button.bezelStyle = .rounded
        }
        let configurationEditRow = NSStackView(views: [addConfigurationButton, editConfigurationButton, spacer()])
        configurationEditRow.spacing = 8
        let configurationRunRow = NSStackView(views: [runConfigurationButton, closeConfigurationButton, spacer(), removeConfigurationButton])
        configurationRunRow.spacing = 8
        let launcherSection = NSStackView(views: [applicationsHeading, applicationsHint, applicationsScroll,
                                                  addLauncherRow, applicationsToolbar])
        let configurationSection = NSStackView(views: [configurationsHeading, configurationsHint, configurationsScroll,
                                                       configurationEditRow, configurationRunRow])
        for section in [launcherSection, configurationSection] {
            section.orientation = .vertical
            section.alignment = .leading
            section.spacing = 8
            for child in section.arrangedSubviews { child.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true }
        }
        let lowerTables = NSStackView(views: [launcherSection, configurationSection])
        lowerTables.orientation = .horizontal
        lowerTables.alignment = .top
        lowerTables.distribution = .fillEqually
        lowerTables.spacing = 16
        configurationsScroll.heightAnchor.constraint(equalToConstant: 110).isActive = true
        let root = NSStackView(views: [headingRow, permissionRow, captureLabel, toolbar, scroll,
                                      selectionLabel, positionRow, monitorRow, hint, lowerTables, statusLabel])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 8
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -22),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 140),
            applicationsScroll.heightAnchor.constraint(equalToConstant: 110),
            statusLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 38),
            progress.widthAnchor.constraint(equalToConstant: 16),
            progress.heightAnchor.constraint(equalToConstant: 16)
        ])
        for view in [headingRow, permissionRow, captureLabel, toolbar, scroll, selectionLabel, positionRow, monitorRow, hint,
                     lowerTables, statusLabel] {
            view.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        }
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        statusLabel.setContentHuggingPriority(.required, for: .vertical)
        TerminalTheme.style(root)
        heading.font = .monospacedSystemFont(ofSize: 24, weight: .semibold)
        heading.textColor = TerminalTheme.accent
        helpButton.font = .monospacedSystemFont(ofSize: 15, weight: .semibold)
        applicationsHeading.textColor = TerminalTheme.accent
        configurationsHeading.textColor = TerminalTheme.accent
        configurationsHint.textColor = TerminalTheme.muted
        applicationsHint.textColor = TerminalTheme.muted
        selectionLabel.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        selectionLabel.textColor = TerminalTheme.accent
        for label in [subtitle, captureLabel, countLabel, hint] {
            label.textColor = TerminalTheme.muted
        }
        closeButton.contentTintColor = TerminalTheme.error
        table.closeSelection = { [weak self] in self?.closeClicked() }
        table.switchTable = { [weak self] in self?.focusTable(applications: true) }
        applicationsTable.switchTable = { [weak self] in self?.focusTable(at: 3) }
        configurationsTable.switchTable = { [weak self] in self?.focusTable(applications: false) }
        for keyboardTable in [table, applicationsTable, configurationsTable] {
            keyboardTable.selectTable = { [weak self] position in
                self?.focusTable(at: position)
            }
        }
        table.confirmSelection = { [weak self] in self?.focusSelectedWindow() }
        applicationsTable.confirmSelection = { [weak self] in self?.openApplicationClicked() }
        configurationsTable.confirmSelection = { [weak self] in self?.runConfigurationClicked() }
        configurationsTable.toolTip = "3: configurations. Space: windows. Enter: run the selected configuration."
        table.showActions = { [weak self] in self?.showWindowActions() }
        table.toolTip = "1: windows. 2 or Space: applications. Enter: activate the selected window and restore it if minimized. Shift+Enter: choose an action. Delete: close the selected window after confirmation."
        applicationsTable.toolTip = "2: applications. 3 or Space: configurations. 1: windows. Enter: open the selected entry."
        updateControls()
    }

    @objc private func showKeyboardShortcuts() {
        guard window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "Keyboard shortcuts"
        alert.informativeText = "Shortcuts apply while WindowMover has keyboard focus."
        let text = NSTextField(wrappingLabelWithString: """
        TABLES
        1 / 2 / 3       Windows / Applications / Configurations
        Space           Next table
        ↑ / ↓           Select a row

        SELECTED WINDOW
        Enter           Focus the window; restore it if minimized
        Shift+Enter     Open the actions panel
        Delete          Close the window after confirmation
        Cmd+1…Cmd+9     Move to monitor by its list position
        Shift+R         Refresh the window list

        ACTIONS PANEL
        ↑ / ↓           Select an action
        Enter           Run the selected action
        Esc             Close the panel and return to the table
        Cmd+1…Cmd+9     Move the assigned window to a monitor
        Focus           Close the panel and focus the window

        APPLICATIONS, SCRIPTS & CONFIGURATIONS
        Enter           Open an entry or run a configuration

        Text fields accept digits normally.
        In close confirmations: Enter = Yes, Esc = No.
        """)
        text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        text.textColor = TerminalTheme.text
        text.isSelectable = true
        text.preferredMaxLayoutWidth = 540
        text.frame = NSRect(x: 0, y: 0, width: 540, height: 370)
        text.setAccessibilityLabel("Keyboard shortcuts reference")
        alert.accessoryView = text
        alert.addButton(withTitle: "Close")
        alert.window.appearance = NSAppearance(named: .darkAqua)
        let previousResponder = window.firstResponder
        alert.beginSheetModal(for: window) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, !self.busy else { return }
                if let previousResponder = previousResponder { self.window.makeFirstResponder(previousResponder) }
            }
        }
    }

    private func focusTable(at position: Int) {
        pendingConfigurationReturn = false
        guard position == 3 else { focusTable(applications: position == 2); return }
        pendingTableReturn = nil
        guard window.makeFirstResponder(configurationsTable) else { return }
        if configurationsTable.selectedRow < 0, !configurations.isEmpty {
            configurationsTable.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        if configurationsTable.selectedRow >= 0 { configurationsTable.scrollRowToVisible(configurationsTable.selectedRow) }
    }

    private func focusTable(applications: Bool) {
        pendingConfigurationReturn = false
        pendingTableReturn = nil
        let destination = applications ? applicationsTable : table
        guard window.makeFirstResponder(destination) else { return }
        let count = applications ? launcherEntries.count : rows.count
        if destination.selectedRow < 0, count > 0 {
            destination.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        if destination.selectedRow >= 0 { destination.scrollRowToVisible(destination.selectedRow) }
    }

    private func showWindowActions() {
        guard !busy, actionPanel == nil, let selected = model.selectedWindow else { return }
        pendingTableReturn = nil
        let tableScrollOrigin = table.enclosingScrollView?.contentView.bounds.origin ?? .zero
        updatePermissions()
        guard trusted else {
            showStatus("Enable Accessibility for WindowMover to perform window actions.", error: true)
            return
        }
        let panel = WindowActionPanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 400),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Window actions"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = TerminalTheme.background
        panel.level = .floating
        panel.hidesOnDeactivate = false
        let picker = WindowActionPickerView(
            windowDescription: "\(selected.application) · ID \(selected.windowId) · \(selected.title ?? "untitled")",
            options: [
                .init(title: "Focus", action: .focus, enabled: trusted),
                .init(title: "Minimize", action: .minimize, enabled: minimizeButton.isEnabled),
                .init(title: "Restore", action: .restore, enabled: restoreButton.isEnabled),
                .init(title: "Normalize", action: .normalize, enabled: normalizeButton.isEnabled),
                .init(title: "Maximize", action: .maximize, enabled: maximizeButton.isEnabled)
            ])
        panel.contentView = picker
        var focusAfterClosing = false
        picker.chooseAction = { [weak self, weak panel] action in
            guard let self = self, let panel = panel, !self.busy else { return }
            if action == .focus {
                focusAfterClosing = true
                self.actionPanelClosing = true
                self.window.endSheet(panel, returnCode: .OK)
            } else {
                self.performWindowStateAction(action, selectedWindow: selected)
            }
        }
        picker.transferToMonitor = { [weak self] position in
            self?.transferToMonitor(at: position)
        }
        picker.cancel = { [weak self, weak panel] in
            guard let self = self, let panel = panel else { return }
            self.actionPanelClosing = true
            self.window.endSheet(panel, returnCode: .cancel)
        }
        actionPanel = panel
        actionPicker = picker
        actionWindow = selected
        actionPanelClosing = false
        window.beginSheet(panel) { [weak self] _ in
            guard let self = self else { return }
            self.actionPanel = nil
            self.actionPicker = nil
            self.actionWindow = nil
            self.actionPanelClosing = false
            if focusAfterClosing {
                // Activate only after the sheet has closed, so it cannot take focus back.
                self.focusSelectedWindow(selectedWindow: selected)
            } else {
                self.pendingTableReturn = (WindowTableSelectionRequest(preferred: WindowKey(selected)), tableScrollOrigin, false)
                // A refresh disables the table and can discard first-responder status.
                // Restore it after queued work finishes and after AppKit dismisses the sheet.
                if self.busy {
                    self.pendingRefresh.request(keepingStatus: true)
                } else if let keepingStatus = self.pendingRefresh.take() {
                    self.refresh(keepingStatus: keepingStatus)
                } else {
                    self.restorePendingTableFocus()
                }
            }
        }
        updateControls()
        restoreActionPanelFocus()
    }

    private func restoreActionPanelFocus() {
        guard !actionPanelClosing, let panel = actionPanel, let picker = actionPicker,
              panel.sheetParent === window else { return }
        // Restoring a target from the Dock can activate its owner during the animation.
        // Keep this palette visible, and return keyboard input to it after the operation.
        panel.level = .floating
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(picker)
    }

    private func restorePendingTableFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.busy, self.actionPanel == nil,
                  self.window.attachedSheet == nil, let saved = self.pendingTableReturn else { return }
            if saved.activate, !NSApp.isActive {
                // Activation triggers another refresh; keep the request until that refresh completes.
                NSApp.activate(ignoringOtherApps: true)
                return
            }
            self.pendingTableReturn = nil
            let selectedIndex = saved.selection.index(in: self.rows)
            self.model.select(selectedIndex.map { self.rows[$0] })
            self.reloading = true
            if let index = selectedIndex {
                self.table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
                if let scroll = self.table.enclosingScrollView {
                    let clip = scroll.contentView
                    clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: saved.scrollOrigin,
                                                                   size: clip.bounds.size)).origin)
                    scroll.reflectScrolledClipView(clip)
                }
                self.table.scrollRowToVisible(index)
            } else {
                self.table.deselectAll(nil)
            }
            self.reloading = false
            self.updateSelectionFields()
            self.window.makeKeyAndOrderFront(nil)
            self.window.makeFirstResponder(self.table)
        }
    }

    private func focusSelectedWindow(selectedWindow: WindowInfo? = nil) {
        guard !busy else { return }
        updatePermissions()
        guard trusted else {
            showStatus("Enable Accessibility for WindowMover to activate the selected window.", error: true)
            return
        }
        guard let selected = selectedWindow ?? model.selectedWindow else { return }
        busy = true
        updateControls()
        showStatus("Activating window \(selected.windowId)…")
        worker.async {
            let result = Result { () throws -> AXUIElement in
                let element = try resolveWindow(selected.windowId, expectedPID: selected.pid)
                let target = AccessibilityTarget(window: element)
                let minimized = try retryAccessibilityRead { try target.isMinimized() }
                if minimized {
                    guard try restoreWindow(target: target) else {
                        throw ScriptError("Window restoration was not confirmed. Try again after refreshing the list.")
                    }
                }
                return element
            }
            DispatchQueue.main.async {
                switch result {
                case .failure(let error):
                    self.showStatus(String(describing: error), error: true)
                    self.finishAction()
                case .success(let element):
                    guard let app = NSRunningApplication(processIdentifier: selected.pid),
                          app.activate(options: [.activateIgnoringOtherApps]) else {
                        self.showStatus("Could not activate the selected window's application.", error: true)
                        self.finishAction()
                        return
                    }
                    self.worker.async {
                        // Raise the exact resolved window after activating its owner.
                        // Some apps do not expose writable main/focused attributes.
                        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
                        AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
                        let error = AXUIElementPerformAction(element, kAXRaiseAction as CFString)
                        DispatchQueue.main.async {
                            self.showStatus(error == .success
                                ? "Activated window \(selected.windowId)."
                                : "Activated the application, but could not raise the selected window (Accessibility \(error.rawValue)).",
                                error: error != .success)
                            self.finishAction()
                        }
                    }
                }
            }
        }
    }

    private func spacer() -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }

    private func updatePermissions() {
        trusted = AXIsProcessTrusted()
        permissionLabel.stringValue = trusted ? "● Accessibility: enabled" : "● Accessibility: enable access for WindowMover"
        permissionLabel.textColor = trusted ? TerminalTheme.accent : TerminalTheme.warning
        captureLabel.stringValue = CGPreflightScreenCaptureAccess()
            ? "Window titles: Screen Recording access is enabled."
            : "Other applications' window titles may be unavailable. Optionally enable Screen Recording for WindowMover; moving windows does not require it."
        updateControls()
    }

    private func updateControls() {
        let hasApplication = launcherEntries.indices.contains(applicationsTable.selectedRow)
        openApplicationButton.isEnabled = hasApplication && !openingApplication && !configurationRunning
            && !runningScripts.contains(launcherEntries[applicationsTable.selectedRow].id)
        removeApplicationButton.isEnabled = hasApplication && !configurationRunning
        addApplicationButton.isEnabled = !configurationRunning
        addScriptButton.isEnabled = !configurationRunning
        applicationsTable.isEnabled = !configurationRunning
        let selectedConfiguration = configurations.indices.contains(configurationsTable.selectedRow)
            ? configurations[configurationsTable.selectedRow] : nil
        let assignedCount = selectedConfiguration.flatMap { configurationSessions[$0.id]?.count } ?? 0
        let configurationReady = !busy && !configurationRunning
        addConfigurationButton.isEnabled = !configurationRunning && !launcherEntries.isEmpty
        editConfigurationButton.isEnabled = !configurationRunning && selectedConfiguration != nil
        editConfigurationButton.toolTip = "Edit the selected configuration's entries and layout."
        runConfigurationButton.isEnabled = configurationReady && trusted && selectedConfiguration != nil
            && !openingApplication && runningScripts.isEmpty
        closeConfigurationButton.isEnabled = configurationReady && trusted && assignedCount > 0
        removeConfigurationButton.isEnabled = !configurationRunning && selectedConfiguration != nil
        removeConfigurationButton.toolTip = "Remove the configuration definition. Its open windows remain open."
        configurationsTable.isEnabled = !configurationRunning
        let hasSelection = model.selectedWindow != nil
        refreshButton.isEnabled = !busy
        filterMenuItem.isEnabled = !busy
        unavailableFilterMenuItem.isEnabled = !busy
        filterMenuItem.state = model.onlyOnScreen ? .on : .off
        unavailableFilterMenuItem.state = model.hideUnavailable ? .on : .off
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
        normalizeButton.isEnabled = !busy && trusted && hasSelection && minimized != true
        maximizeButton.isEnabled = !busy && trusted && hasSelection && !displays.isEmpty
        if let selected = actionWindow {
            let minimized = model.minimizedStates[WindowKey(selected)]
            actionPicker?.updateEnabledActions(busy: busy) { action in
                guard trusted else { return false }
                switch action {
                case .restore: return minimized != false
                case .normalize: return minimized != true
                case .maximize: return !displays.isEmpty && minimized != true
                case .focus, .minimize: return true
                }
            }
        }
        if busy { progress.startAnimation(nil) } else { progress.stopAnimation(nil) }
    }

    private func showStatus(_ text: String, error: Bool = false) {
        statusLabel.stringValue = text
        statusLabel.textColor = error ? TerminalTheme.error : TerminalTheme.text
        actionPicker?.showStatus(text, error: error)
    }


    private var emptyListMessage: String {
        model.hideUnavailable
            ? "No windows match the filters. Disable Hide unavailable to include windows without a readable minimization state."
            : "No windows match the filter."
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
        countLabel.stringValue = "Windows: \(rows.count)"
        updateSelectionFields()
    }

    private func updateSelectionFields() {
        if let selected = model.selectedWindow {
            selectionLabel.stringValue = "\(selected.application) · ID \(selected.windowId) · PID \(selected.pid)"
            xField.stringValue = String(selected.bounds.x)
            yField.stringValue = String(selected.bounds.y)
        } else {
            selectionLabel.stringValue = "Select a window from the list"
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
        for (index, display) in displays.enumerated() {
            let shortcut = index < 9 ? " · ⌘\(index + 1)" : ""
            let item = NSMenuItem(title: "\(display.monitor.name) · ID \(display.monitor.id)\(shortcut)", action: nil, keyEquivalent: "")
            item.representedObject = display.monitor.id
            monitorPicker.menu?.addItem(item)
        }
        if let index = displays.firstIndex(where: { $0.monitor.id == previousID }) {
            monitorPicker.selectItem(at: index)
        }
        if displays.isEmpty {
            monitorPicker.addItem(withTitle: "No monitors available")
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
        let pinnedWindow = actionWindow
        busy = true
        updateControls()
        if !keepingStatus { showStatus("Reading the window list…") }
        worker.async {
            let result = Result { () throws -> ([WindowInfo], [WindowKey: Bool]) in
                let windows = try readWindows(displays: displays)
                var stateCandidates = windows.filter { $0.pid != ownPID }
                if let pinnedWindow = pinnedWindow,
                   !stateCandidates.contains(where: { WindowKey($0) == WindowKey(pinnedWindow) }) {
                    // A minimized target can disappear from Core Graphics while the action panel stays open.
                    stateCandidates.append(pinnedWindow)
                }
                let states = readMinimizedStates(windows: stateCandidates)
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
                            self.showStatus("The selected window is no longer available. Select another window.")
                        } else {
                            self.showStatus(self.rows.isEmpty ? self.emptyListMessage : "Select a window, enter X and Y, then click Move.")
                        }
                    }
                case .failure(let error):
                    self.model.update([])
                    self.reloadRows()
                    self.showStatus(String(describing: error), error: true)
                }
                self.updateControls()
                self.restoreActionPanelFocus()
                if let keepingStatus = self.pendingRefresh.take() {
                    self.refresh(keepingStatus: keepingStatus)
                } else {
                    self.restorePendingTableFocus()
                    self.restorePendingConfigurationFocus()
                }
            }
        }
    }

    private func finishAction() {
        restoreActionPanelFocus()
        // Let Dock/window animations settle before taking the next Core Graphics snapshot.
        // Keep controls locked and collect refresh requests during this non-blocking delay.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            self.restoreActionPanelFocus()
            self.busy = false
            let keepingStatus = self.pendingRefresh.take() ?? true
            self.refresh(keepingStatus: keepingStatus)
        }
    }

    @objc private func refreshClicked() { refresh() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(filterChanged(_:)) || menuItem.action == #selector(refreshClicked) {
            return !busy && actionPanel == nil
        }
        return true
    }

    @objc private func filterChanged(_ sender: NSMenuItem) {
        guard !busy else { return }
        if sender === filterMenuItem {
            model.setFilter(!model.onlyOnScreen)
        } else if sender === unavailableFilterMenuItem {
            model.setHideUnavailable(!model.hideUnavailable)
        } else { return }
        reloadRows()
        showStatus(rows.isEmpty ? emptyListMessage : "Filters applied.")
        refresh(keepingStatus: true)
    }

    @objc private func openSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        if !NSWorkspace.shared.open(url) {
            showStatus("Open System Settings → Privacy & Security → Accessibility and enable WindowMover.", error: true)
            refresh(keepingStatus: true)
        }
    }

    @objc private func moveClicked() {
        guard let requested = positionFromFields(x: xField.stringValue, y: yField.stringValue) else { return }
        performMove(position: requested)
    }

    private func transferToMonitor(at position: Int) {
        guard !busy, (1...9).contains(position) else { return }
        // Rebuild both the dropdown and shortcut mapping from the same current screen list.
        updateDisplayMenu()
        guard displays.indices.contains(position - 1) else {
            showStatus("No monitor at position \(position). Available monitors: \(displays.count).", error: true)
            return
        }
        guard (actionWindow ?? model.selectedWindow) != nil else {
            showStatus("Select a window to move it to a monitor.")
            return
        }
        monitorPicker.selectItem(at: position - 1)
        transferClicked()
    }

    @objc private func transferClicked() {
        guard !busy, let id = chosenDisplayID else { return }
        // Refresh usable areas immediately before transfer: the Dock or menu bar may have changed.
        let currentDisplays = connectedDisplays()
        guard let target = currentDisplays.first(where: { $0.monitor.id == id }) else {
            showStatus("The monitor was disconnected. Select another monitor.", error: true)
            refresh(keepingStatus: true)
            return
        }
        performMove(display: target)
    }

    @objc private func minimizeClicked() { performWindowStateAction(.minimize) }
    @objc private func maximizeClicked() { performWindowStateAction(.maximize) }
    @objc private func restoreClicked() { performWindowStateAction(.restore) }
    @objc private func normalizeClicked() { performWindowStateAction(.normalize) }

    @objc private func closeClicked() {
        guard !busy, actionPanel == nil, window.attachedSheet == nil else { return }
        updatePermissions()
        guard trusted, let selected = model.selectedWindow else { return }
        let scrollOrigin = table.enclosingScrollView?.contentView.bounds.origin ?? .zero
        let closeRow = rows.firstIndex(where: { WindowKey($0) == WindowKey(selected) }) ?? table.selectedRow
        let selectionAfterClose = WindowTableSelectionRequest.afterClosing(row: closeRow, windows: rows)
        busy = true
        updateControls()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Are you sure you want to close this window?"
        alert.informativeText = "\(selected.application) · ID \(selected.windowId)\n\(selected.title ?? "Untitled")"
        let yesButton = alert.addButton(withTitle: "Yes")
        yesButton.keyEquivalent = "\r"
        alert.addButton(withTitle: "No").keyEquivalent = "\u{1b}"
        alert.window.appearance = NSAppearance(named: .darkAqua)
        alert.window.defaultButtonCell = yesButton.cell as? NSButtonCell
        alert.window.initialFirstResponder = yesButton
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self else { return }
            let confirmed = response == .alertFirstButtonReturn
            self.pendingTableReturn = (confirmed ? selectionAfterClose : WindowTableSelectionRequest(preferred: WindowKey(selected)),
                                       scrollOrigin, true)
            guard response == .alertFirstButtonReturn else {
                self.busy = false
                self.showStatus("Cancelled closing window \(selected.windowId).")
                self.refresh(keepingStatus: self.pendingRefresh.take() ?? true)
                return
            }
            self.showStatus("Closing window \(selected.windowId)…")
            self.worker.async {
                let result = Result { () throws -> CloseRequestResult in
                    let element = try resolveWindow(selected.windowId, expectedPID: selected.pid)
                    return try AccessibilityTarget(window: element).requestClose(windowID: selected.windowId,
                                                                                pid: selected.pid)
                }
                DispatchQueue.main.async {
                    switch result {
                    case .success(.submitted):
                        self.showStatus("Requested closure of window \(selected.windowId). If the application asks to save changes, answer its dialog.")
                    case .success(.closed):
                        self.showStatus("Window \(selected.windowId) was closed.")
                    case .success(.unconfirmed):
                        self.showStatus("Closure of window \(selected.windowId) was not confirmed (Accessibility -25204). Check for a save dialog. The command was not repeated.", error: true)
                    case .failure(let error):
                        self.showStatus(String(describing: error), error: true)
                    }
                    self.finishAction()
                }
            }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.window.attachedSheet === alert.window else { return }
            alert.window.makeFirstResponder(yesButton)
        }
    }

    private func performWindowStateAction(_ action: WindowStateAction, selectedWindow: WindowInfo? = nil) {
        if action == .focus {
            focusSelectedWindow(selectedWindow: selectedWindow)
            return
        }
        guard !busy else { return }
        updatePermissions()
        guard trusted, let selected = selectedWindow ?? model.selectedWindow else {
            refresh(keepingStatus: true)
            return
        }
        // Snapshot current usable areas on the main thread, independently of the monitor picker.
        let currentDisplays = connectedDisplays()
        busy = true
        updateControls()
        switch action {
        case .focus: return // Routed through focusSelectedWindow above.
        case .maximize: showStatus("Maximizing window \(selected.windowId)…")
        case .minimize: showStatus("Minimizing window \(selected.windowId)…")
        case .restore: showStatus("Restoring window \(selected.windowId)…")
        case .normalize: showStatus("Normalizing window \(selected.windowId)…")
        }
        worker.async {
            let result = Result { () throws -> (String, Bool) in
                let window: AXUIElement
                do {
                    window = try resolveWindow(selected.windowId, expectedPID: selected.pid)
                } catch {
                    // Resolution precedes all writes: distinguish it from a partial operation.
                    throw ScriptError("\(error) The window state was not changed; the list will refresh.")
                }
                let target = AccessibilityTarget(window: window)
                let key = WindowKey(selected)
                if action == .normalize {
                    try target.validate()
                    if let frame = self.framesBeforeMaximizing[key] {
                        let activeDisplays = currentDisplays.filter { CGDisplayIsActive($0.monitor.id) != 0 }
                        guard monitorForWindow(frame, displays: activeDisplays) != nil else {
                            throw ScriptError("The monitor containing the saved position is unavailable. Reconnect it before normalizing the window.")
                        }
                        let restored = try restoreWindowFrame(frame, target: target)
                        if restored { self.framesBeforeMaximizing.removeValue(forKey: key) }
                        return restored
                            ? ("Restored the size and position of window \(selected.windowId) from before maximization.", false)
                            : ("The application constrained restoration of window \(selected.windowId). The saved frame is retained for another attempt.", true)
                    }
                    let acknowledged = try target.requestZoom()
                    return acknowledged
                        ? ("Sent the native zoom/restore command to window \(selected.windowId).", false)
                        : ("The application did not confirm resizing window \(selected.windowId) in time. The command was not repeated; check the result.", true)
                }
                if action == .maximize {
                    let activeDisplays = currentDisplays.filter { CGDisplayIsActive($0.monitor.id) != 0 }
                    try target.validate()
                    try target.validateResize()
                    if self.framesBeforeMaximizing[key] == nil {
                        self.framesBeforeMaximizing[key] = try target.bounds()
                    }
                    let maximized = try maximizeWindow(target: target, displays: activeDisplays)
                    let bounds = maximized.actual
                    return maximized.success
                        ? ("Window \(selected.windowId) was fitted to monitor \(maximized.monitor.name) (ID \(maximized.monitor.id)).", false)
                        : ("The application or macOS constrained maximization. Position: (\(bounds.x), \(bounds.y)); size: \(bounds.width) × \(bounds.height).", true)
                }
                if action == .restore {
                    let restored = try restoreWindow(target: target)
                    return restored
                        ? ("Window \(selected.windowId) was restored from the Dock, preserving its monitor and Space.", false)
                        : ("Requested restoration of window \(selected.windowId), but its state is not yet confirmed. The list will refresh.", true)
                }
                let minimized = try minimizeWindow(target: target)
                return minimized
                    ? ("Window \(selected.windowId) was minimized to the Dock.", false)
                    : ("Requested minimization of window \(selected.windowId), but its state is not yet confirmed. The list will refresh.", true)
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
            showStatus("Enable Accessibility for WindowMover in System Settings, then return to the application.", error: true)
            refresh(keepingStatus: true)
            return
        }
        guard let selected = actionWindow ?? model.selectedWindow else {
            refresh(keepingStatus: true)
            return
        }
        busy = true
        updateControls()
        showStatus("Setting the position of window \(selected.windowId)…")
        worker.async {
            let result = Result { () throws -> (Position, MoveResult) in
                let requested: Position
                if let display = display {
                    guard CGDisplayIsActive(display.monitor.id) != 0 else {
                        throw ScriptError("The monitor was disconnected. Refresh the list and try again.")
                    }
                    // Re-read size: the selected window may have been resized since the last refresh.
                    let currentWindows = try readWindows(displays: [display])
                    guard let current = currentWindows.first(where: { WindowKey($0) == WindowKey(selected) }) else {
                        throw ScriptError("The selected window is no longer available. Refresh the list.")
                    }
                    requested = try centeredPosition(window: current.bounds, on: display)
                } else if let position = position {
                    requested = position
                } else {
                    throw ScriptError("No target position was provided.")
                }
                let window = try resolveWindow(selected.windowId, expectedPID: selected.pid)
                return try moveWindow(id: selected.windowId, to: requested, target: AccessibilityTarget(window: window))
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let (before, moved)):
                    let actual = moved.actualPosition
                    self.showStatus(moved.success
                        ? "Window \(moved.windowId): (\(before.x), \(before.y)) → (\(actual.x), \(actual.y))."
                        : "Could not reach (\(moved.requestedPosition.x), \(moved.requestedPosition.y)). Actual position: (\(actual.x), \(actual.y)). The application or macOS constrained the move.", error: !moved.success)
                case .failure(let error):
                    self.showStatus(String(describing: error), error: true)
                }
                self.finishAction()
            }
        }
    }

    private var selectedConfiguration: WindowConfiguration? {
        let index = configurationsTable.selectedRow
        return configurations.indices.contains(index) ? configurations[index] : nil
    }

    private func saveConfigurations() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(configurations), forKey: "windowConfigurations")
        } catch { showStatus("Could not save configurations: \(error.localizedDescription)", error: true) }
    }

    @objc private func addConfigurationClicked() { editConfiguration(nil) }
    @objc private func editConfigurationClicked() {
        guard let configuration = selectedConfiguration else { return }
        editConfiguration(configuration)
    }

    private func editConfiguration(_ configuration: WindowConfiguration?) {
        guard !configurationRunning, window.attachedSheet == nil,
              configuration != nil || !launcherEntries.isEmpty else { return }
        let editor = ConfigurationEditorView(launchers: launcherEntries, displays: connectedDisplays(), configuration: configuration)
        let alert = NSAlert()
        alert.messageText = configuration == nil ? "Add configuration" : "Edit configuration"
        alert.informativeText = "Each item assigns one window to a monitor and a size mode."
        alert.accessoryView = editor
        let save = alert.addButton(withTitle: "Save")
        save.isEnabled = editor.configuration != nil
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        editor.validityChanged = { [weak save] valid in save?.isEnabled = valid }
        alert.window.appearance = NSAppearance(named: .darkAqua)
        alert.window.initialFirstResponder = editor.nameField
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self, response == .alertFirstButtonReturn, let updated = editor.configuration else { return }
            let index: Int
            if let existing = self.configurations.firstIndex(where: { $0.id == updated.id }) {
                let keep = configurationAssignmentIDsToKeep(previous: self.configurations[existing], updated: updated)
                self.configurationSessions[updated.id] = (self.configurationSessions[updated.id] ?? [:])
                    .filter { keep.contains($0.key) }
                self.configurations[existing] = updated
                index = existing
            } else {
                self.configurations.append(updated)
                index = self.configurations.count - 1
            }
            self.saveConfigurations()
            self.configurationsTable.reloadData()
            self.configurationsTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            self.configurationsTable.scrollRowToVisible(index)
            self.updateControls()
            self.pendingConfigurationReturn = true
            self.restorePendingConfigurationFocus()
        }
    }

    @objc private func removeConfigurationClicked() {
        guard !configurationRunning, let configuration = selectedConfiguration else { return }
        let index = configurationsTable.selectedRow
        configurations.remove(at: index)
        configurationSessions.removeValue(forKey: configuration.id)
        saveConfigurations()
        configurationsTable.reloadData()
        if !configurations.isEmpty {
            configurationsTable.selectRowIndexes(IndexSet(integer: min(index, configurations.count - 1)), byExtendingSelection: false)
        }
        updateControls()
        showStatus("Removed configuration \(configuration.name). Its open windows remain open.")
    }

    @objc private func runConfigurationClicked() {
        guard !busy, !configurationRunning, !openingApplication, runningScripts.isEmpty,
              window.attachedSheet == nil, let configuration = selectedConfiguration else { return }
        updatePermissions()
        guard trusted else { showStatus("Enable Accessibility for WindowMover to arrange configuration windows.", error: true); return }
        let displays = connectedDisplays()
        let reserved = Set(configurationSessions.filter { $0.key != configuration.id }
            .flatMap { $0.value.values.map { WindowKey($0.window) } })
        configurationRunning = true
        busy = true
        updateControls()
        showStatus("Launching configuration \(configuration.name)…")
        configurationRunner.run(configuration, displays: displays, existing: configurationSessions[configuration.id] ?? [:],
                                excluded: reserved, progress: { [weak self] text in self?.showStatus(text) }) { [weak self] result in
            self?.finishConfiguration(configuration, outcome: result)
        }
    }

    @objc private func closeConfigurationClicked() {
        guard !busy, !configurationRunning, window.attachedSheet == nil,
              let configuration = selectedConfiguration,
              let assignments = configurationSessions[configuration.id], !assignments.isEmpty else { return }
        updatePermissions()
        guard trusted else { showStatus("Enable Accessibility for WindowMover to close configuration windows.", error: true); return }
        configurationRunning = true
        busy = true
        updateControls()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Close the windows assigned to “\(configuration.name)”?"
        alert.informativeText = "Only the \(assignments.count) assigned windows are affected. Answer any save prompts in the applications' dialogs."
        let yes = alert.addButton(withTitle: "Yes")
        yes.keyEquivalent = "\r"
        alert.addButton(withTitle: "No").keyEquivalent = "\u{1b}"
        alert.window.appearance = NSAppearance(named: .darkAqua)
        alert.window.initialFirstResponder = yes
        alert.window.defaultButtonCell = yes.cell as? NSButtonCell
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self else { return }
            if response == .alertFirstButtonReturn {
                self.showStatus("Closing windows for configuration \(configuration.name)…")
                self.configurationRunner.close(configuration, assignments: assignments) { [weak self] result in
                    self?.finishConfiguration(configuration, outcome: result)
                }
            } else {
                self.configurationRunning = false
                self.busy = false
                self.pendingConfigurationReturn = true
                self.refresh(keepingStatus: self.pendingRefresh.take() ?? true)
            }
        }
    }

    private func finishConfiguration(_ configuration: WindowConfiguration, outcome: ConfigurationOutcome) {
        configurationSessions[configuration.id] = outcome.assignments
        configurationRunning = false
        configurationsTable.reloadData()
        showStatus(outcome.message, error: outcome.error)
        pendingConfigurationReturn = true
        finishAction()
    }

    private func restorePendingConfigurationFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.pendingConfigurationReturn, !self.busy, NSApp.isActive,
                  self.window.attachedSheet == nil, self.actionPanel == nil else { return }
            self.pendingConfigurationReturn = false
            self.window.makeKeyAndOrderFront(nil)
            self.window.makeFirstResponder(self.configurationsTable)
        }
    }

    private func saveLauncherEntries() {
        do {
            let data = try JSONEncoder().encode(launcherEntries)
            UserDefaults.standard.set(data, forKey: "launcherEntries")
        } catch {
            showStatus("Could not save the list: \(error.localizedDescription)", error: true)
        }
    }

    @objc private func addScriptClicked() {
        guard window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "Add script"
        alert.informativeText = "Enter a name and a command or script to run."
        let editor = ScriptEditorView(frame: NSRect(x: 0, y: 0, width: 500, height: 280))
        alert.accessoryView = editor
        let addButton = alert.addButton(withTitle: "Add")
        addButton.isEnabled = false
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        editor.validityChanged = { [weak addButton] valid in addButton?.isEnabled = valid }
        alert.window.appearance = NSAppearance(named: .darkAqua)
        alert.window.initialFirstResponder = editor.nameField
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self, response == .alertFirstButtonReturn, editor.isValid else { return }
            let entry = LauncherEntry(kind: .script, name: editor.scriptName, value: editor.command)
            self.launcherEntries.append(entry)
            self.saveLauncherEntries()
            self.applicationsTable.reloadData()
            let index = self.launcherEntries.count - 1
            self.applicationsTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            self.applicationsTable.scrollRowToVisible(index)
            self.updateControls()
            DispatchQueue.main.async { self.window.makeFirstResponder(self.applicationsTable) }
        }
    }

    private func runScript(_ entry: LauncherEntry) {
        guard !runningScripts.contains(entry.id) else { return }
        runningScripts.insert(entry.id)
        updateControls()
        showStatus("Running script \(entry.name)…")
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try runLauncherScript(entry.value) }
            DispatchQueue.main.async {
                self.runningScripts.remove(entry.id)
                self.updateControls()
                switch result {
                case .success(let result) where result.exitCode == 0:
                    self.showStatus("Script \(entry.name) finished.")
                    self.refresh(keepingStatus: true)
                case .success(let result):
                    let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                        .components(separatedBy: .newlines).joined(separator: " · ")
                    self.showStatus("Script \(entry.name) exited with code \(result.exitCode). \(output.suffix(400))", error: true)
                case .failure(let error):
                    self.showStatus("Could not run script \(entry.name): \(error.localizedDescription)", error: true)
                }
            }
        }
    }

    @objc private func addApplicationClicked() {
        let panel = NSOpenPanel()
        panel.title = "Add an application to the list"
        panel.prompt = "Add"
        panel.allowedFileTypes = ["app"]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self = self, response == .OK else { return }
            var selectedIndex: Int?
            for url in panel.urls {
                let path = url.standardizedFileURL.path
                guard url.pathExtension.lowercased() == "app", Bundle(url: url)?.executableURL != nil else {
                    self.showStatus("The selected file is not a macOS application.", error: true)
                    continue
                }
                if let index = self.launcherEntries.firstIndex(where: { $0.kind == .application && $0.value == path }) {
                    selectedIndex = index
                } else {
                    self.launcherEntries.append(LauncherEntry(kind: .application, name: "", value: path))
                    selectedIndex = self.launcherEntries.count - 1
                }
            }
            self.saveLauncherEntries()
            self.applicationsTable.reloadData()
            if let index = selectedIndex {
                self.applicationsTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
                self.applicationsTable.scrollRowToVisible(index)
            }
            self.updateControls()
        }
    }

    @objc private func removeApplicationClicked() {
        let index = applicationsTable.selectedRow
        guard launcherEntries.indices.contains(index) else { return }
        launcherEntries.remove(at: index)
        saveLauncherEntries()
        applicationsTable.reloadData()
        if !launcherEntries.isEmpty {
            applicationsTable.selectRowIndexes(IndexSet(integer: min(index, launcherEntries.count - 1)),
                                               byExtendingSelection: false)
        }
        updateControls()
    }

    @objc private func openApplicationClicked() {
        let index = applicationsTable.selectedRow
        guard launcherEntries.indices.contains(index), !openingApplication else { return }
        let entry = launcherEntries[index]
        if entry.kind == .script {
            runScript(entry)
            return
        }
        let url = URL(fileURLWithPath: entry.value)
        let name = FileManager.default.displayName(atPath: url.path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            showStatus("Application \(name) was not found. Remove the entry and add its current location.", error: true)
            return
        }
        openingApplication = true
        updateControls()
        showStatus("Opening \(name)…")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] app, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.openingApplication = false
                self.updateControls()
                if let error = error {
                    self.showStatus("Could not open \(name): \(error.localizedDescription)", error: true)
                } else {
                    self.showStatus("Opened \(name).")
                    self.refresh(keepingStatus: true)
                }
            }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === applicationsTable ? launcherEntries.count : (tableView === configurationsTable ? configurations.count : rows.count)
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        TerminalRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let key = tableColumn?.identifier.rawValue else { return nil }
        let text: String
        if tableView === configurationsTable {
            guard configurations.indices.contains(row) else { return nil }
            let configuration = configurations[row]
            let count = configurationSessions[configuration.id]?.count ?? 0
            text = key == "name" ? configuration.name : "Assigned windows: \(count) · " + configuration.items.map {
                "\($0.launcher.displayName) → \($0.monitorPosition) (\($0.mode == .maximized ? "max" : "normal"))"
            }.joined(separator: "; ")
        } else if tableView === applicationsTable {
            guard launcherEntries.indices.contains(row) else { return nil }
            let entry = launcherEntries[row]
            text = key == "name" ? entry.displayName : entry.value
        } else {
            guard rows.indices.contains(row) else { return nil }
            let item = rows[row]
            switch key {
            case "application": text = item.application
            case "id": text = String(item.windowId)
            case "pid": text = String(item.pid)
            case "title": text = item.title ?? "(unavailable)"
            case "minimized": text = model.minimizationLabel(for: item)
            case "monitor": text = item.monitor?.name ?? "(none)"
            case "monitorId": text = item.monitor.map { String($0.id) } ?? "—"
            case "x": text = String(item.bounds.x)
            case "y": text = String(item.bounds.y)
            case "width": text = String(item.bounds.width)
            case "height": text = String(item.bounds.height)
            default: text = item.isOnScreen ? "yes" : "no"
            }
        }
        let identifier = NSUserInterfaceItemIdentifier("cell")
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = identifier
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            label.textColor = TerminalTheme.text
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
        if notification.object as? NSTableView === applicationsTable || notification.object as? NSTableView === configurationsTable {
            updateControls()
            return
        }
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
