import AppKit

final class ConfigurationEditorView: NSView, NSTextFieldDelegate {
    private final class RowsStack: NSStackView {
        override var isFlipped: Bool { true }
    }
    private final class ItemRow: NSObject {
        let id: UUID
        let launchers: [LauncherEntry]
        let launcherPicker = NSPopUpButton()
        let monitorPicker = NSPopUpButton()
        let modePicker = NSPopUpButton()
        let targetButton = NSButton(title: "Window application…", target: nil, action: nil)
        let titleField = NSTextField(string: "")
        let removeButton = NSButton(title: "Remove item", target: nil, action: nil)
        let view: NSStackView
        var targetPath: String
        var changed: (() -> Void)?
        var remove: (() -> Void)?

        init(launchers available: [LauncherEntry], displays: [DisplayInfo], item: ConfigurationItem?) {
            id = item?.id ?? UUID()
            launchers = configurationLauncherChoices(available, saved: item?.launcher)
            targetPath = item?.targetApplicationPath ?? ""
            let first = NSStackView(views: [launcherPicker, monitorPicker, modePicker, removeButton])
            first.spacing = 8
            let second = NSStackView(views: [targetButton, titleField])
            second.spacing = 8
            view = NSStackView(views: [first, second])
            super.init()
            view.orientation = .vertical
            view.alignment = .leading
            view.spacing = 6
            // NSPopUpButton removes duplicate titles, so keep each entry's index in its label.
            launcherPicker.addItem(withTitle: "Choose application / script…")
            for (index, entry) in launchers.enumerated() {
                launcherPicker.addItem(withTitle: "\(index + 1). \(entry.displayName)")
                launcherPicker.lastItem?.toolTip = entry.value
                launcherPicker.lastItem?.representedObject = entry.id.uuidString
            }
            launcherPicker.setAccessibilityLabel("Entry from Applications to launch")
            if let selectedID = item?.launcher.id,
               let index = launchers.firstIndex(where: { $0.id == selectedID }) {
                launcherPicker.selectItem(at: index + 1)
            }
            let monitorCount = max(displays.count, item?.monitorPosition ?? 0)
            for index in 0..<monitorCount {
                let name = displays.indices.contains(index) ? displays[index].monitor.name : "disconnected"
                monitorPicker.addItem(withTitle: "Monitor \(index + 1): \(name)")
            }
            if let item = item { monitorPicker.selectItem(at: item.monitorPosition - 1) }
            modePicker.addItems(withTitles: ["Normal (70%)", "Maximized"])
            modePicker.selectItem(at: item?.mode == .maximized ? 1 : 0)
            titleField.stringValue = item?.titleContains ?? ""
            titleField.placeholderString = "Title contains… (optional, e.g. my-project)"
            titleField.setAccessibilityLabel("Window title fragment to match")
            for picker in [launcherPicker, monitorPicker, modePicker] {
                picker.target = self
                picker.action = #selector(pickerChanged(_:))
            }
            targetButton.target = self
            targetButton.action = #selector(chooseTarget)
            removeButton.target = self
            removeButton.action = #selector(removeRow)
            for button in [targetButton, removeButton] { button.bezelStyle = .rounded }
            NSLayoutConstraint.activate([
                launcherPicker.widthAnchor.constraint(equalToConstant: 205),
                monitorPicker.widthAnchor.constraint(equalToConstant: 235),
                modePicker.widthAnchor.constraint(equalToConstant: 165),
                targetButton.widthAnchor.constraint(equalToConstant: 260),
                titleField.widthAnchor.constraint(equalToConstant: 440)
            ])
            TerminalTheme.style(view)
            updateTarget()
        }

        private var selectedLauncher: LauncherEntry? {
            guard let id = launcherPicker.selectedItem?.representedObject as? String else { return nil }
            return launchers.first { $0.id.uuidString == id }
        }

