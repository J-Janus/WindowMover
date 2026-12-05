# macOS Windows

## WindowMover app

WindowMover is a native macOS app for listing windows, selecting a monitor, and setting window coordinates. Building it requires neither an Xcode project nor third-party libraries:

```sh
./build-app.sh
```

The interface has a terminal appearance: a dark graphite background, a monospace font, green accents, and a highlighted selected row. The theme stays the same regardless of the system appearance. Warnings are amber and errors are red.

The interface, dialogs, tooltips, and application messages are in English. Click **?** in the top-right corner for a quick reference to the main keyboard shortcuts.

### Applications and scripts

Below the window list is the second table, **Applications to launch**, containing applications and saved scripts. Click **Add application…** to select one or more `.app` bundles, or **Add script…** to enter a name and a command or multiline script. Select an entry and click **Open** or press Enter.

The list is saved between launches. Existing application entries are preserved when migrating to the newer storage format. **Remove from list** removes only the saved entry, without deleting files from disk. Launching applications and ordinary commands does not require Accessibility permission.

For example, a script named “VS Code — project” can open a folder. Replace the example path with your own:

```sh
open -a "Visual Studio Code" "/path/to/project"
```

You can also enter `code "/path/to/project"` directly. Do not put quotation marks around the entire command or prefix it with `bash`; quote individual paths instead. Use `bash "/path/to/script.sh"` only to run a script file.

Commands run through `/bin/zsh -c`, using the current user's home directory as the working directory. The app supplements PATH with `/usr/local/bin`, `/opt/homebrew/bin`, and the standard system directories, while preserving the precedence of the inherited PATH. Scripts run without opening Terminal or blocking the interface. Multiline commands are supported. While a script is running, launching that same entry again is blocked; other entries remain available. On failure, the app displays the exit code and the end of the diagnostic output.

### Configurations

The third table, **Configurations**, is next to table 2. **Add configuration…** opens an editor for a name and a list of items. Each item selects an application or script from table 2, a monitor by its current position in the monitor list, and either **Normal (70%)** or **Maximized**.

A normal window is centered and occupies 70% of the usable area's width and height. A maximized window fills the usable area, excluding the Dock and menu bar. For a script, select the target application using **Window application…**. If an application has several windows, fill in **Title contains**, for example the folder name for a VS Code window.

The ordinary **Add item** button adds an empty row. Only then do you choose an entry from **Applications to launch** in that row's **Choose application / script…** field. Every new row requires a selection before the configuration can be saved. You can also change the selected entry in an existing row. Entries with identical names remain separate choices.

Saved configurations can be edited and removed while their windows are open. Changing a monitor or window mode preserves the window assignment. Changing the application, command, or title filter detaches the previous assignment. Removing an item or a configuration definition leaves its windows open. Editing and removal are blocked only while a configuration is being launched or closed.

For example, a “Work” configuration can contain:

- Spotify → Monitor 2 → Maximized.
- Script `code "/path/to/my-project"` → target application Visual Studio Code → Monitor 1 → Normal (70%) → title contains `my-project`.

**Run**, or Enter in table 3, opens the items and arranges their windows. Accessibility permission is required. All monitors and target applications are checked before launching anything. If a monitor is disconnected while windows are being arranged, the operation reports an error.

The app waits up to 10 seconds for an unambiguous window. If several windows match, it does not choose an arbitrary one. Running a configuration again reuses its previously assigned windows that are still available. Windows assigned to another active configuration are excluded from matching. Configuration definitions contain copies of their commands, so removing an entry from table 2 does not remove a configuration.

**Close configuration** asks for confirmation, with Yes selected by default, and closes only the specific assigned windows without terminating entire applications. If an application asks whether to save changes, answer its dialog. Unconfirmed closures remain assigned for later checking. After a partially failed launch, windows assigned before the failure can still be closed.

Configuration definitions persist between WindowMover launches. Open-window assignments last only for the current WindowMover session; they are not reconstructed from potentially stale window IDs after a restart.

### Keyboard shortcuts and the actions panel

The **?** button in the top-right corner opens an English shortcut reference for the tables, window actions, monitor transfers, and confirmations.

