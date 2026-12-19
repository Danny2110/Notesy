import AppKit

/// Sidebar-driven Settings window. The layout follows the 4.0 design: a warm
/// cream window surface, pill-shaped sidebar rows, and an About page that
/// introduces what is new in Notesy 4.0.
///
/// The view is flipped (y increases downward) so every frame below reads
/// top-down.
@MainActor
final class SettingsView: NSView {
    var onImport: (() -> Void)?
    /// Called after a library file replaces or merges into the open library, so
    /// the workspace can rebuild around it instead of saving stale notes back.
    var onLibraryImported: (() -> Void)?
    var onThemeChange: ((ThemeID) -> Void)?
    var onPaperTextureChange: ((Bool) -> Void)?
    var onCheckForUpdates: (() -> Void)?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    // MARK: - Geometry

    private static let sidebarRowWidth: CGFloat = 160
    private static let sidebarRowHeight: CGFloat = 38
    private static let sidebarRowGap: CGFloat = 12
    private static let sidebarTop: CGFloat = 20
    private static let dividerX: CGFloat = 180
    private static let contentX: CGFloat = 198
    private static let contentWidth: CGFloat = 304

    private static let websiteURL = URL(string: "https://danny2110.github.io/Notesy/")!
    private static let githubURL = URL(string: "https://github.com/Danny2110/Notesy")!

    private static let sections: [(icon: String, title: String)] = [
        ("paintbrush", "Appearance"),
        ("doc", "Texture/Background"),
        ("arrow.down.doc", "Apple Notes"),
        ("arrow.triangle.2.circlepath", "Updates/Sync"),
        ("lock.shield", "Library and backup"),
        ("info.circle", "About Notesy"),
    ]

    /// The small blue links in the About footer.
    private static let linkColor = NSColor(srgbRed: 0.34, green: 0.50, blue: 0.90, alpha: 1)

    // MARK: - State

    private var sidebarRows: [SettingsSidebarRow] = []
    private var sectionViews: [NSView] = []
    private var selectedIndex = 5
    private var currentThemeID: ThemeID = .amber
    private var palette: SettingsPalette = .light

    // MARK: - Views

    private let sidebarDivider = SettingsDividerView()

    // Appearance
    private let themeGrid = ThemeGridContainer()

    // Texture/Background
    private let paperLabel = NSTextField(labelWithString: "Textured paper")
    private let paperSwitch = NSSwitch()
    private let paperDesc = NSTextField(wrappingLabelWithString: "Adds a subtle paper grain to the note page.")

    // Apple Notes
    private let importDesc = NSTextField(wrappingLabelWithString: "Import all your Apple Notes into Notesy. Incremental imports skip notes you've already brought over.")
    private let importBtn = NSButton(title: "Import All Notes", target: nil, action: nil)

    // Updates/Sync
    private let updatesDesc = NSTextField(wrappingLabelWithString: "")
    private let updatesBtn = NSButton(title: "Check for Updates…", target: nil, action: nil)

    // Library and backup
    private let libDesc = NSTextField(wrappingLabelWithString: "Your notes and drawings live in one encrypted Notes.nty on this Mac. To move the library to another Mac, export it with a password, then import it there.")
    private let exportBtn = NSButton(title: "Export Encrypted Library…", target: nil, action: nil)
    private let importLibBtn = NSButton(title: "Import Library from File…", target: nil, action: nil)
    private let backupHeading = NSTextField(labelWithString: "Daily Backups")
    private let backupStatus = NSTextField(wrappingLabelWithString: "")
    private let backupNowBtn = NSButton(title: "Back Up Now", target: nil, action: nil)
    private let backupFolderBtn = NSButton(title: "Show in Finder", target: nil, action: nil)

    // About Notesy
    private let aboutIcon = NSImageView()
    private let aboutTitlePill = RoundedFillView()
    private let aboutTitle = NSTextField(labelWithString: "Notesy")
    private let aboutVersion = NSTextField(labelWithString: "v4.0.0")
    private let aboutTagline = NSTextField(labelWithString: "")
    private let aboutWhatsNew = NSTextField(labelWithString: "What's New in 4.0")
    private var aboutBullets: [NSTextField] = []
    private let websiteButton = NSButton(title: "Notesy Website", target: nil, action: nil)
    private let githubButton = NSButton(title: "Notesy github", target: nil, action: nil)
    private let licenseLabel = NSTextField(labelWithString: "")