        var item: ConfigurationItem? {
            guard let launcher = selectedLauncher, !targetPath.isEmpty,
                  monitorPicker.indexOfSelectedItem >= 0 else { return nil }
            return ConfigurationItem(id: id, launcher: launcher, targetApplicationPath: targetPath,
                monitorPosition: monitorPicker.indexOfSelectedItem + 1,
                mode: modePicker.indexOfSelectedItem == 1 ? .maximized : .normal,
                titleContains: titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        private func updateTarget() {
            guard let entry = selectedLauncher else {
                targetPath = ""
                targetButton.isEnabled = false
                targetButton.title = "Choose an application / script first"
                targetButton.toolTip = ""
                return
            }
            if entry.kind == .application { targetPath = entry.value }
            targetButton.isEnabled = entry.kind == .script
            targetButton.title = targetPath.isEmpty ? "Choose window application…" : FileManager.default.displayName(atPath: targetPath)
            targetButton.toolTip = "Application whose window will be arranged. \(targetPath)"
        }

        @objc private func pickerChanged(_ sender: NSPopUpButton) {
            if sender === launcherPicker { targetPath = ""; updateTarget() }
            changed?()
        }
        @objc private func removeRow() { remove?() }
        @objc private func chooseTarget() {
            guard let window = view.window else { return }
            let panel = NSOpenPanel()
            panel.title = "Select the application opened by the script"
            panel.allowedFileTypes = ["app"]
            panel.canChooseDirectories = false
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.beginSheetModal(for: window) { [weak self] response in
                guard let self = self, response == .OK, let url = panel.url,
                      Bundle(url: url)?.executableURL != nil else { return }
                self.targetPath = url.path
                self.updateTarget()
                self.changed?()
            }
        }
    }

    let nameField = NSTextField(string: "")
    var validityChanged: ((Bool) -> Void)?
    private let launchers: [LauncherEntry]
    private let displays: [DisplayInfo]
    private let itemsStack = RowsStack()
    private var itemRows: [ItemRow] = []
    private let configurationID: UUID
    var configuration: WindowConfiguration? {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = itemRows.compactMap(\.item)
        guard !name.isEmpty, !items.isEmpty, items.count == itemRows.count else { return nil }
        return WindowConfiguration(id: configurationID, name: name, items: items)
    }

    init(launchers: [LauncherEntry], displays: [DisplayInfo], configuration: WindowConfiguration? = nil) {
        self.launchers = launchers
        self.displays = displays
        configurationID = configuration?.id ?? UUID()
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 390))
        nameField.stringValue = configuration?.name ?? ""
        nameField.placeholderString = "e.g. Work: Spotify + VS Code"
        nameField.delegate = self
        nameField.setAccessibilityLabel("Configuration name")
        itemsStack.orientation = .vertical
        itemsStack.alignment = .leading
        itemsStack.spacing = 14
        let scroll = NSScrollView()
        scroll.documentView = itemsStack
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.borderType = .lineBorder
        itemsStack.translatesAutoresizingMaskIntoConstraints = false
        let addButton = NSButton(title: "Add item", target: self, action: #selector(addItem))
        addButton.bezelStyle = .rounded
        addButton.isEnabled = !launchers.isEmpty
        addButton.setAccessibilityLabel("Add an entry from Applications to launch")
        let hint = NSTextField(wrappingLabelWithString: "“Add item” adds an empty row. In that row, choose an application or script from “Applications to launch”, a monitor, and a window mode. A normal window occupies 70% of the usable area. For scripts, select the target application; if it has several windows, enter part of its title, such as a VS Code folder name.")
        let root = NSStackView(views: [NSTextField(labelWithString: "Configuration name"), nameField,
                                      scroll, addButton, hint])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor), root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.topAnchor.constraint(equalTo: topAnchor), root.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            nameField.widthAnchor.constraint(equalTo: root.widthAnchor), scroll.widthAnchor.constraint(equalTo: root.widthAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 235), hint.widthAnchor.constraint(equalTo: root.widthAnchor),
            itemsStack.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            itemsStack.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            itemsStack.widthAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.widthAnchor)
        ])
        TerminalTheme.style(root)
        hint.textColor = TerminalTheme.muted
        if let configuration = configuration { for item in configuration.items { appendRow(item) } }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func addItem() { appendRow(nil) }
    private func appendRow(_ item: ConfigurationItem?) {
        let row = ItemRow(launchers: launchers, displays: displays, item: item)
        row.changed = { [weak self] in self?.notifyValidity() }
        row.remove = { [weak self, weak row] in
            guard let self = self, let row = row else { return }
            self.itemsStack.removeArrangedSubview(row.view)
            row.view.removeFromSuperview()
            self.itemRows.removeAll { $0 === row }
            self.notifyValidity()
        }
        itemRows.append(row)
        itemsStack.addArrangedSubview(row.view)
        notifyValidity()
    }
    private func notifyValidity() { validityChanged?(configuration != nil) }
    func controlTextDidChange(_ obj: Notification) { notifyValidity() }
}