| Shortcut | Action |
| --- | --- |
| **1** | Focus the windows table. |
| **2** | Focus the applications and scripts table. |
| **3** | Focus the configurations table. |
| **Space** | Cycle through tables 1 → 2 → 3 → 1 when a table has focus. |
| **Arrow keys** | Select a row in the focused table. |
| **Enter** in table 1 | Activate the selected window, restoring it from the Dock first if necessary. |
| **Enter** in table 2 | Open the selected application or run the selected script. |
| **Enter** in table 3 | Run the selected configuration. |
| **Shift+Enter** in table 1 | Open the actions panel for the selected window. |
| **Delete / Forward Delete** in table 1 | Request closure of the selected window after confirmation. |
| **Shift+R** | Refresh the window list. |
| **Cmd+1…Cmd+9** | Move the selected window to the monitor at that position in the monitor dropdown. |

The monitor shortcuts use list positions, not monitor IDs. For example, with monitor IDs 1 and 3, Cmd+2 selects the monitor with ID 3. The list and shortcut assignments update when displays change and immediately before a shortcut is used. Shortcut labels appear beside monitor names. A shortcut for a nonexistent position displays a message and does not move the window.

Table selection uses plain digits, without Shift. In all three tables, digits 1–5 do not trigger incremental row search: 1–3 choose a table and 4–5 are ignored. While editing text fields such as X/Y, digits enter values normally. The other window-level shortcuts also work from other controls in the main window. Tab retains standard navigation between controls; Space and Delete retain their editing behavior inside text fields.

Activating a window requires Accessibility permission. Switching Spaces depends on macOS and the target application's behavior.

The **Shift+Enter actions panel** contains **Focus**, **Minimize**, **Restore**, **Normalize**, and **Maximize**. Focus works like Enter in the windows table: it closes the panel and activates the assigned window, restoring it from the Dock if needed.

In the panel, Up/Down selects an available action, Enter executes it, and Esc closes the panel. Esc returns keyboard focus to the windows table and restores the same window selection and scroll position. If an operation or refresh is in progress, that return happens after it finishes. The window must still be available under the current table filters.

Other actions leave the panel open, even if the target window is subsequently closed. The panel stays above ordinary application windows and regains keyboard focus after operations, including restoring a window from the Dock. Focus is the exception: it closes the panel before activating the target window.

You can perform multiple actions or use Cmd+1…Cmd+9 from the panel to move the same assigned window between monitors. Results appear directly in the panel. Further commands are blocked during an operation and its refresh, but Esc remains available. Actions can also be clicked. The heading identifies the target application, window ID, and title. The target stays the same even if the main list changes. Unavailable actions are disabled and skipped by the arrow keys.

### Build and first launch

Open `dist/WindowMover.app` in Finder. You can copy it to `/Applications` and launch it from there. After rebuilding, quit the previous instance with **Cmd+Q** and open the new bundle. The build script replaces only the generated `dist/WindowMover.app`, and only after compilation and signature verification succeed.

1. In **System Settings → Privacy & Security → Accessibility**, add and enable **WindowMover**. **Edit → Accessibility Settings…** opens that settings section. Return to WindowMover to refresh its permission state; restart the app if macOS requires it.
2. Select a window. By default, **Hide unavailable** is enabled and **On-screen only** is disabled. The list therefore includes accessible minimized and off-screen windows. WindowMover's own windows are excluded. **Refresh** reads the current state.
3. To change monitors, select a screen in **Monitor** and click **Move to monitor**. Names and IDs distinguish screens with identical names. The window is centered in the monitor's usable area without resizing, excluding the Dock and menu bar. If it is larger than that area, its top-left corner is aligned with the area's edge. Selecting its current monitor centers it again.
4. Alternatively, enter absolute **X/Y** coordinates, using a decimal point for fractional values, and click **Move**. The fields initially contain the window's current position.
5. **Minimize** sends the selected window to the Dock without changing its position or size. With On-screen only enabled, it disappears from the list after refreshing. To restore it, disable that filter, select a window whose Minimized column shows `yes`, and click Restore. Minimization is checked again after the operation. Restoring preserves the monitor, position, size, and Space; it does not move a window from another Space to the current one. An application hidden with Cmd+H is a separate state that Restore does not change.
6. **Maximize** sets the window's position and size to fill the usable area of the **window's current monitor**, excluding the Dock and menu bar. The monitor is determined from the current window position, independently of the monitor picker. For a window spanning screens, the screen with the largest intersection is used. This does not enable fullscreen mode. The original size and position are remembered for Normalize; repeated clicks on Maximize do not overwrite the first saved frame.

### Close and Normalize

