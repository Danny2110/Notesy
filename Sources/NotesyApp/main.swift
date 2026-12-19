import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

@main
@MainActor
enum NotesyApp {
    static func main() {
        let app = NSApplication.shared
        applyAppearanceOverride()
        setupMainMenu()
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        // NSApplication.delegate is weak. Keep the delegate alive for the
        // entire event loop; otherwise ARC may release this local after the
        // assignment and AppKit later sends messages through a dangling pointer.
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    /// Screenshot hook: `CANVASNOTES_APPEARANCE=dark|light` pins the whole app
    /// to one appearance before any window exists. This is the only place the
    /// app forces an appearance; everything else follows the system.
    private static func applyAppearanceOverride() {
        let requested = ProcessInfo.processInfo.environment["CANVASNOTES_APPEARANCE"]?.lowercased()
        if requested == "dark" {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        } else if requested == "light" {
            NSApp.appearance = NSAppearance(named: .aqua)
        }
    }

    private static func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenu = NSMenu(title: "Notesy")
        appMenu.addItem(NSMenuItem(title: "About Notesy", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        appMenu.addItem(NSMenuItem(title: "Check for Updates…", action: #selector(AppDelegate.checkForUpdatesFromMenu(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Settings...", action: #selector(AppDelegate.openSettingsFromMenu(_:)), keyEquivalent: ","))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide Notesy", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h"))
        if let item = appMenu.items.last { item.keyEquivalentModifierMask = [.command, .option] }
        appMenu.addItem(NSMenuItem(title: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit Notesy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        let appMenuItem = NSMenuItem(title: "Notesy", action: nil, keyEquivalent: "")
        mainMenu.addItem(appMenuItem)
        mainMenu.setSubmenu(appMenu, for: appMenuItem)

        // File menu
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(NSMenuItem(title: "New Note", action: #selector(AppDelegate.newNoteFromMenu(_:)), keyEquivalent: "n"))
        let newCanvasItem = NSMenuItem(title: "New Canvas", action: #selector(AppDelegate.newCanvasFromMenu(_:)), keyEquivalent: "n")
        newCanvasItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(newCanvasItem)
        fileMenu.addItem(.separator())
        let featureCanvasItem = NSMenuItem(title: "New Feature Canvas", action: #selector(AppDelegate.createFeatureCanvasFromMenu(_:)), keyEquivalent: "f")
        featureCanvasItem.keyEquivalentModifierMask = [.command, .option, .shift]
        fileMenu.addItem(featureCanvasItem)
        fileMenu.addItem(.separator())
        let newDrawingItem = NSMenuItem(title: "New Drawing", action: #selector(AppDelegate.newDrawingFromMenu(_:)), keyEquivalent: "n")
        newDrawingItem.keyEquivalentModifierMask = [.command, .option]
        fileMenu.addItem(newDrawingItem)
        // Templates are ordinary notes with a skeleton; the raw value rides in
        // representedObject so the selector can stay Objective-C.
        let templateMenu = NSMenu(title: "New from Template")
        for template in NotesWorkspaceView.NoteTemplate.allCases {
            let item = NSMenuItem(title: template.title,
                                  action: #selector(AppDelegate.newTemplateFromMenu(_:)),
                                  keyEquivalent: "")
            item.representedObject = template.rawValue
            templateMenu.addItem(item)
        }
        let templateItem = NSMenuItem(title: "New from Template", action: nil, keyEquivalent: "")
        fileMenu.addItem(templateItem)
        fileMenu.setSubmenu(templateMenu, for: templateItem)
        let duplicateItem = NSMenuItem(title: "Duplicate Note", action: #selector(AppDelegate.duplicateFromMenu(_:)), keyEquivalent: "d")
        fileMenu.addItem(duplicateItem)
        let previewItem = NSMenuItem(title: "Open in New Window", action: #selector(AppDelegate.openNoteInNewWindowFromMenu(_:)), keyEquivalent: "o")
        previewItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(previewItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(NSMenuItem(title: "Save", action: #selector(AppDelegate.saveFromMenu(_:)), keyEquivalent: "s"))
        fileMenu.addItem(.separator())
        fileMenu.addItem(NSMenuItem(title: "Import from Apple Notes…", action: #selector(AppDelegate.importFromMenu(_:)), keyEquivalent: "i"))
        let drawImports = NSMenuItem(title: "Import Drawings from Apple Notes…", action: #selector(AppDelegate.importDrawingsFromMenu(_:)), keyEquivalent: "")
        fileMenu.addItem(drawImports)
        let fileImportItem = NSMenuItem(title: "Import Drawing from File…", action: #selector(AppDelegate.importDrawingFileFromMenu(_:)), keyEquivalent: "i")
        fileImportItem.keyEquivalentModifierMask = [.command, .option]
        fileMenu.addItem(fileImportItem)
        fileMenu.addItem(.separator())
        // Export lived only in code: the selectors existed but nothing in the
        // menu bar reached them, so the feature was invisible.
        let exportMenu = NSMenu(title: "Export")
        exportMenu.addItem(NSMenuItem(title: "Markdown…", action: #selector(AppDelegate.exportMarkdownFromMenu(_:)), keyEquivalent: ""))
        exportMenu.addItem(NSMenuItem(title: "Plain Text…", action: #selector(AppDelegate.exportTextFromMenu(_:)), keyEquivalent: ""))
        exportMenu.addItem(NSMenuItem(title: "PDF…", action: #selector(AppDelegate.exportPDFFromMenu(_:)), keyEquivalent: ""))
        exportMenu.addItem(NSMenuItem(title: "Image as PNG…", action: #selector(AppDelegate.exportDrawingPNGFromMenu(_:)), keyEquivalent: ""))
        exportMenu.addItem(.separator())
        exportMenu.addItem(NSMenuItem(title: "Encrypted Note (.nty)…", action: #selector(AppDelegate.exportEncryptedNoteFromMenu(_:)), keyEquivalent: ""))
        let exportItem = NSMenuItem(title: "Export", action: nil, keyEquivalent: "")
        fileMenu.addItem(exportItem)
        fileMenu.setSubmenu(exportMenu, for: exportItem)
        fileMenu.addItem(NSMenuItem(title: "Print…", action: #selector(AppDelegate.printNoteFromMenu(_:)), keyEquivalent: "p"))
        fileMenu.addItem(NSMenuItem(title: "Print at Actual Size…", action: #selector(AppDelegate.printNoteActualSizeFromMenu(_:)), keyEquivalent: ""))
        fileMenu.addItem(.separator())
        fileMenu.addItem(NSMenuItem(title: "Restore Note from Backup…", action: #selector(AppDelegate.restoreFromBackupFromMenu(_:)), keyEquivalent: ""))
        fileMenu.addItem(.separator())
        fileMenu.addItem(NSMenuItem(title: "Empty Trash…", action: #selector(AppDelegate.emptyTrashFromMenu(_:)), keyEquivalent: ""))
        let fileMenuItem = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        mainMenu.addItem(fileMenuItem)
        mainMenu.setSubmenu(fileMenu, for: fileMenuItem)

        // Edit menu
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Find", action: #selector(AppDelegate.showFindPanel(_:)), keyEquivalent: "f"))
        let findInNoteItem = NSMenuItem(title: "Find in Note…", action: #selector(AppDelegate.showFindInNoteFromMenu(_:)), keyEquivalent: "f")
        findInNoteItem.keyEquivalentModifierMask = [.command, .option]
        editMenu.addItem(findInNoteItem)
        let findReplaceItem = NSMenuItem(title: "Find and Replace in Note…", action: #selector(AppDelegate.showFindAndReplaceFromMenu(_:)), keyEquivalent: "f")
        findReplaceItem.keyEquivalentModifierMask = [.command, .option, .shift]
        editMenu.addItem(findReplaceItem)
        editMenu.addItem(NSMenuItem(title: "Find Next", action: #selector(AppDelegate.findNextFromMenu(_:)), keyEquivalent: "g"))
        let findPreviousItem = NSMenuItem(title: "Find Previous", action: #selector(AppDelegate.findPreviousFromMenu(_:)), keyEquivalent: "G")
        findPreviousItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(findPreviousItem)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Lock Note", action: #selector(AppDelegate.toggleLockFromMenu(_:)), keyEquivalent: ""))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Copy as Markdown", action: #selector(AppDelegate.copyMarkdownFromMenu(_:)), keyEquivalent: ""))
        editMenu.addItem(NSMenuItem(title: "Copy as Rich Text", action: #selector(AppDelegate.copyRichTextFromMenu(_:)), keyEquivalent: ""))
        editMenu.addItem(.separator())
        // One item covers both surfaces: on a text note it adds a button to the
        // strip under the title; on a canvas it adds a button card.
        let insertButtonItem = NSMenuItem(title: "Insert Button…", action: #selector(AppDelegate.insertButtonFromMenu(_:)), keyEquivalent: "b")
        insertButtonItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(insertButtonItem)
        editMenu.addItem(.separator())
        let pinItem = NSMenuItem(title: "Pin/Unpin Note", action: #selector(AppDelegate.togglePinFromMenu(_:)), keyEquivalent: "p")
        pinItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(pinItem)
        let editMenuItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        mainMenu.addItem(editMenuItem)
        mainMenu.setSubmenu(editMenu, for: editMenuItem)

        // View menu
        let viewMenu = NSMenu(title: "View")
        let toggleSidebarItem = NSMenuItem(title: "Toggle Sidebar", action: #selector(AppDelegate.toggleSidebarFromMenu(_:)), keyEquivalent: "s")
        toggleSidebarItem.keyEquivalentModifierMask = [.command, .option]
        viewMenu.addItem(toggleSidebarItem)
        let toggleToolbarItem = NSMenuItem(title: "Toggle Toolbar", action: #selector(AppDelegate.toggleToolbarFromMenu(_:)), keyEquivalent: "t")
        toggleToolbarItem.keyEquivalentModifierMask = [.command, .option]
        viewMenu.addItem(toggleToolbarItem)
        viewMenu.addItem(.separator())
        let focusItem = NSMenuItem(title: "Focus Mode", action: #selector(AppDelegate.toggleFocusModeFromMenu(_:)), keyEquivalent: "f")
        focusItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(focusItem)
        let quickSwitcherItem = NSMenuItem(title: "Quick Switcher…", action: #selector(AppDelegate.showQuickSwitcherFromMenu(_:)), keyEquivalent: "o")
        quickSwitcherItem.keyEquivalentModifierMask = [.command]
        viewMenu.addItem(quickSwitcherItem)
        let outlineItem = NSMenuItem(title: "Outline", action: #selector(AppDelegate.showOutlineFromMenu(_:)), keyEquivalent: "o")
        outlineItem.keyEquivalentModifierMask = [.command, .option]
        viewMenu.addItem(outlineItem)
        viewMenu.addItem(.separator())
        viewMenu.addItem(NSMenuItem(title: "Zoom In", action: #selector(AppDelegate.zoomInFromMenu(_:)), keyEquivalent: "+"))
        viewMenu.addItem(NSMenuItem(title: "Zoom Out", action: #selector(AppDelegate.zoomOutFromMenu(_:)), keyEquivalent: "-"))
        viewMenu.addItem(NSMenuItem(title: "Actual Size", action: #selector(AppDelegate.actualSizeFromMenu(_:)), keyEquivalent: "0"))
        let viewMenuItem = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
        mainMenu.addItem(viewMenuItem)
        mainMenu.setSubmenu(viewMenu, for: viewMenuItem)

        // Window menu
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenu.addItem(NSMenuItem(title: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: ""))
        windowMenu.addItem(.separator())
        windowMenu.addItem(NSMenuItem(title: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: ""))
        let windowMenuItem = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        mainMenu.addItem(windowMenuItem)
        mainMenu.setSubmenu(windowMenu, for: windowMenuItem)
        // Standard window list, so an open side-by-side window can be reached
        // from the menu the way every native app allows.
        NSApp.windowsMenu = windowMenu

        // Help menu
        let helpMenu = NSMenu(title: "Help")
        helpMenu.addItem(NSMenuItem(title: "Notesy Help", action: #selector(AppDelegate.showOnboardingGuide(_:)), keyEquivalent: "?"))
        let helpMenuItem = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
        mainMenu.addItem(helpMenuItem)
        mainMenu.setSubmenu(helpMenu, for: helpMenuItem)

        NSApp.mainMenu = mainMenu

        // Resolve menu actions explicitly. Nil-target items rely on the
        // responder chain, which drops the delegate for this window setup.
        if let delegate = NSApp.delegate {
            for topItem in mainMenu.items {
                guard let submenu = topItem.submenu else { continue }
                for item in submenu.items {
                    if let action = item.action, delegate.responds(to: action) {
                        item.target = delegate
                    }
                }
            }
        }
    }
}

/// Window/titlebar color sampled from the top edge of `AmbientBackdropView(.chrome)`
/// so a transparent titlebar reads as part of the content backdrop in both appearances.
/// The value is a dynamic color resolved by AppKit, so switching appearance
/// retints the titlebar without the app having to rebuild it.
private func chromeBackgroundColor(for themeID: ThemeID) -> NSColor {
    let light = themeForID(themeID).lightBackground
    let dark = notesyPalette(for: themeID, dark: true).darkBackground
    return NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }
}

/// Shared chrome treatment: the titlebar dissolves into the backdrop, with no
/// separator line, so glass bars inside the content own the visible edges.
@MainActor
private func applyGlassChrome(to window: NSWindow, themeID: ThemeID) {
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.titlebarSeparatorStyle = .none
    window.backgroundColor = chromeBackgroundColor(for: themeID)
    // Remove the titlebar shadow line
    if let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview {
        titlebar.wantsLayer = true
        titlebar.layer?.backgroundColor = NSColor.clear.cgColor
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, NSMenuDelegate {
    private var window: NSWindow?
    private var settingsWindow: NSWindow?
    private weak var workspace: NotesWorkspaceView?
    /// A `.nty` Finder handed us before the window was ready.
    private var pendingOpenURL: URL?
    /// Read-only windows opened with File ▸ Open in New Window, keyed by note so
    /// asking twice raises the window already showing it.
    private var previewControllers: [UUID: NotePreviewController] = [:]
    /// The chosen theme, kept as an ID so every surface can resolve the light or
    /// dark palette for whatever appearance is current. Storing a resolved
    /// palette instead let a dark theme leak into a light window (and back).
    /// Menu bar extra: capture without hunting for the window.
    private var statusItem: NSStatusItem?
    /// ⌃⌥N, registered with Carbon so it needs no Accessibility permission.
    private var hotKeyRef: EventHotKeyRef?

    private var currentThemeID: ThemeID = UserDefaults.standard.selectedThemeID ?? .amber {
        didSet {
            UserDefaults.standard.selectedThemeID = currentThemeID
            updateWindowThemes()
        }
    }

    private func updateWindowThemes() {
        if let window = window {
            applyGlassChrome(to: window, themeID: currentThemeID)
        }
        if let settingsWindow = settingsWindow {
            applyGlassChrome(to: settingsWindow, themeID: currentThemeID)
            settingsWindow.backgroundColor = SettingsView.windowSurfaceColor(for: currentThemeID)
            (settingsWindow.contentView as? SettingsView)?.applyTheme(currentThemeID)
        }
        workspace?.setTheme(currentThemeID)
        workspace?.needsDisplay = true
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Screenshot hook: force the textured-paper option for launch.
        if let paper = ProcessInfo.processInfo.environment["CANVASNOTES_PAPER_TEXTURE"]?.lowercased() {
            PaperTexture.isEnabled = !(paper == "0" || paper == "off" || paper == "false")
        }
        let content = NotesWorkspaceView(frame: NSRect(x: 0, y: 0, width: 1280, height: 820))
        workspace = content
        content.onOpenSettings = { [weak self, weak content] in
            guard let self, let content else { return }
            self.openSettings(for: content)
        }
        content.onOpenLibraryFile = { [weak self] url in
            self?.openLibrary(at: url)
        }
        content.onOpenNoteInNewWindow = { [weak self, weak content] id in
            guard let content else { return }
            self?.openNoteInWindow(id: id, from: content)
        }
        let window = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Notesy"
        applyGlassChrome(to: window, themeID: currentThemeID)
        window.minSize = NSSize(width: 900, height: 600)
        window.setFrameAutosaveName("NotesyMainWindow")
        if UserDefaults.standard.string(forKey: "NSWindow Frame NotesyMainWindow") == nil {
            window.center()
        }
        window.contentView = content
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(content)
        self.window = window

        // Screenshot hook: paint a theme for this run without touching the
        // member's saved choice.
        if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_THEME"],
           let themeID = ThemeID(rawValue: raw.lowercased()) {
            content.setTheme(themeID)
            applyGlassChrome(to: window, themeID: themeID)
        }

        NSApplication.shared.activate(ignoringOtherApps: true)

        setupMenuBarExtra()
        registerGlobalHotKey()
        // notesy:// links arrive as Apple Events, not as file opens.
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleURLEvent(_:withReply:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
        if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_DEEPLINK"],
           let url = URL(string: raw) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.handle(url)
            }
        }
        if let url = pendingOpenURL {
            pendingOpenURL = nil
            // The store load is deferred a run-loop turn; open after it lands.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.openLibrary(at: url)
            }
        }

        // Show first-run guide if needed
        if !UserDefaults.standard.bool(forKey: "hasSeenGuide") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak content] in
                content?.showWelcomeGuide()
            }
        }

        // Screenshot hook: open Settings on launch so the theme grid can be
        // captured without driving the menu bar. `cycle` also closes and
        // reopens it, which is the path that used to dereference a freed window.
        // Screenshot hook: render the window to a PNG and quit. Offscreen
        // drawing works with the display asleep, where a screen capture only
        // sees the lock UI. Waits one beat so the deferred store load lands.
        // Screenshot hook: create a note from a template so its skeleton can be
        // captured without driving the menu bar.
        if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_NEW_TEMPLATE"]?.lowercased(),
           let template = NotesWorkspaceView.NoteTemplate(rawValue: raw) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak content] in
                content?.createNote(from: template)
            }
        }

        // Screenshot hook: insert a real table into a text note, reload it from
        // the saved RTF, then let the window snapshot below capture the result.
        if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_TABLE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak content] in
                content?.debugInsertTableForTesting()
            }
        }
        if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_TABLE_RELOAD"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak content] in
                content?.debugReloadTableForTesting()
            }
        }

        if let path = ProcessInfo.processInfo.environment["CANVASNOTES_SNAPSHOT_WINDOW"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak content] in
                if let view = content {
                    view.layoutSubtreeIfNeeded()
                    if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                        view.cacheDisplay(in: view.bounds, to: rep)
                        if let png = rep.representation(using: .png, properties: [:]) {
                            try? png.write(to: URL(fileURLWithPath: path))
                        }
                    }
                }
                NSApplication.shared.terminate(nil)
            }
        }

        let settingsHook = ProcessInfo.processInfo.environment["CANVASNOTES_OPEN_SETTINGS"]?.lowercased()
        if settingsHook == "1" || settingsHook == "cycle" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak content] in
                guard let self, let content else { return }
                self.openSettings(for: content)
                guard settingsHook == "cycle" else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                    guard let self else { return }
                    self.settingsWindow?.close()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self, weak content] in
                        guard let self, let content else { return }
                        self.openSettings(for: content)
                    }
                }
            }
        }

        // Screenshot hook: run the update check on launch so its alert can be
        // captured without using the menu.
        if ProcessInfo.processInfo.environment["CANVASNOTES_CHECK_UPDATES"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                Updater.shared.check(presenting: self?.window)
            }
        }

        // Screenshot hook: open a drawing (or a text note in sketch mode) so
        // the ink surface can be captured without driving the UI.
        if let hook = ProcessInfo.processInfo.environment["CANVASNOTES_OPEN_CANVAS"]?.lowercased() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak content] in
                switch hook {
                case "drawing": content?.openFirstDrawingForTesting()
                case "sketch": content?.openSketchForTesting()
                case "canvas": content?.openFirstCanvasForTesting()
                default: break
                }
            }
        }

        // Screenshot hook: open several tabs and optionally simulate the hover
        // to reveal the tab shelf, for a snapshot of the tab strip UI.
        if let countStr = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_TABS"],
           let count = Int(countStr) {
            let reveal = ProcessInfo.processInfo.environment["CANVASNOTES_HIDE_TABS"] == nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak content] in
                content?.debugOpenTabs(count: count)
                if reveal { content?.debugSimulateTabHover() }
            }
        }

        // Screenshot hook: present the note-chooser sheet and report whether it
        // attached, for a headless check of the "+" button path.
        if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_CHOOSER"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak content] in
                content?.debugPresentNoteChooser()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak content] in
                    NSLog("chooser: %@", content?.debugChooserSummary ?? "chooser=gone")
                    NSApplication.shared.terminate(nil)
                }
            }
        }

        // Screenshot hook: render the note-chooser sheet offscreen and quit.
        if let path = ProcessInfo.processInfo.environment["CANVASNOTES_SNAPSHOT_CHOOSER"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak content] in
                content?.debugSnapshotNoteChooser(to: path)
                NSApplication.shared.terminate(nil)
            }
        }

        // Screenshot hook: open the read-only side-by-side window for a note
        // (by CANVASNOTES_PREVIEW_TITLE, else the first note), render it
        // offscreen and quit.
        if let path = ProcessInfo.processInfo.environment["CANVASNOTES_SNAPSHOT_PREVIEW"] {
            let wanted = ProcessInfo.processInfo.environment["CANVASNOTES_PREVIEW_TITLE"]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self, weak content] in
                guard let self, let content,
                      let id = content.previewNoteID(matching: wanted) else {
                    NSLog("preview snapshot: no note to show")
                    NSApplication.shared.terminate(nil)
                    return
                }
                let controller = NotePreviewController(noteID: id, workspace: content)
                self.previewControllers[id] = controller
                controller.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    defer {
                        self?.previewControllers[id] = nil
                        NSApplication.shared.terminate(nil)
                    }
                    guard let view = controller.contentViewForSnapshot else { return }
                    NSLog("preview snapshot: window %@ content %@",
                          NSStringFromRect(controller.windowFrame), NSStringFromRect(view.bounds))
                    view.layoutSubtreeIfNeeded()
                    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                                     pixelsWide: max(1, Int(view.bounds.width * 2)),
                                                     pixelsHigh: max(1, Int(view.bounds.height * 2)),
                                                     bitsPerSample: 8, samplesPerPixel: 4,
                                                     hasAlpha: true, isPlanar: false,
                                                     colorSpaceName: .deviceRGB,
                                                     bytesPerRow: 0, bitsPerPixel: 0) else { return }
                    rep.size = view.bounds.size
                    guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return }
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = context
                    NSColor.windowBackgroundColor.setFill()
                    view.bounds.fill()
                    view.displayIgnoringOpacity(view.bounds, in: context)
                    NSGraphicsContext.restoreGraphicsState()
                    guard let png = rep.representation(using: .png, properties: [:]) else { return }
                    try? png.write(to: URL(fileURLWithPath: path))
                    NSLog("preview snapshot: wrote %@ (%d bytes) for \"%@\"",
                          path, png.count, content.previewNote(id: id)?.title ?? "?")
                }
            }
        }

        // Screenshot hook: press a theme tile through hit-testing.
        if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_THEME_CLICK"],
           let themeID = ThemeID(rawValue: raw.lowercased()) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                (self?.settingsWindow?.contentView as? SettingsView)?.simulateThemeClick(themeID)
            }
        }

        // Screenshot hook: flip appearance a moment after launch so the live
        // light/dark transition can be captured mid-run.
        if let requested = ProcessInfo.processInfo.environment["CANVASNOTES_TOGGLE_APPEARANCE"]?.lowercased() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                NSApp.appearance = NSAppearance(named: requested == "dark" ? .darkAqua : .aqua)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Flush the debounced store + drawing writes so quitting right after a
    /// keystroke or a stroke never loses the last edit.
    func applicationWillTerminate(_ notification: Notification) {
        workspace?.flushPendingSaves()
    }

    /// Finder, `open`, or a dropped file: a `.nty` that is not the live library
    /// is inspected, decrypted if needed, and merged after confirmation.
    func application(_ application: NSApplication, open urls: [URL]) {
        if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_STORE"] != nil {
            NSLog("Notesy open request: %@", urls.map(\.path).joined(separator: ", "))
        }
        if let link = urls.first(where: { $0.scheme?.lowercased() == "notesy" }) {
            handle(link)
            return
        }
        guard let url = urls.first(where: { $0.pathExtension.lowercased() == "nty" }) else { return }
        guard workspace != nil else {
            pendingOpenURL = url
            return
        }
        // Return the Apple Event reply before showing the merge alert; a modal
        // alert inside this handler makes Finder (and `open`) wait for a click.
        DispatchQueue.main.async { [weak self] in
            self?.openLibrary(at: url)
        }
    }

    // MARK: - Menu bar extra

    private func setupMenuBarExtra() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "Notesy")
        item.button?.toolTip = "Notesy"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open Notesy", action: #selector(showWindowFromMenuBar(_:)), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "New Note", action: #selector(newNoteFromMenuBar(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "New Drawing", action: #selector(newDrawingFromMenuBar(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Search Notes…", action: #selector(searchFromMenuBar(_:)), keyEquivalent: ""))
        menu.addItem(.separator())
        let recent = NSMenuItem(title: "Recent Notes", action: nil, keyEquivalent: "")
        recent.submenu = NSMenu(title: "Recent Notes")
        recent.submenu?.delegate = self
        menu.addItem(recent)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Notesy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu.title == "Recent Notes" { rebuildRecentMenu(menu) }
    }

    /// Rebuilt on open so the list is current, without holding note ids stale.
    private func rebuildRecentMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let workspace else {
            menu.addItem(NSMenuItem(title: "No Library Open", action: nil, keyEquivalent: ""))
            return
        }
        for entry in workspace.recentNoteTitles(7) {
            let item = NSMenuItem(title: entry.title, action: #selector(openRecentNote(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = entry.id.uuidString
            menu.addItem(item)
        }
    }

    @objc private func showWindowFromMenuBar(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    @objc private func newNoteFromMenuBar(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        workspace?.newNoteForCapture()
    }

    @objc private func newDrawingFromMenuBar(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        workspace?.newDrawing()
    }

    @objc private func searchFromMenuBar(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        workspace?.focusSearch()
    }

    @objc private func openRecentNote(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        workspace?.openNoteByID(raw)
    }

    // MARK: - Global hotkey

    /// ⌃⌥N opens a new note from any app. Carbon hot keys work without the
    /// Accessibility permission a global event monitor would need.
    private func registerGlobalHotKey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData -> OSStatus in
            guard let userData else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                delegate.newNoteFromMenuBar(nil)
            }
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), nil)

        let hotKeyID = EventHotKeyID(signature: OSType(0x4E545359), id: 1) // 'NTSY'
        RegisterEventHotKey(UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey),
                            hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: - URL scheme

    /// `notesy://note/<uuid>` from Spotlight, a browser or a script.
    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: string) else { return }
        _ = handle(url)
    }

    /// Returns true when the URL was a Notesy link (not a library file).
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "notesy" else { return false }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        let identifier = url.pathComponents.dropFirst().last ?? url.host ?? ""
        if !(workspace?.openNoteByID(identifier) ?? false) {
            // A link to a note that is not here: land on search rather than
            // pretending nothing happened.
            workspace?.focusSearch()
        }
        return true
    }

    func openLibrary(at url: URL) {
        let store = NoteStore.shared
        let target = url.standardizedFileURL
        // Double-clicking the live library is just "show me my notes".
        if target == store.storeURL.standardizedFileURL {
            NSApp.activate(ignoringOtherApps: true)
            window?.makeKeyAndOrderFront(nil)
            return
        }
        guard let envelope = store.envelope(at: url) else {
            presentLibraryError("“\(url.lastPathComponent)” is not a Notesy library.")
            return
        }
        guard workspace?.libraryIsLocked != true else {
            presentLibraryError("This library could not be opened, so importing another file into it would risk the notes already on disk.")
            return
        }

        var password: String?
        if envelope.mode == .password {
            guard let entered = askForPassword(for: url) else { return }
            password = entered
        }
        guard let incoming = store.load(from: url, password: password) else {
            presentLibraryError(envelope.mode == .password
                ? "That password did not open “\(url.lastPathComponent)”, or the file is damaged."
                : "“\(url.lastPathComponent)” can only be opened on the Mac that wrote it. Export a password-protected copy there to move it here.")
            return
        }

        // Anything on screen has to reach disk before the merge reads it, or the
        // merge would start from a stale library.
        workspace?.flushPendingSaves()
        guard let current = store.load() else {
            presentLibraryError("This library could not be read, so the file was not merged.")
            return
        }

        let added = incoming.notes.filter { note in !current.notes.contains { $0.id == note.id } }.count
        let alert = NSAlert()
        alert.messageText = "Merge “\(url.lastPathComponent)”?"
        alert.informativeText = "It holds \(incoming.notes.count) notes; \(added) are not in this library yet. Merging keeps everything here and adds the missing notes. A note that exists in both keeps the newer edit. A backup of the current library is made first."
        alert.addButton(withTitle: "Merge")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        store.backupNow(reason: "before-merge")
        let merged = LibraryMerge.merge(local: current, incoming: incoming)
        let result = store.save(merged, mode: .machine, password: nil, force: true)
        workspace?.reloadFromStore()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)

        switch result {
        case .written:
            let done = NSAlert()
            done.messageText = "Merged"
            done.informativeText = "\(added) notes came in from “\(url.lastPathComponent)”. The library now has \(merged.notes.count) notes."
            done.runModal()
        case .failed(let reason):
            presentLibraryError("The merge could not be written. \(reason)")
        default:
            break
        }
    }

    private func askForPassword(for url: URL) -> String? {
        let alert = NSAlert()
        alert.messageText = "Password Required"
        alert.informativeText = "“\(url.lastPathComponent)” was exported with a password."
        let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.placeholderString = "Password"
        alert.accessoryView = input
        alert.addButton(withTitle: "Unlock")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return input.stringValue
    }

    private func presentLibraryError(_ text: String) {
        let alert = NSAlert()
        alert.messageText = "Library Not Opened"
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.runModal()
    }

    /// Save is meaningless while the library is read-only.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(saveFromMenu(_:)) {
            return workspace?.libraryIsLocked == false
        }
        if menuItem.action == #selector(duplicateFromMenu(_:)) {
            return workspace?.hasSelectedNote == true
        }
        if menuItem.action == #selector(openNoteInNewWindowFromMenu(_:)) {
            return workspace?.hasSelectedNote == true
        }
        // Find in Note, Find and Replace, Find Next/Previous and Outline all
        // operate on the editor, which canvas, drawing and locked notes don't have.
        let textNoteActions: [Selector] = [
            #selector(showFindInNoteFromMenu(_:)),
            #selector(showFindAndReplaceFromMenu(_:)),
            #selector(findNextFromMenu(_:)),
            #selector(findPreviousFromMenu(_:)),
            #selector(showOutlineFromMenu(_:))
        ]
        if let action = menuItem.action, textNoteActions.contains(action) {
            return workspace?.canSearchSelectedNote == true
        }
        return true
    }

    /// A quit with an unsaved edit must not be silent. The write already tried
    /// and failed, so ask before throwing the change away.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let workspace else { return .terminateNow }
        guard case .failed(let reason)? = workspace.flushPendingSaves() else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Notesy could not save your last change."
        alert.informativeText = "\(reason) If you quit now that change is lost; the library on disk is unchanged."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Quit Anyway")
        alert.addButton(withTitle: "Keep Working")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    /// An `NSWindow` releases itself on close by default, which leaves the
    /// `settingsWindow` reference pointing at freed memory and crashes the next
    /// time Settings is reopened. Drop the reference instead of trusting it.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow,
              closing === settingsWindow else { return }
        settingsWindow = nil
    }

    // MARK: - Menu Actions

    @objc func checkForUpdatesFromMenu(_ sender: Any?) {
        Updater.shared.check(presenting: window)
    }

    @objc func openSettingsFromMenu(_ sender: Any?) {
        guard let workspace else { return }
        openSettings(for: workspace)
    }

    @objc func newNoteFromMenu(_ sender: Any?) {
        workspace?.newNote()
    }

    @objc func newCanvasFromMenu(_ sender: Any?) {
        workspace?.newCanvas()
    }

    @objc func importFromMenu(_ sender: Any?) {
        workspace?.importAppleNotes()
    }

    @objc func newDrawingFromMenu(_ sender: Any?) {
        workspace?.newDrawing()
    }

    /// ⌘S: writes the library right away instead of waiting for the debounce,
    /// which is what a manual save should feel like.
    @objc func duplicateFromMenu(_ sender: Any?) {
        workspace?.duplicateSelectedNote()
    }

    /// Opens the selected note in a second, read-only window.
    @objc func openNoteInNewWindowFromMenu(_ sender: Any?) {
        guard let workspace, let id = workspace.selectedNoteForPreview else {
            NSSound.beep()
            return
        }
        openNoteInWindow(id: id, from: workspace)
    }

    private func openNoteInWindow(id: UUID, from workspace: NotesWorkspaceView) {
        NSApp.activate(ignoringOtherApps: true)
        if let existing = previewControllers[id] {
            existing.show()
            return
        }
        let controller = NotePreviewController(noteID: id, workspace: workspace)
        controller.onClose = { [weak self] in self?.previewControllers[id] = nil }
        previewControllers[id] = controller
        controller.show()
    }

    @objc func toggleLockFromMenu(_ sender: Any?) {
        workspace?.toggleLockForSelectedNote()
    }

    @objc func insertButtonFromMenu(_ sender: Any?) {
        workspace?.insertButton()
    }

    @objc func copyMarkdownFromMenu(_ sender: Any?) {
        workspace?.copyAsMarkdown()
    }

    @objc func copyRichTextFromMenu(_ sender: Any?) {
        workspace?.copyAsRichText()
    }

    @objc func restoreFromBackupFromMenu(_ sender: Any?) {
        workspace?.restoreNoteFromBackup()
    }

    @objc func emptyTrashFromMenu(_ sender: Any?) {
        workspace?.emptyTrashAction()
    }

    @objc func createFeatureCanvasFromMenu(_ sender: Any?) {
        workspace?.createFeatureCanvas()
    }

    @objc func newTemplateFromMenu(_ sender: NSMenuItem) {
        workspace?.createTemplateNote(sender)
    }

    @objc func saveFromMenu(_ sender: Any?) {
        workspace?.saveNow()
    }

    @objc func importDrawingsFromMenu(_ sender: Any?) {
        workspace?.importDrawings()
    }

    @objc func importDrawingFileFromMenu(_ sender: Any?) {
        workspace?.importDrawingFile()
    }

    @objc func showFindPanel(_ sender: Any?) {
        workspace?.showFindPanel()
    }

    @objc func showFindInNoteFromMenu(_ sender: Any?) {
        workspace?.showFindInNote()
    }

    @objc func showFindAndReplaceFromMenu(_ sender: Any?) {
        workspace?.showFindAndReplace()
    }

    @objc func findNextFromMenu(_ sender: Any?) {
        workspace?.findNextMatch()
    }

    @objc func findPreviousFromMenu(_ sender: Any?) {
        workspace?.findPreviousMatch()
    }

    @objc func showOutlineFromMenu(_ sender: Any?) {
        workspace?.showOutline()
    }

    @objc func toggleSidebarFromMenu(_ sender: Any?) {
        workspace?.toggleSidebar()
    }

    @objc func toggleToolbarFromMenu(_ sender: Any?) {
        workspace?.toggleToolbar()
    }

    @objc func zoomInFromMenu(_ sender: Any?) {
        workspace?.zoomCanvasIn()
    }

    @objc func zoomOutFromMenu(_ sender: Any?) {
        workspace?.zoomCanvasOut()
    }

    @objc func actualSizeFromMenu(_ sender: Any?) {
        workspace?.actualSizeCanvas()
    }

    @objc func toggleFocusModeFromMenu(_ sender: Any?) {
        workspace?.toggleFocusMode()
    }

    @objc func showQuickSwitcherFromMenu(_ sender: Any?) {
        workspace?.showQuickSwitcher()
    }

    @objc func togglePinFromMenu(_ sender: Any?) {
        workspace?.togglePinForSelectedNote()
    }

    @objc func exportMarkdownFromMenu(_ sender: Any?) {
        workspace?.exportMarkdown()
    }

    @objc func exportTextFromMenu(_ sender: Any?) {
        workspace?.exportPlainText()
    }

    @objc func exportDrawingPNGFromMenu(_ sender: Any?) {
        workspace?.exportDrawingPNG()
    }

    @objc func exportEncryptedNoteFromMenu(_ sender: Any?) {
        workspace?.exportSelectedNoteEncrypted()
    }

    @objc func exportPDFFromMenu(_ sender: Any?) {
        workspace?.exportPDF()
    }

    @objc func printNoteFromMenu(_ sender: Any?) {
        workspace?.printNote()
    }

    @objc func printNoteActualSizeFromMenu(_ sender: Any?) {
        workspace?.printNoteActualSize()
    }

    @objc func showOnboardingGuide(_ sender: Any?) {
        workspace?.showWelcomeGuide()
    }

    private func openSettings(for workspace: NotesWorkspaceView) {
        if settingsWindow == nil {
            let content = SettingsView(frame: NSRect(x: 0, y: 0, width: 520, height: 328))
            content.onImport = { [weak self, weak workspace] in
                guard let self, let workspace else { return }
                self.settingsWindow?.close()
                self.settingsWindow = nil
                workspace.importAppleNotes()
            }
            content.onLibraryImported = { [weak workspace] in
                workspace?.reloadFromStore()
            }
            content.onThemeChange = { [weak self] themeID in
                self?.currentThemeID = themeID
            }
            content.onPaperTextureChange = { [weak workspace] _ in
                workspace?.applyPaperPreference()
            }
            content.onCheckForUpdates = { [weak self] in
                Updater.shared.check(presenting: self?.settingsWindow)
            }
            content.configure(selectedTheme: UserDefaults.standard.selectedThemeID ?? .amber)
            let settings = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            settings.title = "Notesy Settings"
            // AppKit's default is to release a window when it closes; under ARC
            // that deallocates it behind our strong reference and the next open
            // dereferences freed memory.
            settings.isReleasedWhenClosed = false
            settings.delegate = self
            applyGlassChrome(to: settings, themeID: currentThemeID)
            // The Settings window paints its own uniform cream surface instead
            // of the glass backdrop; the titlebar has to match it exactly.
            settings.backgroundColor = SettingsView.windowSurfaceColor(for: currentThemeID)
            settings.contentView = content
            settings.setFrameAutosaveName("NotesySettingsWindowV2")
            if UserDefaults.standard.string(forKey: "NSWindow Frame NotesySettingsWindowV2") == nil {
                settings.center()
            }
            settingsWindow = settings
        }
        settingsWindow.map {
            applyGlassChrome(to: $0, themeID: currentThemeID)
            $0.backgroundColor = SettingsView.windowSurfaceColor(for: currentThemeID)
        }
        settingsWindow?.makeKeyAndOrderFront(nil)

        // Screenshot hook: render one section offscreen to a PNG and quit. Works
        // with the display asleep, where a screen capture only sees the lock UI.
        if let path = ProcessInfo.processInfo.environment["CANVASNOTES_SNAPSHOT_SETTINGS"],
           let view = settingsWindow?.contentView {
            if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_SETTINGS_SECTION"],
               let index = Int(raw) {
                (view as? SettingsView)?.showSection(index)
            }
            view.layoutSubtreeIfNeeded()
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: path))
                }
            }
            NSApplication.shared.terminate(nil)
        }
    }
}

/// Flipped container inside the glass panel so panel padding reads top-down.
@MainActor
private final class SettingsPanelContentView: NSView {
    override var isFlipped: Bool { true }
}