    // MARK: - Init

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        buildSidebar()
        buildSections()
        applyTheme(.amber)
        selectSection(5)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Window surface

    /// Dynamic colour used for the settings window's titlebar, so it dissolves
    /// into the warm content surface with no visible seam.
    static func windowSurfaceColor(for themeID: ThemeID) -> NSColor {
        NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
                return notesyPalette(for: themeID, dark: true).darkBackground
            }
            return NSColor(srgbRed: 241.0 / 255.0, green: 238.0 / 255.0, blue: 229.0 / 255.0, alpha: 1)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTheme(currentThemeID)
    }

    override func layout() {
        super.layout()
        sidebarDivider.frame = NSRect(x: Self.dividerX, y: 2, width: 1, height: max(0, bounds.height - 12))
    }

    override func draw(_ dirtyRect: NSRect) {
        palette.surface.setFill()
        bounds.fill()
    }

    // MARK: - Sidebar

    private func buildSidebar() {
        var y = Self.sidebarTop
        for (index, section) in Self.sections.enumerated() {
            let row = SettingsSidebarRow(title: section.title, symbol: section.icon)
            row.tag = index
            row.target = self
            row.action = #selector(sidebarRowTapped(_:))
            row.frame = NSRect(x: 10, y: y, width: Self.sidebarRowWidth, height: Self.sidebarRowHeight)
            addSubview(row)
            sidebarRows.append(row)
            y += Self.sidebarRowHeight + Self.sidebarRowGap
        }
        addSubview(sidebarDivider)
    }

    @objc private func sidebarRowTapped(_ sender: SettingsSidebarRow) {
        selectSection(sender.tag)
    }

    // MARK: - Sections

    private func buildSections() {
        let w = Self.contentWidth
        let h = bounds.height
        for index in 0..<Self.sections.count {
            let view = FlippedContainerView(frame: NSRect(x: Self.contentX, y: 0, width: w, height: h))
            buildSection(index: index, view: view, w: w, h: h)
            view.isHidden = true
            addSubview(view)
            sectionViews.append(view)
        }
    }

    private func sectionHeading(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 20, weight: .bold)
        label.textColor = .labelColor
        return label
    }

    private func buildSection(index: Int, view: NSView, w: CGFloat, h: CGFloat) {
        switch index {
        case 0: // Appearance
            let heading = sectionHeading("Appearance")
            heading.frame = NSRect(x: 0, y: 10, width: w, height: 28)
            themeGrid.frame = NSRect(x: 0, y: 44, width: w, height: 236)
            themeGrid.onThemeSelected = { [weak self] id in
                self?.applyTheme(id)
                self?.onThemeChange?(id)
            }
            view.addSubview(heading)
            view.addSubview(themeGrid)

        case 1: // Texture/Background
            let heading = sectionHeading("Texture/Background")
            heading.frame = NSRect(x: 0, y: 10, width: w, height: 28)
            paperLabel.font = .systemFont(ofSize: 13)
            paperLabel.textColor = .labelColor
            paperLabel.frame = NSRect(x: 0, y: 50, width: 200, height: 18)
            paperSwitch.frame = NSRect(x: w - 44, y: 49, width: 44, height: 18)
            paperSwitch.target = self
            paperSwitch.action = #selector(paperToggled)
            paperDesc.font = .systemFont(ofSize: 12.5)
            paperDesc.textColor = .secondaryLabelColor
            paperDesc.frame = NSRect(x: 0, y: 78, width: w, height: 36)
            view.addSubview(heading)
            view.addSubview(paperLabel)
            view.addSubview(paperSwitch)
            view.addSubview(paperDesc)

        case 2: // Apple Notes
            let heading = sectionHeading("Apple Notes")
            heading.frame = NSRect(x: 0, y: 10, width: w, height: 28)
            importDesc.font = .systemFont(ofSize: 13)
            importDesc.textColor = .secondaryLabelColor
            importDesc.frame = NSRect(x: 0, y: 46, width: w, height: 52)
            importBtn.target = self
            importBtn.action = #selector(importTapped)
            importBtn.bezelStyle = .rounded
            importBtn.frame = NSRect(x: 0, y: 106, width: 168, height: 26)
            view.addSubview(heading)
            view.addSubview(importDesc)
            view.addSubview(importBtn)

        case 3: // Updates/Sync
            let heading = sectionHeading("Updates/Sync")
            heading.frame = NSRect(x: 0, y: 10, width: w, height: 28)
            let running = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "4.0.0"
            updatesDesc.stringValue = "You're running Notesy \(running). Checks GitHub for updates when asked."
            updatesDesc.font = .systemFont(ofSize: 13)
            updatesDesc.textColor = .secondaryLabelColor
            updatesDesc.frame = NSRect(x: 0, y: 46, width: w, height: 52)
            updatesBtn.target = self
            updatesBtn.action = #selector(updatesTapped)
            updatesBtn.bezelStyle = .rounded
            updatesBtn.frame = NSRect(x: 0, y: 106, width: 180, height: 26)
            view.addSubview(heading)
            view.addSubview(updatesDesc)
            view.addSubview(updatesBtn)

        case 4: // Library and backup
            let heading = sectionHeading("Library and backup")
            heading.frame = NSRect(x: 0, y: 10, width: w, height: 28)
            libDesc.font = .systemFont(ofSize: 12.5)
            libDesc.textColor = .secondaryLabelColor
            libDesc.frame = NSRect(x: 0, y: 44, width: w, height: 60)
            exportBtn.target = self
            exportBtn.action = #selector(exportTapped)
            exportBtn.bezelStyle = .rounded
            exportBtn.frame = NSRect(x: 0, y: 112, width: 210, height: 26)
            importLibBtn.target = self
            importLibBtn.action = #selector(importLibTapped)
            importLibBtn.bezelStyle = .rounded
            importLibBtn.frame = NSRect(x: 0, y: 142, width: 210, height: 26)
            backupHeading.font = .systemFont(ofSize: 12, weight: .semibold)
            backupHeading.textColor = .labelColor
            backupHeading.frame = NSRect(x: 0, y: 188, width: w, height: 16)
            backupStatus.font = .systemFont(ofSize: 11.5)
            backupStatus.textColor = .secondaryLabelColor
            backupStatus.frame = NSRect(x: 0, y: 207, width: w, height: 34)
            backupNowBtn.bezelStyle = .rounded
            backupNowBtn.target = self
            backupNowBtn.action = #selector(backupNowTapped)
            backupNowBtn.frame = NSRect(x: 0, y: 252, width: 120, height: 26)
            backupFolderBtn.bezelStyle = .rounded
            backupFolderBtn.target = self
            backupFolderBtn.action = #selector(showBackupsTapped)
            backupFolderBtn.frame = NSRect(x: 128, y: 252, width: 130, height: 26)
            view.addSubview(heading)
            view.addSubview(libDesc)
            view.addSubview(exportBtn)
            view.addSubview(importLibBtn)
            view.addSubview(backupHeading)
            view.addSubview(backupStatus)
            view.addSubview(backupNowBtn)
            view.addSubview(backupFolderBtn)
            refreshBackups()

        case 5: // About Notesy
            buildAboutSection(view: view, w: w, h: h)

        default: break
        }
    }

    // MARK: - About

    private func buildAboutSection(view: NSView, w: CGFloat, h: CGFloat) {
        aboutIcon.image = NSApp.applicationIconImage ?? NSImage(named: NSImage.applicationIconName)
        aboutIcon.imageScaling = .scaleProportionallyUpOrDown
        aboutIcon.frame = NSRect(x: 0, y: 10, width: 54, height: 54)
        view.addSubview(aboutIcon)

        aboutTitlePill.cornerRadius = 13
        aboutTitlePill.frame = NSRect(x: 64, y: 14, width: 96, height: 46)
        view.addSubview(aboutTitlePill)

        aboutTitle.font = .systemFont(ofSize: 20, weight: .semibold)
        aboutTitle.textColor = .labelColor
        aboutTitle.frame = NSRect(x: 74, y: 15, width: 80, height: 25)
        view.addSubview(aboutTitle)

        aboutVersion.font = .systemFont(ofSize: 10.5, weight: .medium)
        aboutVersion.textColor = .labelColor
        aboutVersion.frame = NSRect(x: 75, y: 41, width: 76, height: 14)
        view.addSubview(aboutVersion)

        let taglineParagraph = NSMutableParagraphStyle()
        taglineParagraph.lineBreakMode = .byWordWrapping
        let taglineFont = NSFontManager.shared.convert(.systemFont(ofSize: 13), toHaveTrait: .italicFontMask)
        aboutTagline.attributedStringValue = NSAttributedString(
            string: "Write, sketch, and keep your ideas private.",
            attributes: [.font: taglineFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: taglineParagraph]
        )
        aboutTagline.frame = NSRect(x: 0, y: 78, width: w, height: 17)
        view.addSubview(aboutTagline)

        aboutWhatsNew.font = .systemFont(ofSize: 13.5, weight: .bold)
        aboutWhatsNew.textColor = .labelColor
        aboutWhatsNew.frame = NSRect(x: 0, y: 97, width: w, height: 18)
        view.addSubview(aboutWhatsNew)

        let bullets: [(symbol: String, title: String, body: String)] = [
            ("pencil.and.scribble", "Canvas Notes & Drawing",
             "Sketch freely, annotate ideas, and mix handwriting with rich text on an infinite canvas."),
            ("lock.shield", "Built-In Encryption",
             "Lock individual notes and folders with password protection so your private thoughts stay yours."),
            ("paintbrush", "Custom Paper & Themes",
             "Personalize your workspace with warm textures and distraction-free backgrounds.")
        ]
        var y: CGFloat = 118
        for bullet in bullets {
            let attr = makeBullet(symbol: bullet.symbol, title: bullet.title, body: bullet.body)
            let measured = attr.boundingRect(with: NSSize(width: w, height: .greatestFiniteMagnitude),
                                             options: [.usesLineFragmentOrigin, .usesFontLeading])
            let height = ceil(measured.height) + 1
            let label = NSTextField(labelWithString: "")
            label.attributedStringValue = attr
            label.maximumNumberOfLines = 0
            label.isEditable = false
            label.isSelectable = false
            label.isBordered = false
            label.drawsBackground = false
            label.lineBreakMode = .byWordWrapping
            label.cell?.wraps = true
            label.frame = NSRect(x: 0, y: y, width: w, height: height)
            view.addSubview(label)
            aboutBullets.append(label)
            y += height + 2
        }

        styleLinkButton(websiteButton, action: #selector(openWebsite))
        websiteButton.frame = NSRect(x: 0, y: h - 38, width: 110, height: 12)
        view.addSubview(websiteButton)

        styleLinkButton(githubButton, action: #selector(openGithub))
        githubButton.frame = NSRect(x: 0, y: h - 26, width: 110, height: 12)
        view.addSubview(githubButton)

        let licenseParagraph = NSMutableParagraphStyle()
        licenseParagraph.alignment = .right
        licenseParagraph.lineSpacing = 1
        licenseLabel.attributedStringValue = NSAttributedString(
            string: "Notesy is fully open source\nUnder the MIT license",
            attributes: [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: licenseParagraph
            ]
        )
        licenseLabel.maximumNumberOfLines = 2
        licenseLabel.frame = NSRect(x: w - 150, y: h - 38, width: 150, height: 26)
        view.addSubview(licenseLabel)
    }

    private func makeBullet(symbol: String, title: String, body: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.firstLineHeadIndent = 0
        paragraph.headIndent = 30
        paragraph.lineSpacing = 1.5
        paragraph.paragraphSpacing = 0
        paragraph.lineBreakMode = .byWordWrapping

        let regular = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        let bold = NSFont.systemFont(ofSize: 12.5, weight: .bold)
        let base: [NSAttributedString.Key: Any] = [
            .font: regular,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]

        let result = NSMutableAttributedString()
        result.append(NSAttributedString(string: "•  ", attributes: base))
        if let baseImage = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor.labelColor]))
            if let image = baseImage.withSymbolConfiguration(config) {
                let attachment = NSTextAttachment()
                attachment.image = image
                attachment.bounds = NSRect(x: 0, y: -2, width: 15, height: 15)
                result.append(NSAttributedString(attachment: attachment))
            }
        }
        result.append(NSAttributedString(string: "  " + title, attributes: [
            .font: bold,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]))
        result.append(NSAttributedString(string: " — " + body, attributes: base))
        return result
    }

    private func styleLinkButton(_ button: NSButton, action: Selector) {
        button.isBordered = false
        button.bezelStyle = .inline
        button.setButtonType(.momentaryChange)
        button.alignment = .left
        button.focusRingType = .none
        button.target = self
        button.action = action
        button.attributedTitle = NSAttributedString(
            string: button.title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
                .foregroundColor: Self.linkColor
            ]
        )
    }

    @objc private func openWebsite() {
        NSWorkspace.shared.open(Self.websiteURL)
    }

    @objc private func openGithub() {
        NSWorkspace.shared.open(Self.githubURL)
    }

    // MARK: - Interaction

    private func selectSection(_ index: Int) {
        guard sectionViews.indices.contains(index) else { return }
        selectedIndex = index
        if index == 4 { refreshBackups() }
        for (i, row) in sidebarRows.enumerated() {
            row.isSelected = i == index
        }
        for (i, view) in sectionViews.enumerated() {
            view.isHidden = i != index
        }
    }

    @objc private func paperToggled() {
        let enabled = paperSwitch.state == .on
        PaperTexture.isEnabled = enabled
        onPaperTextureChange?(enabled)
    }

    @objc private func importTapped() { onImport?() }
    @objc private func updatesTapped() { onCheckForUpdates?() }

    // MARK: - Backups

    /// Snapshot count and date, shown next to the manual backup controls.
    private func refreshBackups() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: NoteStore.shared.backupsURL.path)) ?? []
        let daily = LibraryBackup.sorted(names)
        if let newest = daily.first {
            let date = newest
                .replacingOccurrences(of: LibraryBackup.filePrefix, with: "")
                .replacingOccurrences(of: LibraryBackup.fileSuffix, with: "")
            backupStatus.stringValue = "\(daily.count) daily snapshot\(daily.count == 1 ? "" : "s") kept on this Mac. Newest: \(date)."
        } else {
            backupStatus.stringValue = "No snapshots yet. One is written the first time the library opens each day."
        }
    }

    @objc private func backupNowTapped() {
        if NoteStore.shared.backupNow(reason: "manual") == nil {
            NSSound.beep()
        }
        refreshBackups()
    }

    @objc private func showBackupsTapped() {
        let folder = NoteStore.shared.backupsURL
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }

    // MARK: - Theme

    private func makePalette(themeID: ThemeID) -> SettingsPalette {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let theme = themeForID(themeID).resolved(for: effectiveAppearance)
        let accent = theme.accentColor
        if dark {
            let surface = notesyPalette(for: themeID, dark: true).darkBackground
            return SettingsPalette(
                surface: surface,
                pill: NSColor.white.withAlphaComponent(0.075),
                selectedPill: Self.blend(surface, accent, 0.30),
                selectedText: accent,
                sidebarText: .labelColor,
                divider: NSColor.white.withAlphaComponent(0.16),
                isDark: true
            )
        }
        let surface = NSColor(srgbRed: 241.0 / 255.0, green: 238.0 / 255.0, blue: 229.0 / 255.0, alpha: 1)
        let pill = NSColor(srgbRed: 249.0 / 255.0, green: 248.0 / 255.0, blue: 226.0 / 255.0, alpha: 1)
        let selectedPill = Self.blend(surface, accent, 0.30)
        let selectedText = Self.blend(accent, .black, 0.12)
        return SettingsPalette(
            surface: surface,
            pill: pill,
            selectedPill: selectedPill,
            selectedText: selectedText,
            sidebarText: NSColor(srgbRed: 0.13, green: 0.13, blue: 0.12, alpha: 1),
            divider: NSColor(srgbRed: 0.83, green: 0.82, blue: 0.79, alpha: 1),
            isDark: false
        )
    }

    private static func blend(_ base: NSColor, _ tint: NSColor, _ amount: CGFloat) -> NSColor {
        guard let b = base.usingColorSpace(.sRGB), let t = tint.usingColorSpace(.sRGB) else { return base }
        return NSColor(
            srgbRed: b.redComponent + (t.redComponent - b.redComponent) * amount,
            green: b.greenComponent + (t.greenComponent - b.greenComponent) * amount,
            blue: b.blueComponent + (t.blueComponent - b.blueComponent) * amount,
            alpha: 1
        )
    }

    func configure(selectedTheme: ThemeID) {
        currentThemeID = selectedTheme
        themeGrid.configure(selectedTheme: selectedTheme)
        paperSwitch.state = PaperTexture.isEnabled ? .on : .off
        applyTheme(selectedTheme)
    }

    func applyTheme(_ themeID: ThemeID) {
        currentThemeID = themeID
        let resolved = makePalette(themeID: themeID)
        palette = resolved
        for row in sidebarRows {
            row.palette = resolved
        }
        sidebarDivider.color = resolved.divider
        aboutTitlePill.fillColor = resolved.pill
        window?.backgroundColor = Self.windowSurfaceColor(for: themeID)
        needsDisplay = true
    }

    /// Screenshot hook: press a theme tile through hit-testing.
    func simulateThemeClick(_ themeID: ThemeID) {
        themeGrid.configure(selectedTheme: themeID)
        applyTheme(themeID)
        onThemeChange?(themeID)
    }

    /// Screenshot hook: show one sidebar section by index without a click.
    func showSection(_ index: Int) {
        selectSection(index)
    }

    // MARK: - Export / Import

    @objc private func exportTapped() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Export Encrypted Library"
        alert.informativeText = "Set a password for the exported .nty file. You will need this password to import the library on another Mac."
        alert.alertStyle = .informational
        let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.placeholderString = "Password"
        alert.accessoryView = input
        alert.addButton(withTitle: "Export…")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let password = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !password.isEmpty else {
                NSSound.beep()
                return
            }
            let savePanel = NSSavePanel()
            savePanel.title = "Export Library"
            savePanel.nameFieldStringValue = "Notesy-Backup.nty"
            savePanel.beginSheetModal(for: window) { res in
                guard res == .OK, let url = savePanel.url else { return }
                guard let saved = NoteStore.shared.load() else { return }
                guard let envelope = NoteStore.shared.encryptWithAssets(saved, mode: .password, password: password) else { return }
                guard NoteStore.shared.writeEnvelope(envelope, to: url) else {
                    let alert = NSAlert()
                    alert.messageText = "Export Failed"
                    alert.informativeText = "The encrypted file could not be written to that location."
                    alert.alertStyle = .warning
                    alert.beginSheetModal(for: window)
                    return
                }
            }
        }
    }

    @objc private func importLibTapped() {
        guard let window else { return }
        let openPanel = NSOpenPanel()
        openPanel.title = "Import Library"
        openPanel.allowedContentTypes = []
        openPanel.allowsMultipleSelection = false
        openPanel.beginSheetModal(for: window) { res in
            guard res == .OK, let url = openPanel.url else { return }
            guard let data = try? Data(contentsOf: url),
                  let envelope = try? JSONDecoder().decode(NoteEnvelope.self, from: data) else { return }

            let promptPassword = { (completion: @escaping (String?) -> Void) in
                let alert = NSAlert()
                alert.messageText = "Password Required"
                alert.informativeText = "Enter the password used when this library was exported."
                let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
                alert.accessoryView = input
                alert.addButton(withTitle: "Decrypt & Import")
                alert.addButton(withTitle: "Cancel")
                alert.beginSheetModal(for: window) { response in
                    if response == .alertFirstButtonReturn {
                        completion(input.stringValue)
                    } else {
                        completion(nil)
                    }
                }
            }

            let applyImport = { (saved: SavedNotes, assets: [NoteAsset]) in
                // The file being replaced is the only copy of the current
                // library, so keep a snapshot of it before the swap.
                NoteStore.shared.backupNow(reason: "before-import")
                NoteStore.shared.restoreAssets(assets)
                let result = NoteStore.shared.save(saved, mode: .machine, password: nil, force: true)
                let alert = NSAlert()
                switch result {
                case .written, .unchanged:
                    alert.messageText = "Library Imported"
                    alert.informativeText = "\(saved.notes.count) notes imported into your library. The previous library was backed up first."
                    alert.alertStyle = .informational
                    // Rebuild the window around the imported notes; otherwise
                    // its next save would write the old ones back over them.
                    self.onLibraryImported?()
                case .failed(let reason):
                    alert.messageText = "Import Failed"
                    alert.informativeText = "The file was read, but it could not be written. \(reason) Your existing library is unchanged."
                    alert.alertStyle = .warning
                case .newerOnDisk:
                    alert.messageText = "Import Failed"
                    alert.informativeText = "The library changed on disk during the import. Nothing was overwritten."
                    alert.alertStyle = .warning
                }
                alert.beginSheetModal(for: window)
            }

            if envelope.mode == .password {
                promptPassword { password in
                    guard let password, let saved = NoteStore.shared.load(from: url, password: password) else {
                        let alert = NSAlert()
                        alert.messageText = "Import Failed"
                        alert.informativeText = "Incorrect password or corrupt file."
                        alert.alertStyle = .warning
                        alert.beginSheetModal(for: window)
                        return
                    }
                    applyImport(saved, envelope.assets)
                }
            } else {
                guard let saved = NoteStore.shared.load(from: url) else { return }
                applyImport(saved, envelope.assets)
            }
        }
    }
}