**Close** is available only as a button in the main window and through Delete or Forward Delete in the windows table. It asks “Are you sure you want to close this window?”. **Yes** is initially focused and is the default response; Enter confirms, while **No** or Esc cancels.

After confirming Yes, keyboard focus returns to the windows table and the row immediately above the closed window is selected. If the first row was closed, the new first row is selected; an empty table retains keyboard focus without a selection. The return happens after the operation and queued refreshes finish. Cancelling keeps the original window selected if it is still listed.

Closure targets the exact selected window ID and PID. It does not force the process to quit or answer the application's save dialogs. The response timeout is two seconds. On error `-25204`, the app checks the result without sending the close action again. The Shift+Enter panel does not include Close.

**Normalize**, beside Minimize, Restore, and Maximize, restores the size and position saved before a maximization performed by WindowMover. This frame is retained only for the current WindowMover session and is removed after restoration is confirmed. If no frame is saved, the button invokes the window's native zoom action, allowing the target application to toggle its enlarged and restored size.

Normalize does not restore a window from the Dock; use Restore first. Exit fullscreen mode manually before normalizing. If the monitor containing the saved position has been disconnected, restoration waits until it is reconnected. Size constraints are reported and the saved frame remains available for another attempt.

### Filters, state, and refresh behavior

The **Minimized** column displays `yes` or `no` based on the Accessibility attribute `AXMinimized`. Disable On-screen only to include minimized windows. The state is read during refresh and after window operations. `unavailable` means missing Accessibility permission, an unsupported attribute, ambiguous matching, or a read error. A window that is off-screen or on another Space is not automatically considered minimized. macOS may not expose some windows on other Spaces through Accessibility.

The **Edit** menu contains On-screen only and the initially enabled Hide unavailable filter. A checkmark indicates an enabled filter. Hide unavailable removes only rows with unavailable minimization state; both yes and no remain visible. It works together with On-screen only, which is initially disabled. If permissions or failed reads hide every row, disable Hide unavailable to see them again. Changing a filter does not perform operations on the windows.

Windows, minimization states, monitors, and permissions refresh automatically at launch, when returning to WindowMover, and after every window operation, including failures. Filter changes update the view first and then read fresh data. Requests received during another operation or refresh are queued and combined into one additional refresh. Operation results remain visible after automatic refreshes. There is no continuous background polling.

After a window operation, refresh waits **0.5 seconds** for macOS animations and window-list updates. This wait does not block the interface, but operation buttons remain disabled until refresh finishes. Startup, manual refreshes, and filter changes read data without this delay.

Transient Accessibility `-25204` errors while reading minimization state are retried before the operation. After minimizing or restoring, the state is checked for approximately 1.5 seconds. The state-changing command itself is not repeated. If the result cannot be confirmed after sending it, the app reports that and still refreshes the list. Other errors, such as a stale Accessibility element or unsupported attribute, are not ignored.

Operations locate the target directly through Accessibility using the stored PID and exact window ID. Restore does not require Core Graphics to continue listing a minimized window. The resolved element's PID is verified before changing its state. A closed or unavailable target produces an error rather than selecting another window from the same application.

### App requirements and limitations

Minimizing and maximizing require Accessibility permission and support for the relevant attributes in the target application. Exit fullscreen mode manually first, and restore minimized windows from the Dock before maximizing. Maximizing a window outside every monitor is rejected. Application size constraints can prevent an exact fit; the result then reports the actual position and size. An error partway through maximization can leave the position or size changed; the operation does not roll back automatically.

Connecting or disconnecting displays updates the monitor list. Position, size, and ownership are checked again before transferring a window; a disconnected monitor or closed window produces an error. Monitor transfer does not automatically restore minimized or fullscreen windows. In mirroring mode, macOS may expose one logical screen instead of separate physical displays. Transferring a window does not select a particular Space.

The app runs in its own process without launching Terminal or `swift`. Accessibility permission applies to WindowMover launched from Finder. The independent CLI needs permission for the application that launches it. Screen Recording permission is optional and is used for window-title availability; it does not replace Accessibility. Permissions are never granted or revoked automatically.

The bundle has the fixed identifier `local.jakubjanus.windowmover` and a local ad hoc signature. After rebuilding, macOS may require removing the old Accessibility entry and adding the new bundle. This is a local-use app without notarization or App Sandbox. The build targets the current Mac's architecture: macOS 10.15 or later for Intel, or 11.0 or later for Apple Silicon. Moving windows relies on the private macOS function `_AXUIElementGetWindow`, whose availability depends on the macOS version.

The usable screen area comes from [NSScreen.visibleFrame](https://developer.apple.com/documentation/appkit/nsscreen/visibleframe) and is converted into the shared Quartz coordinate system.

## windowmover command-line tool

From the project directory, build the CLI without opening the graphical application:

```sh
bash ./build-cli.sh
```

Add the following to `~/.zshrc`, replacing any previous `windowmover` alias. Replace `/absolute/path/to/WindowMover` with the actual location of this project:

```zsh
unalias windowmover 2>/dev/null
windowmover() {
    /absolute/path/to/WindowMover/dist/windowmover "$@"
}
```

Then run:

```sh
source ~/.zshrc
windowmover list --json
windowmover minimize 13843
windowmover restore 13843
windowmover move 13843 --x 100 --y 200
```

Read a window ID from the current window list. `list` supports `--onscreen` and `--json`.

`minimize` and `restore` change only the selected window's minimization state, preserving its position and size. They require Accessibility permission for the terminal application running the CLI, plus support in the target application. They do not move windows between Spaces or exit fullscreen mode. Restore resolves the exact Accessibility window ID even if the window is absent from the Core Graphics list.

Both commands support `--json`, returning an object such as:

```json
{"windowId":13843,"command":"restore","success":true}
```

Exit codes are `0` for confirmed success, `1` for an error or unconfirmed state, and `2` for invalid arguments. An unconfirmed result does not necessarily mean the operation was not performed. Diagnostics go to stderr. Rebuild with `bash build-cli.sh` after changing the source. Legacy invocations such as `windowmover --json` and `windowmover --move ID --x X --y Y` remain supported.

## Standalone terminal script

You can expose `windowmover` through an existing directory on PATH by creating a symlink to the script. From the project directory, for example:

```sh
chmod +x windows.swift
ln -s "$PWD/windows.swift" /opt/homebrew/bin/windowmover
windowmover --help
windowmover --json
windowmover --move 13843 --x 100 --y 200
```

Use a destination directory that exists and is on your PATH; `/opt/homebrew/bin` is an example. The symlink uses the current source, so the project must remain at that location. This exposes the script's options (`--json`, `--onscreen`, `--move`, `--x`, and `--y`); it is not an interface for communicating with the `.app` bundle. Accessibility operations launched from Terminal require Terminal's own permission.

The Swift script lists standard application windows in the current user session. It uses the system Core Graphics, AppKit, and Foundation libraries without external packages. It requires macOS 10.15 or later and Swift tools, such as Xcode Command Line Tools.

Run it from the project directory:

```sh
swift windows.swift
swift windows.swift --json
swift windows.swift --onscreen
swift windows.swift --onscreen --json
swift windows.swift --help
```

The table contains the window ID, application, PID, title, position, size, and on-screen state. Application names and titles are shortened in text output; JSON preserves the complete values. Rows are sorted by application name and then window ID. The script reads a single snapshot and exits.

`--onscreen` restricts results to windows with `isOnScreen: true`. It works with both text and JSON output.

The `MONITOR` and monitor ID columns identify the display with the largest intersection with the window. Ties are resolved using the lower monitor ID. Positions use the same Quartz coordinate system, including displays to the left of or above the primary display. Windows outside every display, or with zero size, have no monitor assignment. Hidden windows and windows on other Spaces are assigned using their reported position, not confirmed visibility. Mirrored displays are not distinguished when macOS reports the same logical image.

JSON output is an array of objects with these fields:

| Field | Meaning |
| --- | --- |
| `windowId` | Numeric system window ID; not a persistent identifier across application launches. |
| `application` | Name of the application that owns the window. |
| `pid` | Process ID. |
| `title` | Window title, or `null` if it is unavailable. |
| `bounds` | Object with `x`, `y`, `width`, and `height` in global macOS coordinate units, which are not necessarily physical pixels. Multi-monitor coordinates can be negative. |
| `isOnScreen` | System-reported on-screen state. It does not describe occlusion or minimization. |
| `monitor` | Object such as `{ "id": 1, "name": "Display name" }`, or `null` if the window does not intersect an available display. The ID comes from macOS and is not a permanent hardware identifier. |

An empty result produces `[]` in JSON or a message in text output. Diagnostics go only to stderr, so the result can be saved:

```sh
swift windows.swift --json > windows.json
```

Exit codes are `0` for success or help, `1` for an operation error, including failure to reach the requested position, and `2` for invalid arguments.

## Setting a window's position

Read the current ID from the table or the `windowId` field, then set the absolute position of its top-left corner:

```sh
swift windows.swift --move 15271 --x -300 --y 100
swift windows.swift --move 15271 --x -300 --y 100 --json
```

This sets X to `-300` and Y to `100`; it does not add those values to the current position. Coordinates are shared across displays: X increases to the right and Y increases downward from the primary display's top-left corner. Units are points. Values may be negative or fractional, using a decimal point. The script does not restrict coordinates to monitor areas, so a window can be placed off-screen. The target application or macOS may impose additional limits.

Only the specified window is moved. Its application is not activated, its size is not changed, and it is not restored from minimization or fullscreen mode. Minimized and fullscreen windows are rejected. Both coordinates are required. `--onscreen` cannot be combined with `--move`. Repeated options, NaN, infinity, and invalid window IDs are errors.

Enable **System Settings → Privacy & Security → Accessibility** for the application launching the script, such as Terminal or an IDE. Enable its entry, or add it using `+`, and restart it if macOS requires that. The script does not request permission automatically. The Screen Recording permission described below is separate and does not replace Accessibility.

Exact matching between `windowId` and Accessibility relies on the dynamically loaded **private macOS function `_AXUIElementGetWindow`**. It may stop working after a system update. If the function, target window, or unambiguous match is unavailable, the script returns an error rather than moving another window with a similar title or position. The target application must expose the window and its position through Accessibility.

After setting the position, the script checks it again for approximately one second; individual Accessibility calls also have timeouts. A difference of up to one point on each axis counts as success. The move is not rolled back automatically. If macOS constrains the position, the result reports the actual position and exits with code `1`.

Text output shows the window ID and positions before and after the operation. `--json` returns an object:

```json
{
  "windowId": 15271,
  "requestedPosition": { "x": -300, "y": 100 },
  "actualPosition": { "x": -300, "y": 100 },
  "success": true
}
```

If the position can be read but the requested position was not reached, JSON contains `success: false` and `actualPosition`. A failure that prevents executing the operation or reading the result, such as missing Accessibility permission, a closed window, or a timeout, produces an error on stderr and no stdout.

## Access to window titles

Without Screen Recording permission, titles of other applications' windows may be unavailable. The script checks this permission and prints a warning, but does not request access, take screenshots, or record the screen.

1. Open **System Settings → Privacy & Security → Screen Recording**, or **Screen & System Audio Recording**, depending on the macOS version.
2. Enable access for the application launching the script, such as Terminal, iTerm, or your IDE. Add it using `+` if it is not listed.
3. If macOS requires it, quit and reopen that application, then run the script again.

Permission does not guarantee a title will be available: an application may not set one.

## Scope and limitations

The script calls `CGWindowListCopyWindowInfo` with `.optionAll` and `.excludeDesktopElements`, then selects layer `0`. It skips other layers, including system elements and some utility or floating windows. It does not filter by title. Off-screen windows are included by default; `--onscreen` excludes them.

“All windows” means standard windows returned by the API for the current user session. The list may include windows on other Spaces, hidden windows, and minimized windows, but does not guarantee detection of every one. It does not include other logged-in users. The script does not read window contents, and changes position only when `--move` is supplied.

Apple documentation: [CGWindowListCopyWindowInfo](https://developer.apple.com/documentation/coregraphics/cgwindowlistcopywindowinfo(_:_:)), [optionAll](https://developer.apple.com/documentation/coregraphics/cgwindowlistoption/optionall).

Monitor names and identifiers come from [NSScreen](https://developer.apple.com/documentation/appkit/nsscreen/devicedescription).

## Tests

```sh
python3 tests/run.py
```

The tests compile the script and Swift scenarios in a temporary directory. They use fake windows to check argument parsing, exact ID matching, missing private symbols, delayed movement, constrained positions, Accessibility errors, and JSON output. They also cover app field validation, filtering, selection preservation, window ownership changes, centering on displays to the left of and above the primary screen, usable areas, and oversized windows. They do not move real windows or require Accessibility permission.

Window-state scenarios additionally cover minimization, animation waits, timeouts, maximizing on the current monitor, windows spanning screens, size limits, and rejection of unsupported attributes or window states.

## License

Licensed under the [MIT License](LICENSE).