// MARK: - Palette

private struct SettingsPalette {
    let surface: NSColor
    let pill: NSColor
    let selectedPill: NSColor
    let selectedText: NSColor
    let sidebarText: NSColor
    let divider: NSColor
    let isDark: Bool

    static let light = SettingsPalette(
        surface: NSColor(srgbRed: 241.0 / 255.0, green: 238.0 / 255.0, blue: 229.0 / 255.0, alpha: 1),
        pill: NSColor(srgbRed: 249.0 / 255.0, green: 248.0 / 255.0, blue: 226.0 / 255.0, alpha: 1),
        selectedPill: NSColor(srgbRed: 0.95, green: 0.86, blue: 0.71, alpha: 1),
        selectedText: NSColor(srgbRed: 0.85, green: 0.58, blue: 0.15, alpha: 1),
        sidebarText: NSColor(srgbRed: 0.13, green: 0.13, blue: 0.12, alpha: 1),
        divider: NSColor(srgbRed: 0.83, green: 0.82, blue: 0.79, alpha: 1),
        isDark: false
    )
}

// MARK: - Sidebar row

private final class SettingsSidebarRow: NSControl {
    var isSelected = false {
        didSet { refresh() }
    }
    var palette: SettingsPalette = .light {
        didSet { refresh() }
    }

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var hovered = false { didSet { needsDisplay = true } }
    private var trackingArea: NSTrackingArea?

    init(title: String, symbol: String) {
        super.init(frame: .zero)
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .medium))
        iconView.imageScaling = .scaleProportionallyDown
        addSubview(iconView)

        label.stringValue = title
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.cell?.truncatesLastVisibleLine = true
        addSubview(label)

        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        setAccessibilityTitle(title)
        setAccessibilityEnabled(true)
        refresh()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let h = bounds.height
        iconView.frame = NSRect(x: 13, y: (h - 16) / 2, width: 16, height: 16)
        let labelX: CGFloat = 33
        label.frame = NSRect(x: labelX, y: (h - 16) / 2, width: max(0, bounds.width - labelX - 6), height: 16)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        var fill = isSelected ? palette.selectedPill : palette.pill
        if hovered && !isSelected {
            fill = fill.blended(withFraction: 0.18, of: palette.selectedPill) ?? fill
        }
        fill.setFill()
        path.fill()
        let stroke = isSelected
            ? palette.selectedText.withAlphaComponent(0.28)
            : NSColor.white.withAlphaComponent(palette.isDark ? 0.10 : 0.60)
        stroke.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func refresh() {
        let tint = isSelected ? palette.selectedText : palette.sidebarText
        iconView.contentTintColor = tint
        label.textColor = tint
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        if isEnabled { hovered = true }
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
    }

    override func mouseDown(with event: NSEvent) {
        sendAction(action, to: target)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - Small drawing helpers

private final class RoundedFillView: NSView {
    var fillColor: NSColor = .clear { didSet { needsDisplay = true } }
    var cornerRadius: CGFloat = 12 { didSet { needsDisplay = true } }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        fillColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
}

private final class SettingsDividerView: NSView {
    var color: NSColor = .separatorColor { didSet { needsDisplay = true } }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }
}

/// A simple container that flips its coordinate system so child frames use
/// y-down (top-down) values, matching SettingsView and ThemeGridContainer.
private final class FlippedContainerView: NSView {
    override var isFlipped: Bool { true }
}
