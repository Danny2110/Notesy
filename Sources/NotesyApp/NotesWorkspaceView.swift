import AppKit
import UniformTypeIdentifiers

/// Color label dots on list rows; none means no dot is drawn.
enum NoteColor: String, Codable, CaseIterable {
    case none = ""
    case red, orange, yellow, green, blue, purple
    
    var nsColor: NSColor {
        switch self {
        case .none: return .clear
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        }
    }

    var displayName: String {
        switch self {
        case .none: return "None"
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .purple: return "Purple"
        }
    }

    /// Small filled circle for the right-click Color submenu.
    var menuSwatch: NSImage? {
        guard self != .none else { return nil }
        let image = NSImage(size: NSSize(width: 12, height: 12))
        image.lockFocus()
        nsColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 10, height: 10)).fill()
        image.unlockFocus()
        return image
    }
}

struct WorkspaceNote: Codable, Identifiable {
    var id: UUID = UUID()
    var title: String
    var body: String
    /// RTF for a body that holds a real table. Absent on plain notes, and
    /// ignored by older builds, which still find the plain cell text in `body`.
    var richBody: Data? = nil
    var folder: String
    var modified: Date = Date()
    /// Pinned notes stay at the top of every list, whatever their date.
    var isPinned = false
    /// Moved to Trash. The note keeps its folder so it can be restored there.
    var isTrashed = false
    /// When the note entered the Trash. Retention counts from here, so a note
    /// deleted months ago cannot be purged the day this field is introduced.
    var deletedAt: Date? = nil
    var isCanvas = false
    /// Whether this note is a handwriting/drawing note (distinct from canvas cards).
    var isDrawing = false
    /// Page size of a drawing note. Stored so strokes stay anchored when the
    /// window resizes or the drawing becomes scrollable.
    var drawingCanvasSize: CanvasSize? = nil
    var isLocked: Bool = false
    var noteColor: NoteColor = .none
    var canvasBlocks: [NoteBlock] = []
    var connections: [NoteConnection] = []
    var attachments: [Attachment] = []
    /// Clickable buttons shown above the note text. Stored as data, not as
    /// markdown, so a button can never be half-typed.
    var buttons: [NoteButton] = []
    /// Identifier of the Apple Notes note this was imported from, if any.
    /// Used to make repeated imports idempotent.
    var sourceID: String? = nil
    /// PNG file name inside `DrawingMedia.drawingsDirectory`. Used when the
    /// drawing came from an imported Apple Notes attachment or a dragged-in
    /// image — it becomes the paper under the ink.
    var drawingFile: String? = nil
    /// Sidecar file name (`"<uuid>.pkdrawing"`) for the editable strokes.
    var drawingStrokeFile: String? = nil
    /// Small preview PNG rendered from the strokes, used as the list thumbnail.
    var drawingPreviewFile: String? = nil

    private enum CodingKeys: String, CodingKey {
        case id, title, body, richBody, folder, modified, isPinned, isTrashed, deletedAt, isCanvas, isDrawing, drawingCanvasSize, isLocked, noteColor, canvasBlocks, connections, attachments, buttons, sourceID, drawingFile, drawingStrokeFile, drawingPreviewFile
    }

    init(id: UUID = UUID(), title: String, body: String, folder: String, modified: Date = Date(), isPinned: Bool = false, isTrashed: Bool = false, deletedAt: Date? = nil, isCanvas: Bool = false, isDrawing: Bool = false,
          drawingCanvasSize: CanvasSize? = nil,
          isLocked: Bool = false,
          noteColor: NoteColor = .none,
          canvasBlocks: [NoteBlock] = [], connections: [NoteConnection] = [], attachments: [Attachment] = [],
          buttons: [NoteButton] = [],
          sourceID: String? = nil, drawingFile: String? = nil, drawingStrokeFile: String? = nil, drawingPreviewFile: String? = nil,
          richBody: Data? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.richBody = richBody
        self.folder = folder
        self.modified = modified
        self.isPinned = isPinned
        self.isTrashed = isTrashed
        self.deletedAt = deletedAt
        self.isCanvas = isCanvas
        self.isDrawing = isDrawing
        self.drawingCanvasSize = drawingCanvasSize
        self.isLocked = isLocked
        self.noteColor = noteColor
        self.canvasBlocks = canvasBlocks
        self.connections = connections
        self.attachments = attachments
        self.buttons = buttons
        self.sourceID = sourceID
        self.drawingFile = drawingFile
        self.drawingStrokeFile = drawingStrokeFile
        self.drawingPreviewFile = drawingPreviewFile
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        body = try values.decode(String.self, forKey: .body)
        richBody = try values.decodeIfPresent(Data.self, forKey: .richBody)
        folder = try values.decode(String.self, forKey: .folder)
        modified = try values.decodeIfPresent(Date.self, forKey: .modified) ?? Date()
        isPinned = try values.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        isTrashed = try values.decodeIfPresent(Bool.self, forKey: .isTrashed) ?? false
        deletedAt = try values.decodeIfPresent(Date.self, forKey: .deletedAt)
        isCanvas = try values.decodeIfPresent(Bool.self, forKey: .isCanvas) ?? false
        isDrawing = try values.decodeIfPresent(Bool.self, forKey: .isDrawing) ?? false
        drawingCanvasSize = try values.decodeIfPresent(CanvasSize.self, forKey: .drawingCanvasSize)
        isLocked = try values.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        let rawColor = try values.decodeIfPresent(String.self, forKey: .noteColor) ?? ""
        self.noteColor = NoteColor(rawValue: rawColor) ?? .none
        canvasBlocks = try values.decodeIfPresent([NoteBlock].self, forKey: .canvasBlocks) ?? []
        connections = try values.decodeIfPresent([NoteConnection].self, forKey: .connections) ?? []
        // Synthesized `Encodable` has always written attachments; without this
        // decode they were dropped on every load.
        attachments = try values.decodeIfPresent([Attachment].self, forKey: .attachments) ?? []
        buttons = try values.decodeIfPresent([NoteButton].self, forKey: .buttons) ?? []
        sourceID = try values.decodeIfPresent(String.self, forKey: .sourceID)
        drawingFile = try values.decodeIfPresent(String.self, forKey: .drawingFile)
        drawingStrokeFile = try values.decodeIfPresent(String.self, forKey: .drawingStrokeFile)
        drawingPreviewFile = try values.decodeIfPresent(String.self, forKey: .drawingPreviewFile)
    }

    /// Explicit, because relying on the synthesized encoder left `attachments`
    /// and `sourceID` out of the store: the custom `init(from:)` made the
    /// synthesis conservative, so imported notes came back without their
    /// Apple Notes id and every re-import duplicated all 257.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(body, forKey: .body)
        try container.encodeIfPresent(richBody, forKey: .richBody)
        try container.encode(folder, forKey: .folder)
        try container.encode(modified, forKey: .modified)
        try container.encode(isPinned, forKey: .isPinned)
        try container.encode(isTrashed, forKey: .isTrashed)
        try container.encodeIfPresent(deletedAt, forKey: .deletedAt)
        try container.encode(isCanvas, forKey: .isCanvas)
        try container.encode(isDrawing, forKey: .isDrawing)
        try container.encodeIfPresent(drawingCanvasSize, forKey: .drawingCanvasSize)
        try container.encode(isLocked, forKey: .isLocked)
        try container.encode(noteColor.rawValue, forKey: .noteColor)
        try container.encode(canvasBlocks, forKey: .canvasBlocks)
        try container.encode(connections, forKey: .connections)
        try container.encode(buttons, forKey: .buttons)
        try container.encode(attachments, forKey: .attachments)
        try container.encodeIfPresent(sourceID, forKey: .sourceID)
        try container.encodeIfPresent(drawingFile, forKey: .drawingFile)
        try container.encodeIfPresent(drawingStrokeFile, forKey: .drawingStrokeFile)
        try container.encodeIfPresent(drawingPreviewFile, forKey: .drawingPreviewFile)
    }
}
/// Outcome of one Apple Notes import pass, for the completion alert.
struct AppleNotesImportSummary {
    let imported: Int
    let updated: Int
    let skipped: Int
    let folders: Int
}

/// File attachment for text notes
struct Attachment: Codable, Identifiable {
    var id: UUID = UUID()
    var fileName: String
    var fileURL: URL?
    var fileData: Data?
    var mimeType: String
    var dateAdded: Date = Date()
    
    init(fileName: String, fileURL: URL? = nil, fileData: Data? = nil, mimeType: String) {
        self.fileName = fileName
        self.fileURL = fileURL
        self.fileData = fileData
        self.mimeType = mimeType
    }
}

/// What a note row is allowed to show on the list card.
///
/// A locked note only exposes its title: no date, preview, drawing note, or
/// canvas summary can leak before it is unlocked. The row draws a padlock in
/// place of the preview instead.
struct NoteListRowContent: Equatable {
    let title: String
    let date: String?
    let preview: String?

    init(note: WorkspaceNote) {
        title = note.title
        guard !note.isLocked else {
            date = nil
            preview = nil
            return
        }
        date = note.modified.formatted(date: .abbreviated, time: .shortened)
        if note.isDrawing {
            preview = note.drawingStrokeFile == nil && note.drawingFile != nil ? "Imported drawing" : "Drawing"
        } else if note.isCanvas {
            preview = "Canvas · \(note.canvasBlocks.count) cards"
        } else if note.drawingStrokeFile != nil {
            preview = "Sketch · " + note.body.replacingOccurrences(of: "\n", with: " ")
        } else {
            preview = note.body.replacingOccurrences(of: "\n", with: " ")
        }
    }
}

/// Three-column, native Notes-style workspace backed by a small local JSON store.
@MainActor
final class NotesWorkspaceView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSTextViewDelegate, NSTextFieldDelegate, NSMenuDelegate {
    var onOpenSettings: (() -> Void)?
    
    /// Chosen theme. Only the ID is stored; the palette is resolved on demand
    /// for the appearance in effect, so a dark palette can never end up in a
    /// light window (or the reverse).
    private var themeID: ThemeID = UserDefaults.standard.selectedThemeID ?? .amber
    private var theme: NotesyTheme { themeForID(themeID).resolved(for: effectiveAppearance) }

    /// True once `init` has finished wiring the view tree. Appearance
    /// notifications can arrive while the view is being attached to a window,
    /// before the subviews exist; syncing then would touch nil layers.
    private var isConfigured = false

    /// Update the theme and sync colors
    func setTheme(_ newThemeID: ThemeID) {
        themeID = newThemeID
        syncThemeColors()
    }

    /// Re-applies the themed page after the paper-texture option is toggled.
    func applyPaperPreference() {
        PaperTexture.invalidateCache()
        syncThemeColors()
        needsDisplay = true
    }
    
    private var notes: [WorkspaceNote] = [] { didSet { save() } }
    private var folders: [String] = ["Notes"] { didSet { save() } }
    /// Queries pinned as sidebar rows. Library-level, not per-note: a saved
    /// search is about the library, so it lives in `SavedNotes` and is loaded
    /// with the rest of the store.
    private var savedSearches: [SavedSearch] = [] { didSet { save() } }
    /// The saved search the list is showing, if any. A saved search looks at the
    /// whole library, so it outranks the sidebar folder until the member picks a
    /// folder, picks a tag, or types a different query.
    private var activeSavedSearchID: UUID?
    /// Set by the manage sheet when Remove was pressed, so the sheet reopens on
    /// the list it just changed instead of a copy of the old one.
    private var didRemoveInManageSheet = false
    private var selectedFolder = "Notes" {
        didSet {
            guard oldValue != selectedFolder else { return }
            UserDefaults.standard.set(selectedFolder, forKey: Self.folderDefaultsKey)
        }
    }
    private var selectedNoteID: UUID?
    /// Open note tabs, in strip order, plus the recently closed ones.
    private var tabState = NoteTabs()
    /// The sheet behind the shelf's "+" button, retained while it is open.
    private var noteChooser: NoteChooserController?
    /// True while the shelf is out. The shelf only appears when the pointer
    /// reaches the top edge of the note area, so it never competes with the
    /// title for space until it is wanted.
    private var isTabStripRevealed = false
    /// ⌘-click in the list, ⌘T and the "+" button open a new tab; a plain
    /// selection navigates the active one.
    private var isOpeningInNewTab = false
    private var tabStripShowWorkItem: DispatchWorkItem?
    private var tabStripHideWorkItem: DispatchWorkItem?
    private var tabTrackingArea: NSTrackingArea?
    private static let openTabsDefaultsKey = "openNoteTabs"
    private let tabStripHeight: CGFloat = 38
    /// How far the page slides down while the shelf is out. The page moving
    /// (rather than the tabs covering the title) keeps every tab clickable and
    /// keeps the title visible underneath.
    private var tabStripInset: CGFloat { isTabStripRevealed ? tabStripHeight + 4 : 0 }
    private let tabShelf = GlassSurfaceView.bar(cornerRadius: 16)
    private let tabShelfContent = NSView()
    private let tabScroll = NSScrollView()
    private let tabRow = TabRowView()
    private let tabAddButton = NSButton()
    private var tabItems: [NoteTabItemView] = []
    private var canvasViews: [UUID: WorkspaceScrollView] = [:]
    private var canvasControlButtons: [NSButton] = []
    private var canvasControlSurfaces: [GlassSurfaceView] = []
    private var drawingViews: [UUID: DrawingEditorView] = [:]
    /// Id of the currently-loaded drawing note; nil means none loaded.
    /// Prevents `load(strokeData:)` from wiping ink when reselecting the same note.
    private var loadedDrawingID: UUID? = nil
    /// Regular (text) note currently shown in sketch mode. Stored per note so
    /// switching away and back keeps the sketch open, while other notes keep
    /// their normal text editor.
    private var sketchNoteID: UUID? = nil
    /// Toolbar button that opens / closes the inline sketch for a text note.
    private var sketchButton: NSButton? = nil
    /// Pending debounced save for a drawing note being edited.
    private var pendingDrawingSave: UUID? = nil
    /// Work item for the debounce timer.
    private var drawingSaveWorkItem: DispatchWorkItem? = nil
    private var toolbarButtonSurfaces: [ObjectIdentifier: GlassSurfaceView] = [:]
    /// Debounced store write for in-place note edits.
    private var storeSaveWorkItem: DispatchWorkItem? = nil
    private var leftToolbarButtons: [NSButton] = []
    private var formattingToolbarButtons: [NSButton] = []
    private var rightToolbarButtons: [NSButton] = []
    private var query = ""
    private var showsSidebar = true
    private var showsNotesList = true
    private var showsToolbar = true
    /// Chrome state to put back when focus mode is switched off.
    private var focusRestore: (sidebar: Bool, list: Bool, toolbar: Bool)? = nil
    private var isUpdatingEditor = false
    /// Whether the open body holds a real table, so typing does not pay for an
    /// RTF archive on ordinary plain-text notes.
    private var editorHasTable = false
    /// True only while `load()` is populating the model from disk. `save()` is
    /// a no-op then, otherwise the first `didSet` writes an empty store back
    /// over the file we just read.
    private var isRestoring = false
    /// True when the store on disk could not be opened with the key available
    /// on this Mac. Saves are suppressed so the file is never replaced by the
    /// empty workspace.
    private var isLibraryLocked = false
    private var hasPresentedLockedAlert = false
    /// Read by the menu bar so Save is disabled while the library is read-only.
    var libraryIsLocked: Bool { isLibraryLocked }
    /// Read by the menu bar so Duplicate is enabled only with a note selected.
    var hasSelectedNote: Bool { selectedNoteID != nil }
    /// The note a second window would show: the one selected in the list.
    var selectedNoteForPreview: UUID? { selectedNoteID }

    /// The live copy of a note, for the read-only preview window. Returning the
    /// value (not a reference) keeps the preview from ever writing the library.
    func previewNote(id: UUID) -> WorkspaceNote? {
        notes.first { $0.id == id }
    }

    /// Brings a note up in the main window, from a preview window's Edit button.
    func openNoteInMainWindow(id: UUID) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        guard notes.contains(where: { $0.id == id }) else { return }
        selectNote(id)
    }

    /// The note a snapshot of the preview window should show: a title when one
    /// is asked for, otherwise the first text note (the common case).
    func previewNoteID(matching title: String?) -> UUID? {
        if let title, let match = notes.first(where: { $0.title == title && !$0.isTrashed }) {
            return match.id
        }
        if let text = notes.first(where: { !$0.isTrashed && !$0.isDrawing && !$0.isCanvas }) {
            return text.id
        }
        return notes.first { !$0.isTrashed && !$0.isDrawing }?.id
    }
    /// Find in Note and Outline only make sense for an editable text note; the
    /// menu greys them out rather than beeping at a canvas or a locked note.
    var canSearchSelectedNote: Bool {
        guard let note = selectedNote else { return false }
        return !note.isCanvas && !note.isDrawing && !note.isLocked
    }
    /// Shown instead of an alert sheet: a sheet refuses to close on quit, which
    /// would make ⌘Q look broken while the notice is up.
    private let lockedNotice = NSView()
    private let lockedNoticeCard = RoundedCardView()
    private let lockedNoticeLabel = NSTextField(wrappingLabelWithString: "")
    private let lockedNoticeButton = NSButton(title: "Move Key", target: nil, action: nil)

    /// What the inline notice is currently saying, so a successful save can
    /// clear a save warning without dismissing an unresolved merge prompt.
    private enum StatusKind { case none, saveFailure, diskNewer, conflict }
    private var statusKind: StatusKind = .none
    private var statusPrimary: (() -> Void)?
    private var statusSecondary: (() -> Void)?
    private let statusNotice = NSView()
    private let statusNoticeCard = RoundedCardView()
    private let statusNoticeLabel = NSTextField(wrappingLabelWithString: "")
    private let statusPrimaryButton = NSButton(title: "Try Again", target: nil, action: nil)
    private let statusSecondaryButton = NSButton(title: "Dismiss", target: nil, action: nil)
    /// Small confirmation that a manual save actually reached the file.
    private let savedPill = RoundedCardView()
    private let savedPillLabel = NSTextField(labelWithString: "✓ Saved")
    private var savedPillWorkItem: DispatchWorkItem?
    /// Set by the app delegate so a dropped or double-clicked `.nty` goes
    /// through the same password + merge flow as File → Open would.
    var onOpenLibraryFile: ((URL) -> Void)?
    var onOpenNoteInNewWindow: ((UUID) -> Void)?

    static let noteDragType = NSPasteboard.PasteboardType("com.notesy.app.note-id")
    /// Whole-note copy/paste, so a note keeps its folder, tags and drawings.
    static let notePasteboardType = NSPasteboard.PasteboardType("com.notesy.app.note-json")
    private static let folderDefaultsKey = "lastSelectedFolder"
    private static let noteDefaultsKey = "lastSelectedNoteID"
    /// True while a bulk merge is assigning `notes` / `folders`. Suppresses the
    /// `didSet` saves so one import writes the store once, not per note.
    private var isBatchingSave = false
    private var isImportingNotes = false
    private var importProgressAlert: NSAlert?

    /// Ambient gradient behind every piece of chrome; gives the glass something to refract.
    private let backdrop = AmbientBackdropView()
    private lazy var toolbarGlass = GlassSurfaceView.bar(cornerRadius: 22)
    private lazy var sidebarGlass = GlassSurfaceView.panel(cornerRadius: 22)
    private let toolbarContent = NSView()
    /// Plain flipped container: folder rows are positioned by frame so the
    /// glass rows never fight AppKit's own constraints inside `NSStackView`.
    private let folderStack = FlippedStackView()
    /// Live folder row surfaces, top to bottom, used for frame layout.
    private var folderRows: [NSView] = []
    /// Folder path for each row, in the same order, so a drop can name its target.
    private var folderPaths: [String] = []
    /// Tag rows, kept apart from folder rows: a tag is a view across folders and
    /// must never become a drop target.
    private var tagRows: [NSView] = []
    /// Every row in the sidebar, in display order, for layout.
    private var sidebarRows: [NSView] = []
    /// Selected tag filter, or nil when a folder is selected.
    private var activeTag: String?
    private let folderScroll = NSScrollView()
    private let notesTable = NoteListTableView()
    private let notesScroll = NSScrollView()
    /// Glass note list panel, matching the floating chrome.
    private lazy var listCard = GlassSurfaceView.panel(cornerRadius: 22)
    /// Opaque rounded page behind the title + editor for text notes.
    private let pageCard = RoundedCardView()
    private let editorScroll = NSScrollView()
    private let editor = ChecklistTextView()
    /// Find-and-replace strip and the matches it is currently showing. The
    /// ranges are temporary attributes on the layout manager, so highlighting
    /// never touches the text, the undo stack, or the saved body.
    private let findBar = NoteFindBar()
    private let findBarGlass = GlassSurfaceView.control(cornerRadius: 12)
    private var findMatches: [NSRange] = []
    private var findMatchIndex = 0
    /// Toolbar button the outline menu hangs from, so it opens where it was
    /// clicked rather than at the mouse.
    private var outlineButton: NSButton?
    /// Toolbar buttons that own popup menus, kept so each menu can hang from
    /// its own button rather than from the toolbar's origin.
    private var folderActionsButton: NSButton?
    private var formatButton: NSButton?
    private var tableButton: NSButton?
    private var shareButton: NSButton?
    private let titleField = NSTextField(string: "")
    /// Words / reading time under the title. Empty for drawings and canvases.
    private let statsLabel = NSTextField(labelWithString: "")
    private let searchField = NSTextField()
    /// Custom capsule around the search field so the box is exactly the same
    /// 40-pt height as every toolbar circle; the system search bezel stays
    /// compact no matter how tall its frame is.
    private let searchPill = GlassSurfaceView.control(cornerRadius: 20)
    private let searchContent = NSView()
    private let searchIconButton = NSButton()
    /// Quick switcher panel for ⌘K: fuzzy-matches titles and bodies.
    private let quickSwitcher = QuickSwitcherView()
    private var quickSwitcherGlass = GlassSurfaceView.panel(cornerRadius: 16)
    private let folderHeader = NSTextField(labelWithString: "Notes")
    /// Shown in the toolbar only while the Trash folder is open and non-empty.
    private let emptyTrashButton = NSButton()
    /// Capsule glass behind Empty Trash…, styled like the toolbar circles.
    private let emptyTrashPill = GlassSurfaceView.control(cornerRadius: 15)
    /// The thin view that stretches between the left cluster and the right
    /// controls. Named so layout code can reference it without fishing for it
    /// among `toolbarContent`'s subviews — a first-wins predicate here used to
    /// match the Empty Trash button and destroy its frame.
    private let flexibleSpacer = NSView()
    /// One small chip per attachment, under the page. Attachments were stored
    /// and embedded but invisible once inserted.
    private let attachmentStrip = NSView()
    private var attachmentChips: [NSButton] = []
    /// Floating buttons for the selected note. Each one owns its position and
    /// size on the page; the layer is the page coordinate space.
    private let buttonLayer = PageButtonLayer()
    private var buttonChips: [NoteButtonChipView] = []
    /// The button whose colour the shared colour panel is editing, if any.
    private enum ButtonColorTarget {
        case note(buttonID: UUID)
        case canvas(cardID: UUID, noteID: UUID)
    }
    private var colorPanelTarget: ButtonColorTarget?
    /// The button a colour submenu was built for; menus are transient, so one
    /// value is enough.
    private var menuColorTarget: ButtonColorTarget?
    /// "Linked from: …" under the page, derived from other notes' `[[links]]`.
    private let backlinksLabel = NSTextField(labelWithString: "")
    /// Stands in for the text of a locked note.
    private let lockCard = NoteLockCard()
    /// Floating glass zoom control over the canvas.
    private let zoomHUD = GlassSurfaceView.control(cornerRadius: 18)
    private let zoomLabel = NSTextField(labelWithString: "100%")
    private var zoomOutButton: NSButton!
    private var zoomInButton: NSButton!
    /// The view inside the HUD's glass, laid out in HUD coordinates.
    private let zoomHUDContent = NSView()
    /// Floating control that stays visible while the toolbar is hidden, so the
    /// bar can always be brought back without hunting through the menu.
    private let toolbarReveal = GlassSurfaceView.control(cornerRadius: 14)
    private let toolbarRevealButton = NSButton()
    private var newNoteButton: NSButton!
    /// Kept so the Trash view can hide it: creating a drawing is not something
    /// you do while clearing out the bin.
    private var newDrawingButton: NSButton?
    /// The note-delete control. Trash hides it because its own "Empty Trash…"
    /// is the only destructive action that belongs there.
    private var deleteButton: NSButton?
    private var listColumnWidth: CGFloat = 242
    /// True while a selection change is being mirrored into the detail view, so
    /// `selectNote` does not collapse a multi-row selection back to one row.
    private var isSyncingSelection = false
    /// Guards `selectNote` against re-entry from `selectRowIndexes` while a
    /// text field is finishing its edit.
    private var isSelectingNote = false

    /// A row in the list: a date heading, or a note.
    private enum NoteListRow {
        case header(String)
        case note(WorkspaceNote)

        var note: WorkspaceNote? {
            if case .note(let note) = self { return note }
            return nil
        }
    }

    /// Notes grouped under date headings, pinned notes first. Pinned ones get
    /// their own heading so the dates below them stay in one run.
    private var listRows: [NoteListRow] {
        var rows: [NoteListRow] = []
        var current: String?
        for note in visibleNotes {
            let bucket = note.isPinned ? "Pinned" : NoteDateGroup.title(for: note.modified)
            if bucket != current {
                rows.append(.header(bucket))
                current = bucket
            }
            rows.append(.note(note))
        }
        return rows
    }

    /// The row showing `id`, skipping headings.
    private func row(for id: UUID) -> Int? {
        listRows.firstIndex { $0.note?.id == id }
    }

    private var visibleNotes: [WorkspaceNote] {
        let parsed = NoteSearch.parse(query)
        // A tag row shows that tag across every folder; typing `#tag` in the
        // search field does the same thing for one query.
        let tag = activeTag ?? parsed.tag
        let effective = NoteQuery(text: parsed.text, tag: tag, folder: parsed.folder,
                                  locked: parsed.locked, hasDrawing: parsed.hasDrawing,
                                  isCanvas: parsed.isCanvas)
        return notes.filter { note in
            if note.isTrashed { return selectedFolder == "Trash" }
            let inFolder: Bool
            if effective.folder != nil {
                // `in:folder` narrows to that folder, overriding the sidebar.
                inFolder = true
            } else if tag != nil {
                inFolder = true
            } else if selectedFolder == "All iCloud" || activeSavedSearchID != nil {
                // A saved search is about the library, not the folder row that
                // happened to be selected when it was pinned.
                inFolder = true
            } else if selectedFolder == "Canvas" {
                inFolder = note.isCanvas
            } else if selectedFolder == "Drawings" {
                inFolder = note.isDrawing
            } else {
                // A folder shows everything nested beneath it as well.
                inFolder = note.folder == selectedFolder || note.folder.hasPrefix(selectedFolder + "/")
            }
            return inFolder && NoteSearch.matches(note, query: effective)
        }.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            return $0.modified > $1.modified
        }
    }

    override var isFlipped: Bool { true }
    // Takes focus so the search field does not launch with a focus ring.
    override var acceptsFirstResponder: Bool { true }

    /// Sidebar and list shift left when the sidebar is hidden, so no dead gutter remains.
    /// When notes list is hidden, detail view takes its place.
    private var listX: CGFloat {
        if !showsSidebar && !showsNotesList { return 8 }
        if showsSidebar && !showsNotesList { return 248 }
        return showsSidebar ? 248 : 8
    }
    private var listWidth: CGFloat { showsNotesList ? listColumnWidth : 0 }
    private var detailX: CGFloat { listX + listWidth + (showsNotesList ? 8 : 0) }
    private var detailWidth: CGFloat { max(0, bounds.width - detailX - 8) }
    private var detailFrame: NSRect {
        let detailTop: CGFloat = (showsToolbar ? 68 : 12) + tabStripInset
        return NSRect(x: detailX, y: detailTop, width: detailWidth, height: max(0, bounds.height - detailTop - 8))
    }

    /// The page area below the title band. Drawing editors and the text editor
    /// share it so the title is never covered by ink.
    private var detailBodyFrame: NSRect {
        let detailTop: CGFloat = (showsToolbar ? 68 : 12) + tabStripInset
        let bodyTop = detailTop + 24 + 40 + 10
        return NSRect(x: detailX, y: bodyTop, width: detailWidth, height: max(0, bounds.height - bodyTop - 8))
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        backdrop.tone = .chrome
        backdrop.frame = bounds
        backdrop.autoresizingMask = [.width, .height]
        addSubview(backdrop)
        configureToolbar()
        configureSidebar()
        configureNotesList()
        configureEditor()
        configureCanvasHUD()
        configureQuickSwitcher()
        configureLockedNotice()
        configureStatusNotice()
        configureSavedPill()
        configureTabStrip()
        // The attachment chips and the backlink band sit on top of the page
        // card, so they are added after it rather than in configureEditor.
        [toolbarGlass, sidebarGlass, listCard, pageCard, editorScroll, titleField, statsLabel,
         attachmentStrip, buttonLayer, backlinksLabel, lockCard, zoomHUD, quickSwitcherGlass, lockedNotice, statusNotice, savedPill, findBarGlass, tabShelf].forEach(addSubview)
        // Files can be dropped on the window: another `.nty` library, or images
        // that become drawing notes. Notes dragged out of the list can be
        // dropped on a folder.
        registerForDraggedTypes([.fileURL, Self.noteDragType])
        rebuildFolderRows()
        notesTable.reloadData()
        showEmptyEditor()

        // Apply theme colors after setup
        isConfigured = true
        syncThemeColors()
        // The store read touches the keychain, which can wait on system UI.
        // Never do that before the window exists.
        loadAfterFirstPaint()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    /// A light/dark switch has to repaint every themed surface, not just the
    /// ones AppKit names as dynamic colors.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        guard isConfigured else { return }
        syncThemeColors()
    }

    override func layout() {
        super.layout()
        backdrop.frame = bounds

        // Floating toolbar bar, inset from every window edge so its radius reads.
        let toolbarY: CGFloat = showsToolbar ? 8 : -56
        toolbarGlass.frame = NSRect(x: 10, y: toolbarY, width: max(0, bounds.width - 20), height: 56)
        toolbarGlass.isHidden = !showsToolbar
        toolbarContent.frame = NSRect(origin: .zero, size: toolbarGlass.bounds.size)

        // While the bar is hidden, leave a small pill afloat so it can be restored.
        toolbarReveal.isHidden = showsToolbar
        if !showsToolbar {
            let revealSide: CGFloat = 34
            toolbarReveal.frame = NSRect(x: max(12, bounds.width - revealSide - 16), y: 10,
                                         width: revealSide, height: revealSide)
            addSubview(toolbarReveal, positioned: .above, relativeTo: nil)
        }

        // Floating sidebar panel, inset from the window edges and above the bar's band.
        let sidebarTop: CGFloat = showsToolbar ? 68 : 12
        sidebarGlass.isHidden = !showsSidebar
        sidebarGlass.frame = NSRect(x: 8, y: sidebarTop, width: 232, height: max(0, bounds.height - sidebarTop - 8))
        folderScroll.frame = sidebarGlass.bounds
        folderStack.frame = NSRect(x: 0, y: 0, width: max(0, sidebarGlass.bounds.width),
                                   height: max(sidebarGlass.bounds.height, CGFloat(sidebarRows.count) * 40 + 22))
        layoutFolderRows()

        // Notes list panel (middle) - can be hidden
        let listTop: CGFloat = showsToolbar ? 68 : 12
        listCard.isHidden = !showsNotesList
        listCard.frame = NSRect(x: listX, y: listTop, width: listWidth, height: max(0, bounds.height - listTop - 8))
        notesScroll.frame = listCard.bounds
        notesTable.frame = NSRect(origin: .zero, size: notesScroll.contentSize)
        
        // Detail view (right) - expands when list is hidden
        let detailTop: CGFloat = (showsToolbar ? 68 : 12) + tabStripInset
        pageCard.frame = NSRect(x: detailX, y: detailTop, width: detailWidth, height: max(0, bounds.height - detailTop - 8))
        // Title sits on its own band at the top of the page card; the editor
        // starts below it so body text never runs underneath the title.
        let titleTop = detailTop + 24
        let titleHeight: CGFloat = 40
        let statsWidth: CGFloat = 150
        titleField.frame = NSRect(x: detailX + 48, y: titleTop, width: max(0, detailWidth - 96 - statsWidth), height: titleHeight)
        statsLabel.frame = NSRect(x: detailX + detailWidth - 48 - statsWidth, y: titleTop + 22, width: statsWidth, height: 18)
        // Floating buttons share the page area with the text and the ink; the
        // layer is raised above both so they stay clickable.
        layoutButtonLayer()
        // The find bar takes its height out of the body area while it is open,
        // so a match on the first line is never hidden behind the strip.
        let findHeight: CGFloat = findBar.isHidden ? 0 : findBar.preferredHeight
        let bodyTop = titleTop + titleHeight + 10 + (findHeight > 0 ? findHeight + 8 : 0)
        findBarGlass.frame = NSRect(x: detailX + 48, y: titleTop + titleHeight + 10,
                                    width: max(0, detailWidth - 96), height: findHeight)
        findBar.frame = NSRect(origin: .zero, size: findBarGlass.bounds.size)
        let stripHeight: CGFloat = selectedNote?.attachments.isEmpty == false ? 34 : 0
        let backlinkHeight: CGFloat = backlinksLabel.stringValue.isEmpty ? 0 : 20
        let bodyHeight = max(0, bounds.height - bodyTop - 8 - stripHeight - backlinkHeight)
        attachmentStrip.isHidden = stripHeight == 0
        attachmentStrip.frame = NSRect(x: detailX + 40, y: bounds.height - 8 - stripHeight + 2,
                                       width: max(0, detailWidth - 80), height: max(0, stripHeight - 4))
        layoutAttachmentChips()
        backlinksLabel.isHidden = backlinkHeight == 0
        backlinksLabel.frame = NSRect(x: detailX + 48,
                                      y: bounds.height - 8 - stripHeight - backlinkHeight + 2,
                                      width: max(0, detailWidth - 96), height: 18)
        editorScroll.frame = NSRect(x: detailX, y: bodyTop, width: detailWidth, height: bodyHeight)
        // A locked note shows its title and a card, not the editor.
        let locked = selectedNote?.isLocked == true
        lockCard.isHidden = !locked
        if locked {
            lockCard.apply(background: theme.contentBackground, border: theme.borderColor)
            lockCard.frame = NSRect(x: detailX + 40, y: bodyTop, width: max(0, detailWidth - 80), height: max(0, bodyHeight - 20))
        }
        editor.frame = NSRect(x: 0, y: 0, width: max(0, editorScroll.contentSize.width - 96), height: max(1000, editorScroll.contentSize.height))
        editor.textContainer?.containerSize = NSSize(width: max(0, editorScroll.contentSize.width - 96), height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = true
        for canvas in canvasViews.values {
            canvas.frame = NSRect(x: detailX, y: detailTop, width: detailWidth, height: max(0, bounds.height - detailTop - 8))
        }
        // Drawing editors sit above the editor scroll so they show when a
        // drawing note is selected and hide otherwise; the title band stays
        // above the paper so the title never overlaps ink.
        let drawBodyTop = bodyTop
        let drawBodyHeight = bodyHeight
        for view in drawingViews.values {
            view.frame = NSRect(x: detailX, y: drawBodyTop, width: detailWidth, height: drawBodyHeight)
        }
        layoutToolbar()
        layoutHUD()
        layoutLockedNotice()
        layoutStatusNotice()
        layoutTabStrip()
        let pillWidth: CGFloat = 84
        savedPill.frame = NSRect(x: detailX + detailWidth - pillWidth - 24,
                                 y: bounds.height - 48, width: pillWidth, height: 26)
        savedPillLabel.frame = savedPill.bounds.insetBy(dx: 6, dy: 5)
    }

    private func configureToolbar() {
        toolbarGlass.contentView = toolbarContent

        // Left group: sidebar, new folder, folder header, more
        leftToolbarButtons = [
            addGlassToolbarButton("sidebar.left", help: "Show or hide folders", action: #selector(toggleSidebar)),
            addGlassToolbarButton("folder.badge.plus", help: "New Folder", action: #selector(newFolder))
        ]
        folderHeader.font = .systemFont(ofSize: 15, weight: .semibold)
        toolbarContent.addSubview(folderHeader)
        emptyTrashPill.style = .clear
        emptyTrashPill.isInteractive = true
        emptyTrashButton.title = "Empty Trash…"
        emptyTrashButton.isBordered = false
        emptyTrashButton.font = .systemFont(ofSize: 12, weight: .medium)
        emptyTrashButton.contentTintColor = .systemRed
        emptyTrashButton.alignment = .center
        emptyTrashButton.toolTip = "Permanently delete every note in Trash"
        emptyTrashButton.target = self
        emptyTrashButton.action = #selector(emptyTrashAction)
        emptyTrashPill.contentView = emptyTrashButton
        emptyTrashPill.isHidden = true
        toolbarContent.addSubview(emptyTrashPill)
        let folderActions = addGlassToolbarButton("ellipsis", help: "More folder actions", action: #selector(openFolderActions))
        folderActionsButton = folderActions
        leftToolbarButtons.append(folderActions)
        newNoteButton = addGlassToolbarButton("square.and.pencil", help: "New Note", action: #selector(newNote))
        newDrawingButton = addGlassToolbarButton("scribble", help: "New Drawing", action: #selector(newDrawing))
        if let newDrawingButton { leftToolbarButtons.append(newDrawingButton) }

        toolbarContent.addSubview(flexibleSpacer)

        // Center group: formatting
        let format = addGlassToolbarButton("textformat", help: "Text formatting", action: #selector(formatMenu))
        formatButton = format
        let table = addGlassToolbarButton("tablecells", help: "Insert table", action: #selector(showTableSizePicker))
        tableButton = table
        formattingToolbarButtons = [
            format,
            addGlassToolbarButton("checklist", help: "Insert checklist item", action: #selector(insertChecklist)),
            table,
            addGlassToolbarButton("paperclip", help: "Attach a file", action: #selector(attachFile))
        ]
        // Sketch toggle for ordinary text notes; hidden unless one is selected.
        let sketch = addGlassToolbarButton("pencil.tip.crop.circle", help: "Sketch on this note", action: #selector(toggleSketch))
        sketchButton = sketch
        formattingToolbarButtons.append(sketch)
        setSketchControlVisible(false)
        // Outline: a menu of this note's headings.
        let outline = addGlassToolbarButton("list.bullet.indent", help: "Outline of this note", action: #selector(showOutline))
        outlineButton = outline
        formattingToolbarButtons.append(outline)

        // Canvas controls
        canvasControlButtons = [
            addGlassToolbarButton("plus.square", help: "Add card to canvas", action: #selector(addCanvasCard)),
            addGlassToolbarButton("arrow.up.left.and.arrow.down.right", help: "Fit canvas to window", action: #selector(fitCanvas))
        ]
        canvasControlSurfaces = canvasControlButtons.compactMap(toolbarSurface(for:))

        // Right group: share, delete, settings
        let share = addGlassToolbarButton("square.and.arrow.up", help: "Share note", action: #selector(shareNote))
        shareButton = share
        deleteButton = addGlassToolbarButton("trash", help: "Delete note", action: #selector(deleteSelectedNote))
        rightToolbarButtons = [
            share,
            deleteButton!,
            addGlassToolbarButton("menubar.rectangle", help: "Show or hide toolbar", action: #selector(toggleToolbar)),
            addGlassToolbarButton("gearshape", help: "Settings", action: #selector(showSettings))
        ]

        searchPill.style = .clear
        searchPill.isInteractive = true
        searchField.placeholderString = "Search or #tag"
        searchField.font = .systemFont(ofSize: 16)
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.backgroundColor = .clear
        searchField.focusRingType = .none
        searchField.cell?.usesSingleLineMode = true
        searchField.lineBreakMode = .byTruncatingTail
        searchField.textColor = .labelColor
        searchField.toolTip = "Search titles, bodies, tags and canvas cards. #tag filters by tag; in:folder, is:locked, is:unlocked, has:drawing, is:canvas narrow further."
        searchField.setAccessibilityLabel("Search notes")
        searchField.setAccessibilityHelp("Search titles, bodies, tags and canvas cards. #tag filters by tag; in:folder, is:locked, is:unlocked, has:drawing, is:canvas narrow further.")
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchChanged)
        searchIconButton.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Saved searches")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 17, weight: .medium))
        searchIconButton.isBordered = false
        searchIconButton.bezelStyle = .regularSquare
        searchIconButton.imageScaling = .scaleProportionallyDown
        searchIconButton.contentTintColor = .secondaryLabelColor
        searchIconButton.toolTip = "Saved searches"
        searchIconButton.setAccessibilityLabel("Saved searches")
        searchIconButton.target = self
        searchIconButton.action = #selector(showSearchMenu)
        searchContent.addSubview(searchIconButton)
        searchContent.addSubview(searchField)
        searchPill.contentView = searchContent
        searchMenu.delegate = self
        toolbarContent.addSubview(searchPill)

        // Always-available restore control for a hidden toolbar.
        toolbarReveal.isInteractive = true
        toolbarReveal.style = .clear
        toolbarRevealButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Show toolbar")
        toolbarRevealButton.bezelStyle = .circular
        toolbarRevealButton.isBordered = false
        toolbarRevealButton.imageScaling = .scaleProportionallyDown
        toolbarRevealButton.contentTintColor = .labelColor
        toolbarRevealButton.toolTip = "Show toolbar (⌥⌘T)"
        toolbarRevealButton.target = self
        toolbarRevealButton.action = #selector(toggleToolbar)
        toolbarRevealButton.frame = NSRect(x: 0, y: 0, width: 34, height: 34)
        toolbarReveal.contentView = toolbarRevealButton
        toolbarReveal.isHidden = true
        addSubview(toolbarReveal)
    }

    @discardableResult
    private func addGlassToolbarButton(_ symbol: String, help: String, action: Selector) -> NSButton {
        // Create a glass surface for the button
        let glass = GlassSurfaceView.control(cornerRadius: 12)
        glass.isInteractive = true
        glass.style = .clear
        toolbarContent.addSubview(glass)

        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: help) ?? NSImage(), target: self, action: action)
        button.bezelStyle = .circular
        button.isBordered = false
        button.cell?.backgroundStyle = .raised
        button.toolTip = help
        button.contentTintColor = .labelColor
        button.imageScaling = .scaleProportionallyDown
        // The tooltip is already the human name; VoiceOver should hear it too.
        button.setAccessibilityLabel(help)
        button.setAccessibilityRole(.button)
        glass.contentView = button
        toolbarButtonSurfaces[ObjectIdentifier(button)] = glass

        // Set fixed size for glass and button - layoutToolbar will position them.
        // The button fills the whole glass so the entire circle is clickable.
        glass.frame = NSRect(x: 0, y: 0, width: 40, height: 40)
        button.frame = NSRect(x: 0, y: 0, width: 40, height: 40)

        return button
    }

    /// Trash keeps every glass circle in the toolbar, but only navigation and
    /// New Note keep a symbol. Empty Trash… is the one note action that still
    /// applies, shown as a pill right after the folder header. The blanked
    /// buttons stay hidden (inert), while their glass surfaces remain in place
    /// so the row keeps its shape and nothing shifts when switching folders.
    private func applyTrashToolbarChrome() {
        let inTrash = isTrashFolder
        func symbol(_ button: NSButton?, _ visible: Bool) {
            button?.isHidden = !visible
        }
        if inTrash {
            symbol(newNoteButton, true)
            for button in rightToolbarButtons { symbol(button, false) }
            for button in formattingToolbarButtons { symbol(button, false) }
            for button in canvasControlButtons { symbol(button, false) }
            // In Trash the sketch and canvas circles stay put even when the
            // selected note would not normally offer them.
            if let sketchButton { toolbarSurface(for: sketchButton)?.isHidden = false }
            for surface in canvasControlSurfaces { surface.isHidden = false }
        } else {
            for button in rightToolbarButtons { symbol(button, true) }
            for button in formattingToolbarButtons where button !== sketchButton {
                symbol(button, true)
            }
            // Sketch and canvas control visibility follow the selected note
            // through setSketchControlVisible / setCanvasControlsVisible.
        }
    }

    /// Lays out inside the glass bar's own bounds using Auto Layout for glass buttons.
    private func layoutToolbar() {
        applyTrashToolbarChrome()
        let bar = toolbarGlass.frame
        // One deterministic left-to-right pass. The old version anchored the
        // center group, the right group and the canvas controls all from the
        // right edge, so the canvas controls landed exactly on top of
        // Share / Trash / Menu / Gear.
        let side: CGFloat = 40
        let gap: CGFloat = 6
        let buttonY = (bar.height - side) / 2

        let leftGlass = leftToolbarButtons.compactMap(toolbarSurface(for:)).filter { !$0.isHidden }
        let newNoteGlass = toolbarSurface(for: newNoteButton).flatMap { $0.isHidden ? nil : $0 }
        let canvasGlass = canvasControlSurfaces.filter { !$0.isHidden }
        let centerGlass = formattingToolbarButtons.compactMap(toolbarSurface(for:)).filter { !$0.isHidden }
        let rightGlass = rightToolbarButtons.compactMap(toolbarSurface(for:)).filter { !$0.isHidden }

        // Search pill: the same 40-pt height as every toolbar circle, with a
        // larger 16-pt field inside.
        let searchWidth: CGFloat = min(300, max(200, bounds.width * 0.18))
        searchPill.frame = NSRect(x: bar.width - searchWidth - 12, y: buttonY,
                                  width: searchWidth, height: side)
        let iconSize: CGFloat = 22
        let iconX: CGFloat = 12
        searchIconButton.frame = NSRect(x: iconX, y: (side - iconSize) / 2, width: iconSize, height: iconSize)
        let fieldX = iconX + iconSize + 5
        let fieldHeight: CGFloat = 24
        searchField.frame = NSRect(x: fieldX, y: (side - fieldHeight) / 2,
                                   width: max(0, searchWidth - fieldX - 12), height: fieldHeight)

        // Right edge -> left: search, actions, canvas controls, formatting,
        // then New Note. Keep every note action in one right-aligned cluster.
        var x = searchPill.frame.minX - gap
        for glass in rightGlass.reversed() {
            x -= side
            glass.frame = NSRect(x: x, y: buttonY, width: side, height: side)
            x -= gap
        }
        for glass in canvasGlass.reversed() {
            x -= side
            glass.frame = NSRect(x: x, y: buttonY, width: side, height: side)
            x -= gap
        }
        for glass in centerGlass.reversed() {
            x -= side
            glass.frame = NSRect(x: x, y: buttonY, width: side, height: side)
            x -= gap
        }
        if let newNoteGlass {
            x -= side
            newNoteGlass.frame = NSRect(x: x, y: buttonY, width: side, height: side)
            x -= gap
        }

        // Left edge -> right: sidebar, new folder, ellipsis, folder header.
        var lx: CGFloat = 18 - bar.minX
        for glass in leftGlass {
            glass.frame = NSRect(x: lx, y: buttonY, width: side, height: side)
            lx += side + gap
        }
        folderHeader.sizeToFit()
        let headerWidth = max(40, ceil(folderHeader.frame.width))
        folderHeader.frame = NSRect(x: lx + 2, y: (bar.height - 24) / 2, width: headerWidth, height: 24)
        let trashOpen = selectedFolder == "Trash" && notes.first { $0.isTrashed } != nil
        emptyTrashPill.isHidden = !trashOpen
        emptyTrashButton.isHidden = !trashOpen
        if trashOpen {
            // A capsule pill, like the mock: red label on a light glass pill.
            let pillHeight: CGFloat = 30
            emptyTrashButton.sizeToFit()
            let textWidth = ceil(emptyTrashButton.frame.width)
            let bx = folderHeader.frame.maxX + 12
            // Never run into the right-hand cluster: clamp against where the
            // leftmost right-cluster circle starts.
            let room = max(0, x + gap - bx)
            let w = min(max(96, textWidth + 28), room)
            let y = buttonY + (side - pillHeight) / 2
            emptyTrashPill.frame = NSRect(x: bx, y: y, width: w, height: pillHeight)
            emptyTrashButton.frame = NSRect(origin: .zero, size: emptyTrashPill.bounds.size)
        }

        flexibleSpacer.frame = NSRect(x: folderHeader.frame.maxX + 8, y: 0,
                                      width: max(8, (x + gap) - folderHeader.frame.maxX - 16), height: 1)
    }

    private func toolbarSurface(for button: NSButton) -> GlassSurfaceView? {
        toolbarButtonSurfaces[ObjectIdentifier(button)]
    }

    /// Pops a menu directly below a toolbar button.
    ///
    /// Each toolbar button lives inside its own 40×40 glass surface, so the
    /// button's own `frame` is always `(0, 0, 40, 40)` and coordinates handed
    /// to `toolbarContent` collapsed every popup to the toolbar's top-left.
    /// Resolving the point in the button's surface pins the menu under the
    /// button that opened it. AppKit shifts the menu sideways when it would
    /// otherwise run off the screen edge.
    private func popUpMenu(_ menu: NSMenu,
                           below button: NSButton?,
                           style: StyledPopupMenu.Style = .standard) {
        guard let button,
              let surface = toolbarSurface(for: button) ?? button.superview,
              let hostWindow = surface.window else {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: self)
            return
        }
        StyledPopupMenu.present(menu: menu,
                                below: surface,
                                in: hostWindow,
                                theme: theme,
                                style: style)
    }

    /// Standard-sized SF Symbol used as a leading icon in a styled popup row.
    private func popupSymbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private func configureSidebar() {
        folderScroll.drawsBackground = false
        folderScroll.hasVerticalScroller = true
        folderScroll.autoresizingMask = [.width, .height]
        folderScroll.documentView = folderStack
        sidebarGlass.contentView = folderScroll
        folderHeader.stringValue = folderDisplayName(selectedFolder)
    }

    private func configureQuickSwitcher() {
        // A results list floats over note text, so it paints its own near-opaque
        // reading surface; glass alone would let the page show through the rows.
        quickSwitcher.wantsLayer = true
        quickSwitcher.layer?.cornerRadius = 16
        quickSwitcher.layer?.masksToBounds = true
        quickSwitcherGlass.contentView = quickSwitcher
        quickSwitcherGlass.isHidden = true
        quickSwitcher.onSelect = { [weak self] noteID in
            self?.hideQuickSwitcher()
            self?.selectNote(noteID)
        }
        quickSwitcher.onCancel = { [weak self] in self?.hideQuickSwitcher() }
    }

    private func configureNotesList() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
        column.title = "Notes"
        column.width = listColumnWidth
        notesTable.addTableColumn(column)
        notesTable.headerView = nil
        notesTable.rowHeight = 72
        notesTable.allowsMultipleSelection = true
        notesTable.dataSource = self
        notesTable.delegate = self
        // The row view paints its own rounded, theme-coloured selection; the
        // style must stay `.regular` or AppKit skips drawSelection entirely.
        notesTable.selectionHighlightStyle = .regular
        notesTable.backgroundColor = .clear
        notesTable.gridColor = NSColor.clear
        notesTable.usesAlternatingRowBackgroundColors = false
        notesTable.intercellSpacing = NSSize(width: 0, height: 0)
        notesScroll.documentView = notesTable
        notesScroll.hasVerticalScroller = true
        notesScroll.drawsBackground = false
        notesScroll.backgroundColor = .clear
        notesScroll.autoresizingMask = [.width, .height]
        listCard.contentView = notesScroll
        listCard.style = .clear
        notesTable.contextMenuForRow = { [weak self] row in self?.contextMenu(forRow: row) }
        notesTable.canSelectRow = { [weak self] row in
            guard let self, self.listRows.indices.contains(row) else { return false }
            return self.listRows[row].note != nil
        }
        notesTable.setAccessibilityLabel("Notes")
        notesTable.setAccessibilityRole(.table)
    }

    private func configureEditor() {
        titleField.font = .systemFont(ofSize: 26, weight: .bold)
        titleField.isBordered = false
        titleField.drawsBackground = false
        titleField.focusRingType = .none
        titleField.delegate = self
        titleField.placeholderString = "Title"
        titleField.setAccessibilityLabel("Note title")
        editor.isRichText = true
        editor.allowsUndo = true
        editor.font = .systemFont(ofSize: 15)
        editor.textColor = .labelColor
        editor.textContainerInset = NSSize(width: 48, height: 8)
        editor.delegate = self
        editor.setAccessibilityLabel("Note body")
        editorScroll.documentView = editor
        editorScroll.hasVerticalScroller = true
        editorScroll.drawsBackground = false
        pageCard.cornerRadius = 14
        pageCard.fillColor = .textBackgroundColor
        pageCard.borderColor = .separatorColor

        statsLabel.font = .systemFont(ofSize: 11, weight: .medium)
        statsLabel.alignment = .right
        statsLabel.textColor = .secondaryLabelColor
        statsLabel.isBordered = false
        statsLabel.drawsBackground = false
        statsLabel.isSelectable = false
        statsLabel.isHidden = true

        attachmentStrip.isHidden = true

        backlinksLabel.font = .systemFont(ofSize: 11, weight: .medium)
        backlinksLabel.textColor = .secondaryLabelColor
        backlinksLabel.lineBreakMode = .byTruncatingTail
        backlinksLabel.isHidden = true

        lockCard.isHidden = true
        lockCard.onUnlock = { [weak self] in self?.unlockSelectedNote() }

        // Clicking [[Another Note]] opens it.
        editor.onOpenNoteLink = { [weak self] title in
            self?.openNote(titled: title)
        }

        // The find bar floats over the page and reserves its own height, so a
        // match at the top of the note is never hidden behind it.
        findBar.isHidden = true
        findBarGlass.isHidden = true
        findBar.onQueryChanged = { [weak self] text, caseSensitive in
            self?.refreshFind(for: text, caseSensitive: caseSensitive, moveToFirst: true)
        }
        findBar.onNext = { [weak self] in self?.stepFind(forward: true) }
        findBar.onPrevious = { [weak self] in self?.stepFind(forward: false) }
        findBar.onReplace = { [weak self] replacement in self?.replaceCurrentMatch(with: replacement) }
        findBar.onReplaceAll = { [weak self] replacement in self?.replaceAllMatches(with: replacement) }
        findBar.onClose = { [weak self] in self?.hideFindBar() }
        findBar.onHeightChanged = { [weak self] in
            guard let self else { return }
            self.needsLayout = true
            self.layoutSubtreeIfNeeded()
        }
        findBarGlass.contentView = findBar
    }

    /// Floating glass control over the canvas: zoom out, percentage, zoom in.
    private func configureCanvasHUD() {
        zoomHUDContent.autoresizingMask = [.width, .height]
        zoomLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        zoomLabel.textColor = .labelColor
        zoomLabel.alignment = .center
        zoomLabel.isBordered = false
        zoomLabel.drawsBackground = false
        zoomOutButton = NSButton(image: NSImage(systemSymbolName: "minus.magnifyingglass", accessibilityDescription: "Zoom out") ?? NSImage(),
                                 target: self, action: #selector(zoomCanvasOut))
        zoomOutButton.bezelStyle = .circular
        zoomOutButton.isBordered = true
        zoomOutButton.contentTintColor = .labelColor
        zoomInButton = NSButton(image: NSImage(systemSymbolName: "plus.magnifyingglass", accessibilityDescription: "Zoom in") ?? NSImage(),
                                target: self, action: #selector(zoomCanvasIn))
        zoomInButton.bezelStyle = .circular
        zoomInButton.isBordered = true
        zoomInButton.contentTintColor = .labelColor
        [zoomOutButton, zoomLabel, zoomInButton].forEach(zoomHUDContent.addSubview)
        zoomHUD.contentView = zoomHUDContent
        zoomHUD.isHidden = true
    }

    /// Inline notice for a library that cannot be opened. Deliberately not a
    /// sheet: AppKit refuses to terminate while one is attached, so ⌘Q would
    /// silently do nothing exactly when the user most wants out.
    private func configureLockedNotice() {
        lockedNoticeCard.cornerRadius = 14
        lockedNoticeCard.fillColor = .controlBackgroundColor
        lockedNoticeCard.borderColor = .separatorColor
        lockedNoticeCard.frame = lockedNotice.bounds
        lockedNoticeCard.autoresizingMask = [.width, .height]
        lockedNotice.addSubview(lockedNoticeCard)

        lockedNoticeLabel.font = .systemFont(ofSize: 13)
        lockedNoticeLabel.textColor = .secondaryLabelColor
        lockedNoticeLabel.alignment = .natural
        lockedNotice.addSubview(lockedNoticeLabel)

        lockedNoticeButton.bezelStyle = .rounded
        lockedNoticeButton.target = self
        lockedNoticeButton.action = #selector(unlockLibraryTapped)
        lockedNotice.addSubview(lockedNoticeButton)

        lockedNotice.isHidden = true
    }

    private func layoutLockedNotice() {
        guard !lockedNotice.isHidden else { return }
        let top: CGFloat = showsToolbar ? 68 : 12
        let frame = NSRect(x: detailX, y: top + 8, width: detailWidth, height: 96)
        lockedNotice.frame = frame
        lockedNoticeLabel.frame = NSRect(x: 18, y: 14, width: max(0, frame.width - 36), height: 44)
        let buttonWidth = max(120, min(180, frame.width - 36))
        lockedNoticeButton.frame = NSRect(x: 18, y: 64, width: buttonWidth, height: 24)
    }

    /// Inline status notice for save trouble and second copies of the library.
    /// Like the locked notice, it is not a sheet: a sheet blocks termination.
    private func configureStatusNotice() {
        statusNoticeCard.cornerRadius = 14
        statusNoticeCard.fillColor = .controlBackgroundColor
        statusNoticeCard.borderColor = .separatorColor
        statusNoticeCard.frame = statusNotice.bounds
        statusNoticeCard.autoresizingMask = [.width, .height]
        statusNotice.addSubview(statusNoticeCard)

        statusNoticeLabel.font = .systemFont(ofSize: 13)
        statusNoticeLabel.textColor = .secondaryLabelColor
        statusNoticeLabel.alignment = .natural
        statusNotice.addSubview(statusNoticeLabel)

        statusPrimaryButton.bezelStyle = .rounded
        statusPrimaryButton.target = self
        statusPrimaryButton.action = #selector(statusPrimaryTapped)
        statusNotice.addSubview(statusPrimaryButton)

        statusSecondaryButton.bezelStyle = .rounded
        statusSecondaryButton.target = self
        statusSecondaryButton.action = #selector(statusSecondaryTapped)
        statusNotice.addSubview(statusSecondaryButton)

        statusNotice.isHidden = true

        for view in [statusNoticeLabel, statusPrimaryButton, statusSecondaryButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            statusNoticeLabel.topAnchor.constraint(equalTo: statusNotice.topAnchor, constant: 14),
            statusNoticeLabel.leadingAnchor.constraint(equalTo: statusNotice.leadingAnchor, constant: 18),
            statusNoticeLabel.trailingAnchor.constraint(equalTo: statusNotice.trailingAnchor, constant: -18),
            statusNoticeLabel.heightAnchor.constraint(lessThanOrEqualToConstant: 48),

            statusPrimaryButton.topAnchor.constraint(equalTo: statusNoticeLabel.bottomAnchor, constant: 10),
            statusPrimaryButton.leadingAnchor.constraint(equalTo: statusNotice.leadingAnchor, constant: 18),
            statusPrimaryButton.widthAnchor.constraint(equalToConstant: 132),
            statusPrimaryButton.heightAnchor.constraint(equalToConstant: 24),

            statusSecondaryButton.topAnchor.constraint(equalTo: statusPrimaryButton.topAnchor),
            statusSecondaryButton.leadingAnchor.constraint(equalTo: statusPrimaryButton.trailingAnchor, constant: 8),
            statusSecondaryButton.widthAnchor.constraint(equalToConstant: 132),
            statusSecondaryButton.heightAnchor.constraint(equalToConstant: 24),
            statusSecondaryButton.bottomAnchor.constraint(lessThanOrEqualTo: statusNotice.bottomAnchor, constant: -14)
        ])
    }

    private func configureSavedPill() {
        savedPill.cornerRadius = 13
        savedPill.fillColor = .controlBackgroundColor
        savedPill.borderColor = .separatorColor
        savedPillLabel.font = .systemFont(ofSize: 11, weight: .medium)
        savedPillLabel.textColor = .secondaryLabelColor
        savedPillLabel.alignment = .center
        savedPill.addSubview(savedPillLabel)
        savedPill.isHidden = true
    }

    /// Browser-style tab shelf for open notes. The shelf itself lives off the
    /// top edge until the pointer gets close; the note page slides down to make
    /// room rather than the tabs covering the title.
    private func configureTabStrip() {
        tabShelf.cornerRadius = 16
        tabShelf.style = .clear
        tabShelf.isInteractive = true
        tabShelf.alphaValue = 0

        tabScroll.drawsBackground = false
        tabScroll.borderType = .noBorder
        tabScroll.hasHorizontalScroller = false
        tabScroll.hasVerticalScroller = false
        tabScroll.autohidesScrollers = true
        tabScroll.verticalScrollElasticity = .none
        tabScroll.horizontalScrollElasticity = .allowed
        tabScroll.contentView.postsBoundsChangedNotifications = true
        tabScroll.documentView = tabRow

        tabAddButton.bezelStyle = .circular
        tabAddButton.isBordered = false
        tabAddButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Choose a note or create one")
        tabAddButton.imageScaling = .scaleProportionallyDown
        tabAddButton.contentTintColor = .labelColor
        tabAddButton.toolTip = "Choose a note or create one"
        tabAddButton.setAccessibilityLabel("Choose a note or create one")
        tabAddButton.setAccessibilityRole(.button)
        tabAddButton.target = self
        tabAddButton.action = #selector(newTabFromShelf)

        tabShelfContent.addSubview(tabScroll)
        tabShelfContent.addSubview(tabAddButton)
        tabShelf.contentView = tabShelfContent
        tabRow.frame = NSRect(x: 0, y: 0, width: 1, height: tabStripHeight - 8)
    }

    /// Lays out the shelf and the tab row it hosts. The shelf frame depends on
    /// `isTabStripRevealed`, so a change to that flag is animated by the usual
    /// layout pass.
    private func layoutTabStrip() {
        let top: CGFloat = showsToolbar ? 68 : 12
        let leading: CGFloat = 6
        let trailing: CGFloat = showsToolbar ? 6 : 48
        let width = max(0, detailWidth - leading - trailing)
        let shelfY = top - 2 - (isTabStripRevealed ? 0 : tabStripHeight)
        tabShelf.frame = NSRect(x: detailX + leading, y: shelfY, width: width, height: tabStripHeight)

        let shelf = tabShelf.bounds
        let buttonSize: CGFloat = 26
        tabAddButton.frame = NSRect(x: shelf.width - buttonSize - 7,
                                    y: (shelf.height - buttonSize) / 2,
                                    width: buttonSize, height: buttonSize)
        tabScroll.frame = NSRect(x: 7, y: 4, width: max(0, shelf.width - buttonSize - 21),
                                 height: shelf.height - 8)
        layoutTabItems()
    }

    private func layoutTabItems() {
        let height = tabScroll.contentSize.height
        var x: CGFloat = 1
        for item in tabItems {
            let width = item.preferredWidth
            item.frame = NSRect(x: x, y: (height - NoteTabItemView.tabHeight) / 2, width: width, height: NoteTabItemView.tabHeight)
            x += width + 5
        }
        tabRow.frame = NSRect(x: 0, y: 0, width: max(x, 1), height: max(height, tabStripHeight - 8))
    }

    /// Rebuilds the visible tab items to match `tabState` and `notes`, then
    /// scrolls the active tab into view.
    private func rebuildTabStrip(animated: Bool = true) {
        let previousIDs = tabState.ids
        tabState.prune { id in notes.contains { $0.id == id && !$0.isTrashed } }
        if tabState.ids != previousIDs { persistOpenTabs() }

        for item in tabItems { item.removeFromSuperview() }
        tabItems.removeAll()
        let currentTheme = theme
        for id in tabState.ids {
            guard let note = notes.first(where: { $0.id == id }) else { continue }
            let item = NoteTabItemView(noteID: id, title: note.title, theme: currentTheme,
                                       isActive: id == selectedNoteID,
                                       dotColor: note.noteColor == .none ? nil : note.noteColor.nsColor)
            item.hasOtherTabs = tabState.count > 1
            item.onSelect = { [weak self] in
                guard let self else { return }
                if self.selectedNoteID != id { self.selectNote(id) }
                self.cancelTabStripHide()
            }
            item.onClose = { [weak self] in self?.closeTab(id) }
            item.onCloseOthers = { [weak self] in self?.closeOtherTabs(keeping: id) }
            item.onOpenInNewWindow = { [weak self] in self?.onOpenNoteInNewWindow?(id) }
            tabRow.addSubview(item)
            tabItems.append(item)
        }
        layoutTabItems()
        scrollActiveTabIntoView(animated: animated)
        if tabState.ids.isEmpty && isTabStripRevealed {
            setTabStripRevealed(false, animated: animated)
        }
    }

    private func scrollActiveTabIntoView(animated: Bool) {
        guard let index = tabState.activeIndex, tabItems.indices.contains(index) else { return }
        let clip = tabScroll.contentView.bounds
        let itemFrame = tabItems[index].frame
        guard itemFrame.width > 0 else { return }
        var x = itemFrame.midX - clip.width / 2
        x = max(0, min(x, max(0, tabRow.frame.width - clip.width)))
        guard abs(x - clip.minX) > 1 else { return }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                context.allowsImplicitAnimation = true
                tabScroll.contentView.animator().setBoundsOrigin(NSPoint(x: x, y: 0))
            }
        } else {
            tabScroll.contentView.scroll(to: NSPoint(x: x, y: 0))
            tabScroll.reflectScrolledClipView(tabScroll.contentView)
        }
    }

    private func refreshTabs() {
        for item in tabItems {
            guard let note = notes.first(where: { $0.id == item.noteID }) else { continue }
            item.title = note.title
            item.dotColor = note.noteColor == .none ? nil : note.noteColor.nsColor
            item.isActive = note.id == selectedNoteID
        }
        layoutTabItems()
    }

    // MARK: - Tab shelf show / hide

    /// The top band of the note area that, when the pointer reaches it, slides
    /// the shelf down. It ends just above the title band so aiming for the
    /// title never trips the shelf by accident.
    private var tabHotZone: NSRect {
        let top: CGFloat = (showsToolbar ? 68 : 12) + (isTabStripRevealed ? tabStripInset : 0)
        return NSRect(x: detailX, y: top, width: detailWidth, height: 18)
    }

    private func tabPointerMoved(to point: NSPoint) {
        let overShelf = isTabStripRevealed && tabShelf.frame.insetBy(dx: -6, dy: -6).contains(point)
        if tabHotZone.contains(point) || overShelf {
            cancelTabStripHide()
            tabStripShowWorkItem?.cancel()
            if !isTabStripRevealed {
                // A short delay so a fast pass over the top edge does not fire
                // the shelf every time.
                let work = DispatchWorkItem { [weak self] in
                    self?.tabStripShowWorkItem = nil
                    self?.setTabStripRevealed(true, animated: true)
                }
                tabStripShowWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
            }
        } else if isTabStripRevealed {
            scheduleTabStripHide(after: 0.45)
        }
    }

    private func scheduleTabStripHide(after delay: TimeInterval) {
        tabStripHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.tabStripHideWorkItem = nil
            if self?.isTabStripRevealed == true { self?.setTabStripRevealed(false, animated: true) }
        }
        tabStripHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelTabStripHide() {
        tabStripHideWorkItem?.cancel()
        tabStripHideWorkItem = nil
    }

    private func setTabStripRevealed(_ revealed: Bool, animated: Bool) {
        guard revealed != isTabStripRevealed else { return }
        isTabStripRevealed = revealed
        cancelTabStripHide()
        tabStripShowWorkItem?.cancel()
        tabStripShowWorkItem = nil
        if !revealed {
            tabScroll.contentView.scroll(to: .zero)
            tabScroll.reflectScrolledClipView(tabScroll.contentView)
        }
        guard animated else {
            tabShelf.alphaValue = revealed ? 1 : 0
            needsLayout = true
            layoutSubtreeIfNeeded()
            return
        }
        if revealed { tabShelf.alphaValue = 0 }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = revealed ? 0.26 : 0.2
            context.timingFunction = revealed
                ? CAMediaTimingFunction(controlPoints: 0.16, 0.9, 0.3, 1.0)
                : CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.7, 0.5)
            context.allowsImplicitAnimation = true
            tabShelf.animator().alphaValue = revealed ? 1 : 0
            needsLayout = true
            layoutSubtreeIfNeeded()
        } completionHandler: { [weak self] in
            guard let self, !self.isTabStripRevealed else { return }
            self.tabShelf.alphaValue = 0
        }
    }

    /// Reveals the shelf for a moment so keyboard tab actions are visible even
    /// when the pointer is not near the top edge.
    private func peekTabStrip() {
        if !isTabStripRevealed { setTabStripRevealed(true, animated: true) }
        scheduleTabStripHide(after: 1.5)
    }

    // MARK: - Tab actions

    @objc private func newTabFromShelf() {
        presentNoteChooser()
        cancelTabStripHide()
    }

    /// Opens the note-chooser sheet: all notes, or a fresh one. The shelf is a
    /// switcher, so picking a note here behaves like picking it in the sidebar.
    private func presentNoteChooser() {
        guard noteChooser == nil, let window else { return }
        let chooser = NoteChooserController(notes: notes,
                                           currentID: selectedNoteID,
                                           theme: theme,
                                           allowsNewNote: !isLibraryLocked)
        chooser.onOpen = { [weak self] id in
            guard let self else { return }
            self.noteChooser = nil
            self.selectNote(id)
            self.peekTabStrip()
        }
        chooser.onCreateNew = { [weak self] in
            guard let self else { return }
            self.noteChooser = nil
            self.newTab()
        }
        chooser.onCancel = { [weak self] in
            self?.noteChooser = nil
        }
        noteChooser = chooser
        chooser.beginSheet(on: window)
    }

    /// Debug seam: present the chooser sheet without a click, so a headless run
    /// can prove it attaches and lays out.
    func debugPresentNoteChooser() {
        presentNoteChooser()
    }

    var debugChooserSummary: String {
        guard let noteChooser else { return "chooser=none" }
        return noteChooser.isPresented ? "chooser=presented" : "chooser=idle"
    }

    /// Debug seam: build the chooser and render it offscreen, without a parent
    /// window, so the locked-screen snapshot can see the sheet.
    func debugSnapshotNoteChooser(to path: String) {
        let chooser = NoteChooserController(notes: notes,
                                            currentID: selectedNoteID,
                                            theme: theme,
                                            allowsNewNote: !isLibraryLocked)
        if chooser.renderSnapshot(to: path) {
            NSLog("chooser snapshot: wrote %@", path)
        } else {
            NSLog("chooser snapshot: failed")
        }
    }

    /// ⌘T / the "+" button: a fresh note in its own tab, the way a browser's
    /// new-tab button behaves.
    func newTab() {
        guard !isLibraryLocked else { NSSound.beep(); return }
        isOpeningInNewTab = true
        createNote()
        isOpeningInNewTab = false
        peekTabStrip()
    }

    private func closeTab(_ id: UUID) {
        let next = tabState.close(id)
        persistOpenTabs()
        if selectedNoteID == id {
            if let next {
                selectNote(next)
            } else {
                selectedNoteID = nil
                tabState.select(id: nil)
                notesTable.deselectAll(nil)
                showEmptyEditor()
            }
        }
        rebuildTabStrip(animated: true)
        cancelTabStripHide()
    }

    func closeActiveTab() {
        guard let id = selectedNoteID, tabState.contains(id) else { NSSound.beep(); return }
        closeTab(id)
        peekTabStrip()
    }

    private func closeOtherTabs(keeping id: UUID) {
        tabState.closeOthers(keeping: id)
        persistOpenTabs()
        if selectedNoteID != id { selectNote(id) }
        rebuildTabStrip(animated: true)
        cancelTabStripHide()
    }

    func reopenClosedTab() {
        guard let id = tabState.reopenLastClosed(where: { id in
            notes.contains { $0.id == id && !$0.isTrashed }
        }) else { NSSound.beep(); return }
        persistOpenTabs()
        selectNote(id)
        peekTabStrip()
    }

    func selectNextTab() {
        guard tabState.count > 1, let id = tabState.nextID() else { NSSound.beep(); return }
        selectNote(id)
        peekTabStrip()
    }

    func selectPreviousTab() {
        guard tabState.count > 1, let id = tabState.previousID() else { NSSound.beep(); return }
        selectNote(id)
        peekTabStrip()
    }

    var hasMultipleTabs: Bool { tabState.count > 1 }
    var canCloseTab: Bool { selectedNoteID != nil && tabState.contains(selectedNoteID!) }
    var canReopenTab: Bool { !tabState.closed.isEmpty }

    private func persistOpenTabs() {
        UserDefaults.standard.set(tabState.ids.map(\.uuidString), forKey: Self.openTabsDefaultsKey)
    }

    private func restoreOpenTabs() {
        let stored = UserDefaults.standard.stringArray(forKey: Self.openTabsDefaultsKey) ?? []
        let valid = Set(notes.filter { !$0.isTrashed }.map(\.id))
        let ids = stored.compactMap(UUID.init(uuidString:)).filter { valid.contains($0) }
        tabState = NoteTabs(ids: ids, activeID: nil)
        rebuildTabStrip(animated: false)
    }

    /// Forgets the tabs for notes that were trashed or purged, and re-points
    /// the active tab at a surviving one.
    private func forgetTabs(_ removed: Set<UUID>) {
        let before = tabState.ids
        tabState.prune { id in !removed.contains(id) && notes.contains { $0.id == id && !$0.isTrashed } }
        guard tabState.ids != before else { return }
        persistOpenTabs()
    }

    // MARK: - Pointer tracking for the shelf

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // The shelf is driven by mouse-moved events, not just entered/exited.
        window?.acceptsMouseMovedEvents = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tabTrackingArea { removeTrackingArea(tabTrackingArea) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tabTrackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        tabPointerMoved(to: convert(event.locationInWindow, from: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        tabPointerMoved(to: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        if isTabStripRevealed { scheduleTabStripHide(after: 0.2) }
    }

    /// Debug seam: open several real tabs without driving the UI, for a
    /// locked-screen snapshot of the revealed shelf.
    /// Debug seam: open a text note and insert a real table for a snapshot.
    func debugInsertTableForTesting() {
        if selectedNote == nil || selectedNote?.isCanvas == true || selectedNote?.isDrawing == true {
            createTextNote(titled: "Table Test")
        }
        insertTable(columns: NoteTable.defaultColumns, rows: NoteTable.defaultRows)
        let hasTable = editor.textStorage.map { NoteTable.containsTable(in: $0) } ?? false
        NSLog("table: note=%@ chars=%d rich=%d live=%d",
              selectedNote?.title ?? "-", selectedNote?.body.count ?? 0,
              selectedNote?.richBody?.count ?? 0, hasTable ? 1 : 0)
    }

    /// Debug seam: reopen the first note that carries an archived table, so a
    /// second launch proves the grid survives a store reload.
    func debugReloadTableForTesting() {
        guard let note = notes.first(where: { $0.richBody != nil }) else {
            NSLog("table reload: none")
            return
        }
        revealForTesting(note)
        let hasTable = editor.textStorage.map { NoteTable.containsTable(in: $0) } ?? false
        NSLog("table reload: note=%@ rich=%d grid=%d",
              note.title, note.richBody?.count ?? 0, hasTable ? 1 : 0)
    }

    func debugOpenTabs(count: Int) {
        let candidates = notes.filter { !$0.isTrashed && !$0.isLocked }
        guard let first = candidates.first else { return }
        selectNote(first.id)
        for note in candidates.dropFirst().prefix(max(0, count - 1)) {
            isOpeningInNewTab = true
            selectNote(note.id)
            isOpeningInNewTab = false
        }
    }

    /// Debug seam: run the same pointer path a hover over the top edge would.
    func debugSimulateTabHover() {
        setTabStripRevealed(true, animated: false)
    }

    var debugTabSummary: String {
        "tabs=\(tabState.ids.count) active=\(tabState.activeID?.uuidString.prefix(8) ?? "none") revealed=\(isTabStripRevealed)"
    }

    private func layoutStatusNotice() {
        guard !statusNotice.isHidden else { return }
        let top: CGFloat = (showsToolbar ? 68 : 12) + tabStripInset
        let frame = NSRect(x: detailX, y: top + 8, width: detailWidth, height: 100)
        statusNotice.frame = frame
        needsLayout = true
    }

    private func showStatus(_ kind: StatusKind,
                            text: String,
                            primaryTitle: String?,
                            primary: (() -> Void)?,
                            secondaryTitle: String?,
                            secondary: (() -> Void)?) {
        guard !isLibraryLocked else { return }
        statusKind = kind
        statusPrimary = primary
        statusSecondary = secondary
        statusNoticeLabel.stringValue = text
        statusPrimaryButton.title = primaryTitle ?? ""
        statusPrimaryButton.isHidden = primaryTitle == nil
        statusSecondaryButton.title = secondaryTitle ?? ""
        statusSecondaryButton.isHidden = secondaryTitle == nil
        statusNotice.isHidden = false
        raiseOverlaySurfaces()
        layoutStatusNotice()
        needsLayout = true
    }

    private func hideStatus() {
        statusKind = .none
        statusPrimary = nil
        statusSecondary = nil
        statusNotice.isHidden = true

        for view in [statusNoticeLabel, statusPrimaryButton, statusSecondaryButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            statusNoticeLabel.topAnchor.constraint(equalTo: statusNotice.topAnchor, constant: 14),
            statusNoticeLabel.leadingAnchor.constraint(equalTo: statusNotice.leadingAnchor, constant: 18),
            statusNoticeLabel.trailingAnchor.constraint(equalTo: statusNotice.trailingAnchor, constant: -18),
            statusNoticeLabel.heightAnchor.constraint(lessThanOrEqualToConstant: 48),

            statusPrimaryButton.topAnchor.constraint(equalTo: statusNoticeLabel.bottomAnchor, constant: 10),
            statusPrimaryButton.leadingAnchor.constraint(equalTo: statusNotice.leadingAnchor, constant: 18),
            statusPrimaryButton.widthAnchor.constraint(equalToConstant: 132),
            statusPrimaryButton.heightAnchor.constraint(equalToConstant: 24),

            statusSecondaryButton.topAnchor.constraint(equalTo: statusPrimaryButton.topAnchor),
            statusSecondaryButton.leadingAnchor.constraint(equalTo: statusPrimaryButton.trailingAnchor, constant: 8),
            statusSecondaryButton.widthAnchor.constraint(equalToConstant: 132),
            statusSecondaryButton.heightAnchor.constraint(equalToConstant: 24),
            statusSecondaryButton.bottomAnchor.constraint(lessThanOrEqualTo: statusNotice.bottomAnchor, constant: -14)
        ])
    }

    @objc private func statusPrimaryTapped() {
        let action = statusPrimary
        hideStatus()
        action?()
    }

    @objc private func statusSecondaryTapped() {
        let action = statusSecondary
        hideStatus()
        action?()
    }

    /// Shows the small "Saved" confirmation for a moment after ⌘S.
    private func flashSaved() {
        savedPillWorkItem?.cancel()
        savedPill.isHidden = false
        raiseOverlaySurfaces()
        savedPill.alphaValue = 1
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.7, 0.5)
                self.savedPill.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                // The animation callback is not main-actor annotated.
                DispatchQueue.main.async { self?.savedPill.isHidden = true }
            }
        }
        savedPillWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func layoutHUD() {
        let hudWidth: CGFloat = 200
        let hudHeight: CGFloat = 48
        // Position relative to canvas area (detailFrame), not window bounds
        let canvasFrame = detailFrame
        zoomHUD.frame = NSRect(x: canvasFrame.maxX - hudWidth - 12, 
                                y: canvasFrame.maxY - hudHeight - 12, 
                                width: hudWidth, height: hudHeight)
        zoomHUDContent.frame = zoomHUD.bounds
        let side: CGFloat = 42
        zoomOutButton.frame = NSRect(x: 4, y: 3, width: side, height: side)
        zoomInButton.frame = NSRect(x: zoomHUD.bounds.width - side - 4, y: 3, width: side, height: side)
        zoomLabel.frame = NSRect(x: side + 4, y: 3, width: zoomHUD.bounds.width - side * 2 - 8, height: side)
    }

    /// Pseudo folders that are not stored in `folders` and cannot be renamed,
    /// deleted, or used as a subfolder parent.
    private static let reservedFolders: Set<String> = ["Notes", "Quick Notes", "All iCloud", "Canvas", "Drawings", "Trash"]

    /// Sidebar/toolbar label for a folder path: the last component, not the
    /// whole "LUOA/Science" path.
    private func folderDisplayName(_ path: String) -> String {
        guard let last = path.components(separatedBy: "/").last, !last.isEmpty else { return path }
        return last
    }

    /// True for a folder the user owns: a stored folder that isn't a pseudo row.
    private func isUserFolder(_ path: String) -> Bool {
        !Self.reservedFolders.contains(path) && folders.contains(path)
    }

    /// True when notes can live directly in this selection ("Notes" included).
    private func canHoldNotes(_ path: String) -> Bool {
        !["Quick Notes", "All iCloud", "Canvas", "Drawings"].contains(path)
    }

    private func folderIsSelectedOrNested(_ folder: String, in path: String) -> Bool {
        folder == path || folder.hasPrefix(path + "/")
    }

    private func rebuildFolderRows() {
        for row in sidebarRows {
            row.removeFromSuperview()
        }
        folderRows.removeAll()
        folderPaths.removeAll()
        tagRows.removeAll()
        sidebarRows.removeAll()
        addFolderRow("Quick Notes", symbol: "bolt.fill", count: nil, folder: "Quick Notes")
        addFolderRow("Trash", symbol: "trash", count: nil, folder: "Trash")
        addFolderRow("All iCloud", symbol: "folder", count: nil, folder: "All iCloud")
        addFolderRow("Notes", symbol: "folder", count: nil, folder: "Notes")

        // Full paths, so ancestors sort ahead of their children and a child
        // whose parent is missing still shows up (indented, not hidden).
        let otherFolders = folders
            .filter { !Self.reservedFolders.contains($0) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        for folder in otherFolders {
            let depth = min(4, max(0, folder.components(separatedBy: "/").count - 1))
            addFolderRow(folderDisplayName(folder), symbol: "folder", count: nil, folder: folder, indent: CGFloat(depth) * 12)
        }
        addFolderRow("Canvas", symbol: "scribble.variable", count: nil, folder: "Canvas")
        addFolderRow("Drawings", symbol: "scribble", count: nil, folder: "Drawings")

        // Tags last: the top twelve by use, so the sidebar stays scannable.
        let tagCounts = NoteTags.counts(in: notes)
        if !tagCounts.isEmpty {
            addTagSectionHeader()
            for entry in tagCounts.prefix(12) {
                addTagRow(entry.tag, count: entry.count)
            }
        }
        // Saved searches last: they are the member's own shortcuts, so they
        // never push a folder or tag out of the top of the sidebar.
        if !savedSearches.isEmpty {
            addSavedSearchSectionHeader()
            for search in savedSearches {
                addSavedSearchRow(search)
            }
        }
        layoutFolderRows()
        updateTrashCount()
    }

    /// Positions every folder row from the sidebar's current width. Frame-based
    /// on purpose: Auto Layout here fought `NSGlassEffectView`'s internal
    /// content constraints and flooded the console.
    private func layoutFolderRows() {
        let width = max(0, folderStack.bounds.width - 20)
        var y: CGFloat = 10
        for row in sidebarRows {
            row.frame = NSRect(x: 10, y: y, width: width, height: 36)
            y += 40
        }
    }

    private func addFolderRow(_ title: String, symbol: String, count: Int?, folder: String, indent: CGFloat = 0) {
        // A saved search dims the folder selection rather than clearing it, so
        // the member can see both where they were and what is filtering now.
        let isSelected = activeSavedSearchID == nil && folder == selectedFolder
        let effectiveTheme = theme

        // Create glass surface for the folder row
        let glass = GlassSurfaceView.control(cornerRadius: 12)
        glass.style = .clear
        glass.tintColor = isSelected ? effectiveTheme.selectionHighlight : nil
        glass.frame = NSRect(x: 10, y: CGFloat(sidebarRows.count) * 40 + 10, width: 212, height: 36)
        folderStack.addSubview(glass)
        folderRows.append(glass)
        folderPaths.append(folder)
        sidebarRows.append(glass)

        let button = NSButton(title: title, target: self, action: #selector(folderSelected(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(folder)
        button.isBordered = false
        button.alignment = .left
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        button.imagePosition = .imageLeading
        button.contentTintColor = isSelected ? effectiveTheme.accentColor : effectiveTheme.textPrimary
        button.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .foregroundColor: isSelected ? effectiveTheme.accentColor : effectiveTheme.textPrimary,
                .font: NSFont.systemFont(ofSize: 13, weight: isSelected ? .semibold : .regular)
            ]
        )
        // The content view insets the button by frame; no constraints.
        let row = FolderRowContentView(button: button, leadingInset: 12 + indent)
        glass.contentView = row
    }

    /// A quiet label between the folder rows and the tag rows.
    private func addTagSectionHeader() {
        let label = NSTextField(labelWithString: "TAGS")
        label.font = .systemFont(ofSize: 10, weight: .semibold)
        label.textColor = theme.textSecondary
        label.isBordered = false
        label.drawsBackground = false
        label.frame = NSRect(x: 22, y: CGFloat(sidebarRows.count) * 40 + 22, width: 190, height: 14)
        label.setAccessibilityLabel("Tags")
        folderStack.addSubview(label)
        sidebarRows.append(label)
    }

    /// A tag is not a folder: it selects the same tag across every folder, so
    /// the row is never a drop target and never carries a folder path.
    private func addTagRow(_ tag: String, count: Int) {
        let isSelected = tag == activeTag
        let effectiveTheme = theme

        let glass = GlassSurfaceView.control(cornerRadius: 12)
        glass.style = .clear
        glass.tintColor = isSelected ? effectiveTheme.selectionHighlight : nil
        glass.frame = NSRect(x: 10, y: CGFloat(sidebarRows.count) * 40 + 10, width: 212, height: 36)
        folderStack.addSubview(glass)
        tagRows.append(glass)
        sidebarRows.append(glass)

        let title = "#\(tag)"
        let button = NSButton(title: title, target: self, action: #selector(tagSelected(_:)))
        button.identifier = NSUserInterfaceItemIdentifier("tag:\(tag)")
        button.isBordered = false
        button.alignment = .left
        button.image = NSImage(systemSymbolName: "number", accessibilityDescription: "Tag")
        button.imagePosition = .imageLeading
        button.contentTintColor = isSelected ? effectiveTheme.accentColor : effectiveTheme.textPrimary
        button.attributedTitle = NSAttributedString(
            string: count > 1 ? "\(title)  \(count)" : title,
            attributes: [
                .foregroundColor: isSelected ? effectiveTheme.accentColor : effectiveTheme.textPrimary,
                .font: NSFont.systemFont(ofSize: 13, weight: isSelected ? .semibold : .regular)
            ]
        )
        button.setAccessibilityLabel("Tag \(tag), \(count) note\(count == 1 ? "" : "s")")
        glass.contentView = FolderRowContentView(button: button, leadingInset: 12)
    }

    @objc private func tagSelected(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, raw.hasPrefix("tag:") else { return }
        activeTag = String(raw.dropFirst(4))
        activeSavedSearchID = nil
        folderHeader.stringValue = "#\(activeTag ?? "")"
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
    }

    // MARK: - Saved searches

    /// A quiet label between the tag rows and the saved searches.
    private func addSavedSearchSectionHeader() {
        let label = NSTextField(labelWithString: "SEARCHES")
        label.font = .systemFont(ofSize: 10, weight: .semibold)
        label.textColor = theme.textSecondary
        label.isBordered = false
        label.drawsBackground = false
        label.frame = NSRect(x: 22, y: CGFloat(sidebarRows.count) * 40 + 22, width: 190, height: 14)
        label.setAccessibilityLabel("Saved searches")
        folderStack.addSubview(label)
        sidebarRows.append(label)
    }

    /// One saved search is a folder row with a magnifier icon and a right-click
    /// menu that renames or removes it. Clicking runs the query in place.
    private func addSavedSearchRow(_ search: SavedSearch) {
        let isSelected = search.id == activeSavedSearchID
        let effectiveTheme = theme
        let glass = GlassSurfaceView.control(cornerRadius: 12)
        glass.style = .clear
        glass.isInteractive = true
        glass.tintColor = isSelected ? effectiveTheme.selectionHighlight : nil
        glass.frame = NSRect(x: 10, y: CGFloat(sidebarRows.count) * 40 + 10, width: 212, height: 36)
        folderStack.addSubview(glass)
        sidebarRows.append(glass)

        let button = NSButton(title: search.name, target: self, action: #selector(savedSearchSelected(_:)))
        button.identifier = NSUserInterfaceItemIdentifier("search:\(search.id.uuidString)")
        button.isBordered = false
        button.alignment = .left
        button.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: search.name)
        button.imagePosition = .imageLeading
        button.contentTintColor = isSelected ? effectiveTheme.accentColor : effectiveTheme.textPrimary
        button.attributedTitle = NSAttributedString(
            string: "\(search.name)  \(search.shortQuery)",
            attributes: [
                .foregroundColor: isSelected ? effectiveTheme.accentColor : effectiveTheme.textPrimary,
                .font: NSFont.systemFont(ofSize: 11, weight: isSelected ? .semibold : .regular)
            ])
        button.setAccessibilityLabel("Saved search: \(search.name)")
        button.setAccessibilityHelp("Runs \(search.query). Right-click to rename or remove.")
        button.menu = savedSearchMenu(for: search)
        let row = FolderRowContentView(button: button, leadingInset: 12)
        glass.contentView = row
    }

    private func savedSearchMenu(for search: SavedSearch) -> NSMenu {
        let menu = NSMenu()
        let rename = NSMenuItem(title: "Rename…", action: #selector(renameSavedSearch(_:)), keyEquivalent: "")
        rename.target = self
        rename.representedObject = search.id.uuidString
        menu.addItem(rename)
        let remove = NSMenuItem(title: "Remove", action: #selector(removeSavedSearch(_:)), keyEquivalent: "")
        remove.target = self
        remove.representedObject = search.id.uuidString
        menu.addItem(remove)
        return menu
    }

    /// Right-click the search field to save the current query or manage the
    /// ones already saved. The menu is rebuilt every time it opens, so its
    /// enabled state and its Manage item follow the live query and list.
    private let searchMenu = NSMenu()

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === searchMenu else { return }
        menu.removeAllItems()
        let save = NSMenuItem(title: "Save Current Search…", action: #selector(saveCurrentSearch), keyEquivalent: "")
        save.target = self
        save.isEnabled = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        menu.addItem(save)
        if !savedSearches.isEmpty {
            menu.addItem(.separator())
            let manage = NSMenuItem(title: "Manage Saved Searches…", action: #selector(manageSavedSearches), keyEquivalent: "")
            manage.target = self
            menu.addItem(manage)
        }
    }

    @objc private func saveCurrentSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "Save Current Search"
        alert.informativeText = "Give this search a name. It will appear as a row in the sidebar."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.placeholderString = trimmed
        alert.accessoryView = input
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = name.isEmpty ? trimmed : name
        // Replacing a search with the same name keeps one row per query.
        savedSearches = savedSearches.filter { $0.name != finalName }
        savedSearches.append(SavedSearch(name: finalName, query: trimmed))
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
    }

    @objc private func manageSavedSearches() {
        // One sheet per pass: a Remove closes the sheet and opens a fresh one, so
        // the list on screen can never disagree with the stored list.
        while true {
            guard !savedSearches.isEmpty else { return }
            didRemoveInManageSheet = false
            let alert = NSAlert()
            alert.messageText = "Saved Searches"
            alert.informativeText = "\(savedSearches.count) saved search\(savedSearches.count == 1 ? "" : "es"). Click a row's Remove button, or right-click a row in the sidebar."
            alert.addButton(withTitle: "Done")
            let stack = FlippedStackView(frame: NSRect(x: 0, y: 0, width: 300, height: 0))
            var y: CGFloat = 0
            for search in savedSearches {
                let row = NSView(frame: NSRect(x: 0, y: y, width: 300, height: 32))
                let label = NSTextField(labelWithString: "\(search.name)  —  \(search.query)")
                label.font = .systemFont(ofSize: 11)
                label.textColor = .labelColor
                label.lineBreakMode = .byTruncatingTail
                label.frame = NSRect(x: 8, y: 4, width: 216, height: 24)
                row.addSubview(label)
                let remove = NSButton(title: "Remove", target: self, action: #selector(removeSavedSearchFromSheet(_:)))
                remove.bezelStyle = .rounded
                remove.controlSize = .small
                remove.frame = NSRect(x: 230, y: 3, width: 62, height: 26)
                remove.identifier = NSUserInterfaceItemIdentifier("sheet:\(search.id.uuidString)")
                remove.setAccessibilityLabel("Remove saved search \(search.name)")
                row.addSubview(remove)
                stack.addSubview(row)
                y += 32
            }
            stack.frame = NSRect(x: 0, y: 0, width: 300, height: y)
            alert.accessoryView = stack
            alert.runModal()
            if !didRemoveInManageSheet { return }
        }
    }

    @objc private func removeSavedSearchFromSheet(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, raw.hasPrefix("sheet:") else { return }
        guard let id = UUID(uuidString: String(raw.dropFirst(6))) else { return }
        savedSearches.removeAll { $0.id == id }
        if activeSavedSearchID == id { activeSavedSearchID = nil }
        didRemoveInManageSheet = true
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
        NSApplication.shared.stopModal()
    }

    @objc private func renameSavedSearch(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw) else { return }
        guard let index = savedSearches.firstIndex(where: { $0.id == id }) else { return }
        let alert = NSAlert()
        alert.messageText = "Rename Saved Search"
        alert.informativeText = "Give this search a new name."
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.stringValue = savedSearches[index].name
        alert.accessoryView = input
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        savedSearches[index].name = name
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
    }

    @objc private func removeSavedSearch(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw) else { return }
        savedSearches.removeAll { $0.id == id }
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
    }

    @objc private func savedSearchSelected(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, raw.hasPrefix("search:") else { return }
        guard let id = UUID(uuidString: String(raw.dropFirst(7))) else { return }
        guard let search = savedSearches.first(where: { $0.id == id }) else { return }
        activeTag = nil
        // The folder selection is left alone: a saved search reads the whole
        // library, and it must not rewrite the folder the member reopens with.
        activeSavedSearchID = id
        query = search.query
        searchField.stringValue = search.query
        folderHeader.stringValue = search.name
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
    }

    @objc private func folderSelected(_ sender: NSButton) {
        guard let folder = sender.identifier?.rawValue else { return }
        activeTag = nil
        activeSavedSearchID = nil
        selectedFolder = folder
        folderHeader.stringValue = folderDisplayName(folder)
        rebuildFolderRows()
        notesTable.reloadData()
        layoutToolbar()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
    }


    @objc private func newFolder() {
        let alert = NSAlert()
        alert.messageText = "New Folder"
        alert.informativeText = "Choose a name for this folder."
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.placeholderString = "Folder name"
        alert.accessoryView = input
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/"), !Self.reservedFolders.contains(name),
              !folders.contains(name) else { return }
        folders.append(name)
        selectedFolder = name
        folderHeader.stringValue = folderDisplayName(name)
        rebuildFolderRows()
        notesTable.reloadData()
        showEmptyEditor()
    }

    /// Creates `selectedFolder/Name` inside the folder currently selected.
    @objc private func newSubfolder() {
        let parent = selectedFolder
        guard canHoldNotes(parent) else { return }
        promptForFolderName(initial: "", title: "New Subfolder") { [weak self] name in
            guard let self, let name, !name.isEmpty else { return }
            guard !name.contains("/") else { NSSound.beep(); return }
            let path = "\(parent)/\(name)"
            guard !self.folders.contains(path) else { NSSound.beep(); return }
            self.folders.append(path)
            self.selectedFolder = path
            self.folderHeader.stringValue = self.folderDisplayName(path)
            self.rebuildFolderRows()
            self.notesTable.reloadData()
            self.showEmptyEditor()
        }
    }

    @objc private func openFolderActions() {
        let menu = NSMenu()
        // Explicit enablement below, so AppKit does not re-enable items with a
        // valid target/action when the menu opens.
        menu.autoenablesItems = false
        let subfolder = NSMenuItem(title: "New Subfolder…", action: #selector(newSubfolder), keyEquivalent: "")
        subfolder.target = self
        subfolder.image = popupSymbol("folder.badge.plus")
        subfolder.isEnabled = canHoldNotes(selectedFolder)
        menu.addItem(subfolder)
        let rename = NSMenuItem(title: "Rename Folder…", action: #selector(renameSelectedFolder), keyEquivalent: "")
        rename.target = self
        rename.image = popupSymbol("pencil")
        rename.isEnabled = folders.contains(selectedFolder)
        menu.addItem(rename)
        let remove = NSMenuItem(title: "Delete Folder", action: #selector(deleteSelectedFolder), keyEquivalent: "")
        remove.target = self
        remove.image = popupSymbol("trash")
        remove.isEnabled = isUserFolder(selectedFolder)
        remove.tag = StyledPopupMenu.destructiveTag
        menu.addItem(remove)
        popUpMenu(menu, below: folderActionsButton)
    }

    @objc private func renameSelectedFolder() {
        let old = selectedFolder
        guard folders.contains(old) else { return }
        let parent = old.components(separatedBy: "/").dropLast().joined(separator: "/")
        promptForFolderName(initial: folderDisplayName(old)) { [weak self] name in
            guard let self, let name, !name.isEmpty else { return }
            guard !name.contains("/") else { NSSound.beep(); return }
            let new = parent.isEmpty ? name : "\(parent)/\(name)"
            guard new != old else { return }
            // A root folder named like a sidebar pseudo row would be shadowed
            // by it, so it is rejected up front.
            guard !(parent.isEmpty && Self.reservedFolders.contains(new)) else { NSSound.beep(); return }
            // Reject a name already taken by another folder, including one of
            // its descendants; a folder being renamed out of the way is fine.
            let collides = self.folders.contains { candidate in
                guard self.folderIsSelectedOrNested(candidate, in: new) else { return false }
                return !self.folderIsSelectedOrNested(candidate, in: old)
            }
            guard !collides else { NSSound.beep(); return }

            self.folders = self.folders.map { folder in
                if folder == old { return new }
                if folder.hasPrefix(old + "/") { return new + String(folder.dropFirst(old.count)) }
                return folder
            }
            self.notes = self.notes.map { note in
                var copy = note
                if note.folder == old {
                    copy.folder = new
                } else if note.folder.hasPrefix(old + "/") {
                    copy.folder = new + String(note.folder.dropFirst(old.count))
                }
                return copy
            }
            self.selectedFolder = new
            self.folderHeader.stringValue = self.folderDisplayName(new)
            self.rebuildFolderRows()
            self.notesTable.reloadData()
            self.reselectVisibleNote()
        }
    }

    @objc private func deleteSelectedFolder() {
        let removed = selectedFolder
        guard isUserFolder(removed) else { return }
        folders.removeAll { folderIsSelectedOrNested($0, in: removed) }
        notes = notes.map { note in
            var copy = note
            if folderIsSelectedOrNested(note.folder, in: removed) { copy.folder = "Notes" }
            return copy
        }
        selectedFolder = "Notes"
        folderHeader.stringValue = folderDisplayName(selectedFolder)
        rebuildFolderRows()
        notesTable.reloadData()
        reselectVisibleNote()
    }

    /// Keeps the current note selected when it is still visible, otherwise
    /// falls back to the first visible note or an empty editor.
    private func reselectVisibleNote() {
        let visible = visibleNotes
        if let selectedNoteID, visible.contains(where: { $0.id == selectedNoteID }) {
            selectNote(selectedNoteID)
        } else if let first = visible.first {
            selectNote(first.id)
        } else {
            showEmptyEditor()
        }
    }

    private func promptForFolderName(initial: String, title: String = "Rename Folder",
                                     completion: @escaping (String?) -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(string: initial)
        field.frame = NSRect(x: 0, y: 0, width: 240, height: 24)
        field.placeholderString = "Folder name"
        alert.accessoryView = field
        completion(alert.runModal() == .alertFirstButtonReturn ? field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) : nil)
    }

    /// Starting points that save retyping the same skeleton. A template is just
    /// a note with a title and body, so nothing new is stored.
    enum NoteTemplate: String, CaseIterable {
        case meeting
        case project
        case journal

        var title: String {
            switch self {
            case .meeting: return "Meeting"
            case .project: return "Project"
            case .journal: return "Journal"
            }
        }

        var templateTitle: String {
            switch self {
            case .meeting: return "Meeting — \(Date.now.formatted(date: .abbreviated, time: .omitted))"
            case .project: return "Project"
            case .journal: return "Journal — \(Date.now.formatted(date: .abbreviated, time: .omitted))"
            }
        }

        var body: String {
            switch self {
            // The editor is rich text, not a Markdown preview: `##` would show
            // up literally, so the skeleton uses plain capitalised headings.
            case .meeting:
                return """
                Date:
                Attendees:

                Agenda
                -

                Notes


                Decisions
                -

                Follow-ups
                -
                """
            case .project:
                return """
                Goal


                Next steps
                -
                -

                Links


                Notes
                """
            case .journal:
                return """
                Today


                Grateful for
                -

                Tomorrow
                -
                """
            }
        }
    }

    /// Menu entry point. `NoteTemplate` is a Swift enum, so it cannot be a
    /// selector parameter; the raw value travels in `representedObject`.
    @objc func createTemplateNote(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let template = NoteTemplate(rawValue: raw) else { return }
        createNote(from: template)
    }

    /// Creates and selects a note from a template, in the current folder.
    func createNote(from template: NoteTemplate) {
        prepareListForNewNote()
        var note = WorkspaceNote(title: template.templateTitle, body: template.body, folder: targetFolder)
        note.modified = Date()
        notes.insert(note, at: 0)
        rebuildFolderRows()
        notesTable.reloadData()
        selectNote(note.id)
        window?.makeFirstResponder(editor)
        save()
    }

    /// A brand-new note carries no tag and is not trashed, so it would vanish
    /// the moment it was created while a tag filter or a view folder was
    /// selected. Clear the filter and land in a folder that holds notes.
    private func prepareListForNewNote() {
        if activeTag != nil {
            activeTag = nil
            folderHeader.stringValue = folderDisplayName(selectedFolder)
        }
        if ["All iCloud", "Canvas", "Drawings", "Trash"].contains(selectedFolder) {
            selectedFolder = "Notes"
            folderHeader.stringValue = folderDisplayName(selectedFolder)
        }
    }

    @objc func newNote() {
        let menu = NSMenu()
        let normal = NSMenuItem(title: "New Note", action: #selector(createNormalNote), keyEquivalent: "")
        normal.target = self
        normal.image = popupSymbol("square.and.pencil")
        menu.addItem(normal)
        let canvas = NSMenuItem(title: "New Canvas Note", action: #selector(createCanvasNote), keyEquivalent: "")
        canvas.target = self
        canvas.image = popupSymbol("rectangle.3.group")
        menu.addItem(canvas)
        popUpMenu(menu, below: newNoteButton)
    }

    @objc private func createNormalNote() { createNote() }

    func createNote() {
        prepareListForNewNote()
        let note = WorkspaceNote(title: "New Note", body: "", folder: selectedFolder)
        notes.append(note)
        notesTable.reloadData()
        selectNote(note.id)
        window?.makeFirstResponder(editor)
    }

    @objc private func createCanvasNote() {
        prepareListForNewNote()
        rebuildFolderRows()
        let note = WorkspaceNote(title: "New Canvas", body: "", folder: selectedFolder, isCanvas: true)
        notes.append(note)
        notesTable.reloadData()
        selectNote(note.id)
    }

    /// The first build placed the feature cards on a diagonal that ran off the
    /// canvas. Re-lay those stored positions on the grid once, so a library that
    /// already holds the canvas is repaired instead of needing a delete.
    private func repairFeatureCanvasLayoutIfNeeded() {
        guard let index = notes.firstIndex(where: { $0.title == "Notesy Features" && $0.isCanvas }) else { return }
        var blocks = notes[index].canvasBlocks
        guard !blocks.isEmpty else { return }
        // The first build let the empty canvas create its own title card, so a
        // 19th block sits in front of the 18 real ones. Drop that placeholder.
        var changed = false
        if blocks.count == 19,
           blocks[0].text == "Notesy Features",
           blocks[0].body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blocks.removeFirst()
            changed = true
        }
        let colX: [CGFloat] = [60, 440]
        let startY: CGFloat = 60
        let cardW: CGFloat = 340
        let cardH: CGFloat = 145
        let rowGap: CGFloat = 24
        // Only touch a canvas that still looks like the broken seeding. Once it
        // is on the grid, moving a card yourself must survive the next launch.
        let looksBroken = blocks.count == 19 || blocks.contains { $0.position.x > 900 || $0.position.x < 0 || $0.position.y < 0 }
        guard changed || looksBroken else { return }
        for i in blocks.indices {
            let col = i % 2
            let row = i / 2
            let x = colX[col]
            let y = startY + CGFloat(row) * (cardH + rowGap)
            if abs(blocks[i].position.x - x) > 0.5 || abs(blocks[i].position.y - y) > 0.5 {
                blocks[i].position = CanvasPoint(x: x, y: y)
                changed = true
            }
            if abs(blocks[i].size.width - cardW) > 0.5 || abs(blocks[i].size.height - cardH) > 0.5 {
                blocks[i].size = CanvasSize(width: cardW, height: cardH)
                changed = true
            }
        }
        guard changed else { return }
        let id = notes[index].id
        notes[index].canvasBlocks = blocks
        canvasViews[id]?.canvasView.restore(blocks: blocks, connections: notes[index].connections)
    }

    /// The 18 cards of the feature canvas, on a two-column grid.
    private func featureBlocks() -> [NoteBlock] {
        // Two real columns, top to bottom. The earlier version also shifted X by
        // the row index, which laid the cards out as a diagonal staircase that
        // ran off the top-left of the canvas.
        let colX: [CGFloat] = [60, 440]
        let startY: CGFloat = 60
        let cardW: CGFloat = 340
        let cardH: CGFloat = 145
        let rowGap: CGFloat = 24

        let features: [(title: String, body: String)] = [
            ("🔐 Encrypted Library", "One file — your entire library is a single encrypted .nty container.\nDrag it between Macs, back it up, store it in iCloud or on disk."),
            ("⌨ Checklist Cards", "Type ☐ for an unchecked box, ☑ for checked. Click checkboxes inline.\nSupports markdown [ ] and [x] too."),
            ("🔗 Note Links", "Use [[Note title]] anywhere in a note to create a clickable link.\nClicking jumps to that note; a \"Linked from:\" band shows backlinks."),
            ("🏷️ Tags & Folders", "Organize with folders and #tags.\nFilter by tag in search, pin important notes to the top of any list."),
            ("🔍 Quick Switcher", "Press ⌘O to jump to any note instantly.\nFuzzy matching ranks exact titles highest, then prefix matches, substring hits, and character-order scores."),
            ("🎨 Drawing Notes", "Sketch freely with the Haptic Canvas — ink, eraser, shapes, colors.\nSave drawings as their own note type with full stroke data."),
            ("🖼️ Attachments", "Drop images onto the window or attach files from menus.\nAttachment chips render below text notes with Save As / Reveal options."),
            ("📋 Copy as Markdown / RTF", "Edit → Copy as Markdown or Rich Text exports the current note's content\nin whichever format you need for pasting elsewhere."),
            ("🗑️ Restore from Backup", "File → Restore Note from Backup lets you bring back any previous version.\nRestored copies are inserted as new notes — never overwriting what you have now."),
            ("📤 Encrypted Export", "Export a single note as an encrypted .nty fragment protected by password.\nShare sensitive notes without exposing the rest of your library."),
            ("📂 Move to Folder", "Right-click a note → Move to Folder to reorganize without dragging.\nSubfolders work — just type the path when creating a new folder."),
            ("🔒 Per-Note Lock", "Lock individual notes behind Touch ID or password via Edit → Lock Note.\nLocked notes show a lock card and refuse edits until unlocked."),
            ("📌 Spotlight Indexing", "CoreSpotlight indexes all your note text locally.\nSearch from macOS Spotlight and get instant results with notesy:// links."),
            ("⌃⌥ Global Hotkey", "⌃⌥N opens a fresh note from anywhere — even when Notesy isn't focused.\nUses Carbon hotkeys, no Accessibility permission needed."),
            ("☁️ Encrypted iCloud Sync", "Put your .nty inside iCloud Drive and edit from two Macs.\nThe library detects duplicate copies and offers a merge on next launch."),
            ("📅 Date Grouping", "The notes list groups by Today / Yesterday / Previous 7 Days automatically.\nGroup headers are lightweight separators you can click to reveal dates."),
            ("✅ Multi-Select Ops", "Shift-click or Cmd-click multiple notes, then bulk delete / duplicate / pin / move.\nAll operations share one save cycle for speed."),
            ("🎨 Color Labels", "Each note can carry a color dot — red, orange, yellow, green, blue, purple.\nShows on the left edge of list rows for quick visual scanning."),
        ]

        // Build the blocks before the canvas view exists. Letting an empty canvas
        // create itself first dropped a placeholder "Notesy Features" card on
        // top of the grid, which shifted every real card by one slot.
        var blocks: [NoteBlock] = []
        for (i, feature) in features.enumerated() {
            let col = i % 2
            let row = i / 2
            let x = colX[col]
            let y = startY + CGFloat(row) * (cardH + rowGap)
            blocks.append(NoteBlock(text: feature.title,
                                    body: feature.body,
                                    position: CanvasPoint(x: x, y: y),
                                    size: CanvasSize(width: cardW, height: cardH)))
        }
        return blocks
    }

    /// Creates a "Features" canvas that documents every capability as its own card.
    @objc func createFeatureCanvas() {
        // Reuse a live one, but ignore a copy sitting in the Trash — selecting it
        // did nothing visible, so the menu item looked broken.
        if let existing = notes.first(where: { $0.title == "Notesy Features" && !$0.isTrashed }) {
            selectNote(existing.id)
            return
        }
        prepareListForNewNote()
        rebuildFolderRows()
        var note = WorkspaceNote(title: "Notesy Features", body: "", folder: selectedFolder, isCanvas: true)
        note.canvasBlocks = featureBlocks()
        notes.append(note)
        notesTable.reloadData()
        selectNote(note.id)
    }


    @objc func newDrawing() {
        prepareListForNewNote()
        rebuildFolderRows()
        var note = WorkspaceNote(title: "New Drawing", body: "", folder: selectedFolder, isDrawing: true)
        note.drawingCanvasSize = CanvasSize(width: DrawingEditorView.defaultCanvasSize.width,
                                            height: DrawingEditorView.defaultCanvasSize.height)
        notes.append(note)
        notesTable.reloadData()
        selectNote(note.id)
        if let dv = drawingViews[note.id] { dv.focusCanvas() }
    }

    // MARK: - Screenshot hooks

    /// Selects the first drawing note so the ink surface can be captured.
    func openFirstDrawingForTesting() {
        NSLog("Notesy hook: drawings=%d", notes.filter { $0.isDrawing }.count)
        // Prefer a drawing that has ink: an empty one proves nothing about
        // whether the embedded stroke data survived.
        let drawingNotes = notes.filter { $0.isDrawing }
        guard let note = drawingNotes.first(where: { $0.drawingStrokeFile != nil }) ?? drawingNotes.first else { return }
        revealForTesting(note)
    }

    /// Selects a canvas note, for a snapshot of the canvas toolbar.
    func openFirstCanvasForTesting() {
        guard let note = notes.first(where: { $0.isCanvas && !$0.isTrashed }) else { return }
        revealForTesting(note)
    }

    /// Selects the first text note and opens its inline sketch.
    func openSketchForTesting() {
        guard let note = notes.first(where: { !$0.isCanvas && !$0.isDrawing }) else { return }
        sketchNoteID = note.id
        revealForTesting(note)
    }

    private func revealForTesting(_ note: WorkspaceNote) {
        NSLog("Notesy hook: revealing %@ (drawing=%d, folder=%@, notes=%d)", note.title, note.isDrawing ? 1 : 0, note.folder, notes.count)
        selectedFolder = note.folder
        folderHeader.stringValue = folderDisplayName(selectedFolder)
        rebuildFolderRows()
        notesTable.reloadData()
        selectNote(note.id)
    }

    /// Imports handwriting drawings from Apple Notes alongside any plain-text notes.
    @objc func importDrawings() {
        guard !isImportingNotes else { return }
        isImportingNotes = true
        showImportProgress()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var textNotes: [ImportedNote] = []
            var drawError: Error?
            do {
                textNotes = try AppleNotesImporter.importAll()
            } catch let e as AppleNotesImporterError {
                drawError = e
            } catch {
                drawError = error
            }
            var drawings: [AppleNotesDrawings.ImportedDrawing] = []
            if AppleNotesDrawings.isStoreReadable {
                do {
                    drawings = try AppleNotesDrawings.importAll()
                } catch {
                    if drawError == nil { drawError = error }
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isImportingNotes = false
                self.hideImportProgress { [weak self] in
                    guard let self else { return }
                    self.flushAllPendingDrawings()
                    self.mergeImportedNotes(textNotes)
                    if let err = drawError {
                        self.presentDrawingImportError(err)
                        return
                    }
                    if drawings.isEmpty {
                        self.presentDrawingImportResult(drawingsCount: 0, skipped: 0)
                        return
                    }
                    self.importDrawingDrafts(drawings)
                }
            }
        }
    }

    private func flushAllPendingDrawings() {
        if let id = pendingDrawingSave {
            saveDrawing(id: id)
            pendingDrawingSave = nil
            drawingSaveWorkItem = nil
        }
    }

    private func importDrawingDrafts(_ drawings: [AppleNotesDrawings.ImportedDrawing]) {
        var titles: [String: String] = [:]
        var folders: [String: [String]] = [:]
        for d in drawings {
            let t = d.noteTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { titles[d.noteID] = t }
            if !d.noteFolderPath.isEmpty { folders[d.noteID] = d.noteFolderPath }
        }
        var alreadyImported = Set(notes.compactMap { $0.sourceID })
        let existingDrawingIds = Set(notes.compactMap { $0.sourceID }.filter { $0.hasPrefix("apple-") })
        alreadyImported.formUnion(existingDrawingIds)

        do {
            let drafts = try DrawingNoteImport.makeDrafts(
                drawings: drawings,
                titles: titles,
                folders: folders,
                alreadyImported: alreadyImported
            )
            isBatchingSave = true
            var addedCount = 0
            var skippedCount = 0
            for draft in drafts {
                let path = draft.folderPath.joined(separator: "/")
                if draft.folderPath.count > 1 {
                    var prefix: [String] = []
                    for comp in draft.folderPath {
                        prefix.append(comp)
                        let p = prefix.joined(separator: "/")
                        if folders[p] == nil { folders[p] = [] }
                    }
                }
                let noteId = "apple-\(draft.sourceID)"
                if notes.first(where: { $0.sourceID == noteId }) != nil {
                    skippedCount += 1
                    continue
                }
                let note = WorkspaceNote(
                    title: draft.title,
                    body: "",
                    folder: path,
                    isDrawing: true,
                    sourceID: noteId,
                    drawingFile: draft.imageFile
                )
                notes.append(note)
                addedCount += 1
            }
            isBatchingSave = false
            save()
            rebuildFolderRows()
            notesTable.reloadData()
            presentDrawingImportResult(drawingsCount: addedCount, skipped: skippedCount)
        } catch {
            presentDrawingImportError(error)
        }
    }

    private func presentDrawingImportResult(drawingsCount: Int, skipped: Int) {
        var text = "Imported \(drawingsCount) drawing"
        if drawingsCount != 1 { text += "s" }
        if drawingsCount > 0 { text += "." }
        if skipped > 0 { text += " Skipped \(skipped) that were already imported." }
        let alert = NSAlert()
        alert.messageText = "Import Complete"
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        presentImportAlert(alert)
    }

    private func presentDrawingImportError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Import Failed"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        presentImportAlert(alert)
    }

    /// Single-drag-and-drop or menu-driven import of drawing image files.
    @objc func importDrawingFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .gif, .bmp]
        let ok = panel.runModal() == .OK
        guard ok, let rawUrls = (panel as AnyObject).value(forKey: "urls") as? [URL], !rawUrls.isEmpty else { return }
        addDrawingNotes(from: rawUrls)
    }

    /// Turns image files into drawing notes. Shared by the open panel and by
    /// files dropped on the window.
    func addDrawingNotes(from urls: [URL]) {
        var created: [WorkspaceNote] = []
        var failed: [URL] = []
        for url in urls {
            guard let img = NSImage(contentsOf: url) else {
                failed.append(url)
                continue
            }
            let name = "import-\(UUID().uuidString.lowercased()).png"
            guard let storedName = try? DrawingMedia.storePNG(image: img, name: name) else {
                failed.append(url)
                continue
            }
            let folderPath = (["All iCloud", "Canvas", "Drawings"].contains(selectedFolder)) ? "Notes" : selectedFolder
            let note = WorkspaceNote(title: url.deletingPathExtension().lastPathComponent,
                                     body: "", folder: folderPath,
                                     isDrawing: true, drawingFile: storedName)
            notes.append(note)
            created.append(note)
        }
        if !failed.isEmpty {
            let names = failed.map { $0.lastPathComponent }.joined(separator: ", ")
            let alert = NSAlert()
            alert.messageText = "Some files could not be imported"
            alert.informativeText = "The following files were not recognized as images: \(names)"
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
        if !created.isEmpty {
            notesTable.reloadData()
            selectNote(created[0].id)
        }
    }

    @objc private func showSearchMenu() {
        searchMenu.delegate = self
        searchMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: -6), in: searchIconButton)
    }

    @objc private func searchChanged() {
        query = searchField.stringValue
        // Typing a different query leaves the saved search behind: keeping its
        // whole-library scope would be a lie about what was just typed.
        if let active = activeSavedSearchID,
           savedSearches.first(where: { $0.id == active })?.query != query {
            activeSavedSearchID = nil
            folderHeader.stringValue = folderDisplayName(selectedFolder)
            rebuildFolderRows()
        }
        notesTable.reloadData()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
    }

    // MARK: - Attachments

    /// Rebuilds the chip row for the selected note. A chip opens its file;
    /// right-click offers Save As, Reveal and Remove.
    private func rebuildAttachmentStrip() {
        for chip in attachmentChips { chip.removeFromSuperview() }
        attachmentChips.removeAll()
        guard let note = selectedNote, !note.attachments.isEmpty else {
            attachmentStrip.isHidden = true
            needsLayout = true
            return
        }
        for attachment in note.attachments {
            let chip = NSButton(title: attachment.fileName, target: self, action: #selector(openAttachment(_:)))
            chip.identifier = NSUserInterfaceItemIdentifier(attachment.id.uuidString)
            chip.bezelStyle = .rounded
            chip.isBordered = true
            chip.controlSize = .small
            chip.font = .systemFont(ofSize: 11, weight: .medium)
            chip.image = NSImage(systemSymbolName: Self.symbol(for: attachment), accessibilityDescription: nil)
            chip.imagePosition = .imageLeading
            chip.toolTip = "Open \(attachment.fileName)"
            chip.setAccessibilityLabel("Attachment \(attachment.fileName)")
            chip.menu = attachmentMenu(for: attachment)
            attachmentStrip.addSubview(chip)
            attachmentChips.append(chip)
        }
        attachmentStrip.isHidden = false
        needsLayout = true
    }

    private func layoutAttachmentChips() {
        var x: CGFloat = 0
        for chip in attachmentChips {
            let width = min(180, max(70, chip.intrinsicContentSize.width + 16))
            chip.frame = NSRect(x: x, y: 2, width: width, height: 22)
            x += width + 8
        }
    }

    private static func symbol(for attachment: Attachment) -> String {
        let type = attachment.mimeType.lowercased()
        if type.contains("image") { return "photo" }
        if type.contains("pdf") { return "doc.richtext" }
        if type.contains("zip") { return "archivebox" }
        return "doc"
    }

    /// Writes the attachment somewhere openable and hands it to the system.
    private func attachmentURL(_ attachment: Attachment) -> URL? {
        if let data = attachment.fileData {
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("Notesy/attachments", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(attachment.fileName)
            try? data.write(to: url, options: .atomic)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        if let url = attachment.fileURL, FileManager.default.fileExists(atPath: url.path) { return url }
        return nil
    }

    private func attachmentMenu(for attachment: Attachment) -> NSMenu {
        let menu = NSMenu()
        for (title, action) in [("Open", #selector(openAttachment(_:))),
                                ("Save As…", #selector(saveAttachment(_:))),
                                ("Reveal in Finder", #selector(revealAttachment(_:)))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = attachment.id.uuidString
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let remove = NSMenuItem(title: "Remove Attachment", action: #selector(removeAttachment(_:)), keyEquivalent: "")
        remove.target = self
        remove.representedObject = attachment.id.uuidString
        menu.addItem(remove)
        return menu
    }

    private func attachment(withIdentifier raw: String) -> Attachment? {
        guard let id = UUID(uuidString: raw) else { return nil }
        return selectedNote?.attachments.first { $0.id == id }
    }

    @objc private func openAttachment(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let attachment = attachment(withIdentifier: raw),
              let url = attachmentURL(attachment) else { NSSound.beep(); return }
        NSWorkspace.shared.open(url)
    }

    @objc private func saveAttachment(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let attachment = attachment(withIdentifier: raw),
              let url = attachmentURL(attachment) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = attachment.fileName
        panel.title = "Save Attachment"
        run(panel) { destination in
            try? FileManager.default.removeItem(at: destination)
            try? FileManager.default.copyItem(at: url, to: destination)
        }
    }

    @objc private func revealAttachment(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let attachment = attachment(withIdentifier: raw),
              let url = attachmentURL(attachment) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func removeAttachment(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let attachment = attachment(withIdentifier: raw),
              let noteID = selectedNoteID, let index = notes.firstIndex(where: { $0.id == noteID }) else { return }
        notes[index].attachments.removeAll { $0.id == attachment.id }
        notes[index].modified = Date()
        rebuildAttachmentStrip()
        save()
    }

    // MARK: - Buttons

    /// Rebuilds the floating buttons for the selected note. A canvas note does
    /// not use this layer: its buttons live on cards.
    private func rebuildButtonLayer() {
        for chip in buttonChips { chip.removeFromSuperview() }
        buttonChips.removeAll()
        guard let note = selectedNote, !note.isLocked, !note.isCanvas, !note.buttons.isEmpty else {
            buttonLayer.isHidden = true
            colorPanelTarget = nil
            needsLayout = true
            return
        }
        buttonLayer.isHidden = false
        // The canvas may have been added after this layer, so keep the
        // floating buttons above the page they belong to.
        raiseOverlaySurfaces()
        for button in note.buttons {
            let chip = NoteButtonChipView(button: button,
                                          tint: NoteButtonColors.color(forHex: button.colorHex),
                                          background: theme.contentBackground)
            chip.identifier = NSUserInterfaceItemIdentifier(button.id.uuidString)
            chip.onActivate = { [weak self] in self?.performNoteButton(id: button.id) }
            chip.onEdit = { [weak self] in self?.presentButtonEditor(for: button.id) }
            chip.onRemove = { [weak self] in self?.removeNoteButton(id: button.id) }
            chip.onCommit = { [weak self] frame in self?.commitButtonFrame(button.id, frame: frame) }
            chip.menuProvider = { [weak self] in self?.buttonMenu(for: button.id) }
            buttonLayer.addSubview(chip)
            buttonChips.append(chip)
        }
        // Drawing editors are added later; keep the buttons on top of them.
        addSubview(buttonLayer, positioned: .above, relativeTo: nil)
        needsLayout = true
    }

    /// Places every chip at its stored page position, clamped into the page so
    /// a window that shrinks never hides a button.
    private func layoutButtonLayer() {
        let page = detailBodyFrame.size
        buttonLayer.isHidden = buttonChips.isEmpty || selectedNote?.isLocked == true || selectedNote?.isCanvas == true
        buttonLayer.frame = detailBodyFrame
        guard !buttonLayer.isHidden else { return }
        for (index, chip) in buttonChips.enumerated() {
            let size = chip.button.resolvedSize
            var origin = defaultButtonOrigin(index: index, size: size, in: page)
            if let stored = chip.button.position {
                origin = CGPoint(x: stored.x, y: stored.y)
            }
            origin.x = min(max(0, origin.x), max(0, page.width - size.width))
            origin.y = min(max(0, origin.y), max(0, page.height - size.height))
            chip.frame = NSRect(origin: origin, size: size)
        }
    }

    /// Where a button lands before anyone drags it: down the right edge of the
    /// page, which leaves the first line of writing readable.
    private func defaultButtonOrigin(index: Int, size: CGSize, in page: CGSize) -> CGPoint {
        let inset: CGFloat = 16
        let x = max(8, page.width - size.width - inset)
        let y = 14 + CGFloat(index) * (size.height + 8)
        return CGPoint(x: x, y: y)
    }

    private func performNoteButton(id: UUID) {
        guard let button = selectedNote?.buttons.first(where: { $0.id == id }) else { return }
        perform(button)
    }

    private func commitButtonFrame(_ id: UUID, frame: NSRect) {
        guard let noteID = selectedNoteID,
              let index = notes.firstIndex(where: { $0.id == noteID }),
              let buttonIndex = notes[index].buttons.firstIndex(where: { $0.id == id }) else { return }
        notes[index].buttons[buttonIndex].position = CanvasPoint(x: frame.minX, y: frame.minY)
        notes[index].buttons[buttonIndex].size = CanvasSize(width: frame.width, height: frame.height)
        notes[index].modified = Date()
        scheduleStoreSave()
    }

    private func buttonMenu(for id: UUID) -> NSMenu? {
        guard let button = selectedNote?.buttons.first(where: { $0.id == id }) else { return nil }
        // The colour items carry no id; the menu remembers which button it was
        // built for, and only one menu can be up at a time.
        menuColorTarget = .note(buttonID: id)
        let menu = NSMenu()
        let run = NSMenuItem(title: "Run Button", action: #selector(runButtonFromMenu(_:)), keyEquivalent: "")
        run.target = self
        run.representedObject = id.uuidString
        menu.addItem(run)
        menu.addItem(.separator())
        let edit = NSMenuItem(title: "Edit Button…", action: #selector(editNoteButton(_:)), keyEquivalent: "")
        edit.target = self
        edit.representedObject = id.uuidString
        menu.addItem(edit)
        let color = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        color.submenu = buttonColorMenu(currentHex: button.colorHex)
        menu.addItem(color)
        let remove = NSMenuItem(title: "Remove Button", action: #selector(removeNoteButton(_:)), keyEquivalent: "")
        remove.target = self
        remove.representedObject = id.uuidString
        menu.addItem(remove)
        return menu
    }

    /// Accent plus the named tints, then Custom… which opens the system colour
    /// panel. The checkmark follows the current tint, custom included.
    private func buttonColorMenu(currentHex: String?) -> NSMenu {
        let menu = NSMenu()
        for option in NoteButtonColors.palette {
            let item = NSMenuItem(title: option.name,
                                  action: #selector(setNoteButtonColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option.hex ?? ""
            item.state = option.hex == currentHex ? .on : .off
            item.image = NoteButtonColors.swatch(forHex: option.hex)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let custom = NSMenuItem(title: "Custom…",
                                action: #selector(customNoteButtonColor(_:)), keyEquivalent: "")
        custom.target = self
        menu.addItem(custom)
        return menu
    }

    /// Inserts a button on the selected note, or a button card when the
    /// selected note is a canvas.
    @objc func insertButton() {
        guard !isLibraryLocked, let note = selectedNote, !note.isLocked else { NSSound.beep(); return }
        guard case .save(var button) = NoteButtonEditor(button: nil).run() else { return }
        if note.isCanvas {
            let canvas = canvasView(for: note)
            if button.title.isEmpty { button.title = button.subtitle }
            canvas.canvasView.addButtonCard(button: button)
            saveCanvas(id: note.id)
            return
        }
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        // New buttons start at the right edge of the page, then get dragged.
        let page = detailBodyFrame.size
        let size = button.resolvedSize
        let origin = defaultButtonOrigin(index: notes[index].buttons.count, size: size, in: page)
        button.position = CanvasPoint(x: origin.x, y: origin.y)
        button.size = CanvasSize(width: size.width, height: size.height)
        notes[index].buttons.append(button)
        notes[index].modified = Date()
        rebuildButtonLayer()
        save()
        layoutSubtreeIfNeeded()
    }

    private func presentButtonEditor(for id: UUID) {
        guard let noteID = selectedNoteID,
              let index = notes.firstIndex(where: { $0.id == noteID }),
              let button = notes[index].buttons.first(where: { $0.id == id }) else { return }
        switch NoteButtonEditor(button: button).run() {
        case .save(let updated):
            notes[index].buttons = notes[index].buttons.map { $0.id == button.id ? updated : $0 }
            notes[index].modified = Date()
            rebuildButtonLayer()
            save()
            layoutSubtreeIfNeeded()
        case .remove:
            notes[index].buttons.removeAll { $0.id == button.id }
            notes[index].modified = Date()
            rebuildButtonLayer()
            save()
            layoutSubtreeIfNeeded()
        case .cancel:
            break
        }
    }

    private func removeNoteButton(id: UUID) {
        guard let noteID = selectedNoteID,
              let index = notes.firstIndex(where: { $0.id == noteID }) else { return }
        notes[index].buttons.removeAll { $0.id == id }
        notes[index].modified = Date()
        rebuildButtonLayer()
        save()
        layoutSubtreeIfNeeded()
    }

    // MARK: Button colours

    @objc private func runButtonFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw) else { return }
        performNoteButton(id: id)
    }

    @objc private func editNoteButton(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw) else { return }
        presentButtonEditor(for: id)
    }

    @objc private func removeNoteButton(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw) else { return }
        removeNoteButton(id: id)
    }

    @objc private func setNoteButtonColor(_ sender: NSMenuItem) {
        guard case .note(let id)? = menuColorTarget else { return }
        let raw = sender.representedObject as? String ?? ""
        applyButtonColor(raw.isEmpty ? nil : raw, to: .note(buttonID: id))
    }

    @objc private func customNoteButtonColor(_ sender: NSMenuItem) {
        guard let target = menuColorTarget else { return }
        beginCustomColor(for: target)
    }

    private func applyButtonColor(_ hex: String?, to target: ButtonColorTarget) {
        switch target {
        case .note(let id):
            guard let noteID = selectedNoteID,
                  let index = notes.firstIndex(where: { $0.id == noteID }),
                  let buttonIndex = notes[index].buttons.firstIndex(where: { $0.id == id }) else { return }
            notes[index].buttons[buttonIndex].colorHex = hex
            notes[index].modified = Date()
            if let chip = buttonChips.first(where: { $0.button.id == id }) {
                chip.button.colorHex = hex
                chip.tint = NoteButtonColors.color(forHex: hex)
            }
            scheduleStoreSave()
        case .canvas(let cardID, let noteID):
            guard let canvas = canvasViews[noteID]?.canvasView,
                  var button = canvas.cards.first(where: { $0.0 == cardID })?.1.button else { return }
            button.colorHex = hex
            // `updateButton` notifies the canvas, which schedules the save.
            canvas.updateButton(button, for: cardID)
        }
    }

    /// Opens the shared colour panel on a button. Changes are applied live, so
    /// dragging in the panel repaints the button as you go.
    private func beginCustomColor(for target: ButtonColorTarget) {
        colorPanelTarget = target
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = currentColor(for: target) ?? .controlAccentColor
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelChanged(_:)))
        panel.orderFront(nil)
    }

    private func currentColor(for target: ButtonColorTarget) -> NSColor? {
        switch target {
        case .note(let id):
            return selectedNote?.buttons.first { $0.id == id }.map { NoteButtonColors.color(forHex: $0.colorHex) }
        case .canvas(let cardID, let noteID):
            return canvasViews[noteID]?.canvasView.cards.first { $0.0 == cardID }?.1.button
                .map { NoteButtonColors.color(forHex: $0.colorHex) }
        }
    }

    @objc private func colorPanelChanged(_ sender: NSColorPanel) {
        guard let target = colorPanelTarget,
              let hex = NoteButtonColors.hex(from: sender.color) else { return }
        applyButtonColor(hex, to: target)
    }

    /// Runs a button's action. Everything funnels through here so a canvas
    /// button and a note button behave identically.
    func perform(_ button: NoteButton) {
        guard !isLibraryLocked else { NSSound.beep(); return }
        switch button.kind {
        case .note:
            openNote(titled: button.target)
        case .url:
            // Resolve at click time too, so buttons saved before normalisation
            // (bare `youtube.com`, an old scheme) open as a real address rather
            // than a relative file path.
            guard let url = NoteButton.normalizedURL(button.target) else { NSSound.beep(); return }
            NSWorkspace.shared.open(url)
        case .command:
            guard let command = ButtonCommand(rawValue: button.target) else { NSSound.beep(); return }
            run(command)
        }
    }

    private func run(_ command: ButtonCommand) {
        switch command {
        case .newNote: createNote()
        case .newDrawing: newDrawing()
        case .newCanvas: createCanvasNote()
        case .featureCanvas: createFeatureCanvas()
        case .quickSwitcher: showQuickSwitcher()
        case .search: focusSearch()
        case .nextNote: selectAdjacentNote(offset: 1)
        case .previousNote: selectAdjacentNote(offset: -1)
        }
    }

    private func selectAdjacentNote(offset: Int) {
        let list = visibleNotes
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.id == selectedNoteID }
        let start = index ?? (offset > 0 ? -offset : 0)
        let next = (start + offset + list.count) % list.count
        showNotesListIfNeeded()
        selectNote(list[next].id)
    }

    private func showNotesListIfNeeded() {
        if !showsNotesList {
            showsNotesList = true
            animateLayout()
        }
        if !showsSidebar {
            showsSidebar = true
            animateLayout()
        }
    }

    /// Canvas card buttons: activate through the same `perform`.
    private func wireCanvasButtons(_ scroll: WorkspaceScrollView, id: UUID) {
        scroll.canvasView.onButtonActivated = { [weak self] _, button in
            self?.perform(button)
        }
        scroll.canvasView.onButtonEditRequested = { [weak self] cardID, existing in
            self?.editCanvasButton(cardID: cardID, existing: existing, noteID: id)
        }
        scroll.canvasView.onButtonColorPicked = { [weak self] cardID, hex in
            self?.applyButtonColor(hex, to: .canvas(cardID: cardID, noteID: id))
        }
        scroll.canvasView.onButtonCustomColorRequested = { [weak self] cardID in
            self?.beginCustomColor(for: .canvas(cardID: cardID, noteID: id))
        }
    }

    private func editCanvasButton(cardID: UUID, existing: NoteButton?, noteID: UUID) {
        guard let canvas = canvasViews[noteID]?.canvasView else { return }
        switch NoteButtonEditor(button: existing).run() {
        case .save(let button):
            canvas.updateButton(button, for: cardID)
            saveCanvas(id: noteID)
        case .remove:
            guard existing != nil else { return }
            canvas.updateButton(nil, for: cardID)
            saveCanvas(id: noteID)
        case .cancel:
            break
        }
    }

    // MARK: - Encrypted single-note export

    /// One note as its own `.nty`, protected by a password you choose. The
    /// whole board travels — ink, cards, attachments — because the note and its
    /// drawing bytes go into the same envelope the library uses.
    @objc func exportSelectedNoteEncrypted() {
        guard let note = selectedNote else { NSSound.beep(); return }
        guard let password = askForExportPassword() else { return }
        let panel = NSSavePanel()
        panel.title = "Export Encrypted Note"
        panel.nameFieldStringValue = Self.exportFileName(for: note.title, extension: "nty")
        panel.allowedContentTypes = [UTType(filenameExtension: "nty") ?? .data]
        run(panel) { [weak self] url in
            let saved = SavedNotes(notes: [note], folders: [note.folder])
            guard NoteStore.shared.export(saved, to: url, mode: .password, password: password) else {
                self?.presentExportProblem("The note could not be written.")
                return
            }
            self?.presentExportProblem("“\(note.title)” was exported with a password. Keep it: there is no way to recover the file without the password.")
        }
    }

    /// Password prompt with a repeat field, so a typo cannot lock a note away.
    private func askForExportPassword() -> String? {
        let alert = NSAlert()
        alert.messageText = "Protect This Note"
        alert.informativeText = "The exported file opens on any Mac with this password. There is no recovery if you lose it."
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 56))
        let passwordField = NSSecureTextField(frame: NSRect(x: 0, y: 30, width: 320, height: 24))
        passwordField.placeholderString = "Password (at least 8 characters)"
        let confirmField = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        confirmField.placeholderString = "Repeat password"
        accessory.addSubview(passwordField)
        accessory.addSubview(confirmField)
        alert.accessoryView = accessory
        alert.window.initialFirstResponder = passwordField

        while true {
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            if passwordField.stringValue.count >= 8, passwordField.stringValue == confirmField.stringValue {
                return passwordField.stringValue
            }
            let problem = NSAlert()
            problem.messageText = "Check the Password"
            problem.informativeText = "Use at least 8 characters, typed the same way twice."
            problem.addButton(withTitle: "OK")
            problem.runModal()
            confirmField.stringValue = ""
        }
    }

    // MARK: - Backup restore

    /// Reads one note back out of a daily snapshot as a new note. Never
    /// replaces the current note: a restore that overwrites is a restore you
    /// cannot undo.
    @objc func restoreNoteFromBackup() {
        let folder = NoteStore.shared.backupsURL
        let names = LibraryBackup.sorted((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        guard !names.isEmpty else {
            let alert = NSAlert()
            alert.messageText = "No Backups Yet"
            alert.informativeText = "Notesy writes one snapshot a day, the first time it opens the library."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }
        let picker = BackupRestorePicker(folder: folder, names: names)
        let alert = NSAlert()
        alert.messageText = "Restore a Note from Backup"
        alert.informativeText = "Pick a day and a note. It comes back as a copy in its old folder; today's note is left alone."
        alert.accessoryView = picker.view
        alert.addButton(withTitle: "Restore")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn, let note = picker.selectedNote else { return }
        insertRestored(note, assets: picker.selectedAssets, date: picker.selectedDate)
    }

    /// The restore itself, without a window, so it can be exercised offscreen.
    @discardableResult
    func insertRestored(_ note: WorkspaceNote, assets: [NoteAsset], date: String) -> UUID {
        let copy = restoredCopy(of: note, assets: assets, date: date)
        notes.insert(copy, at: 0)
        rebuildFolderRows()
        notesTable.reloadData()
        selectNote(copy.id)
        save()
        return copy.id
    }

    private func restoredCopy(of note: WorkspaceNote, assets: [NoteAsset], date: String) -> WorkspaceNote {
        var copy = note
        copy.id = UUID()
        copy.title = NoteRestore.title(for: note.title, date: date, existing: notes.map(\.title))
        copy.modified = Date()
        copy.isPinned = false
        copy.isTrashed = false
        copy.deletedAt = nil
        copy.sourceID = nil
        if !folders.contains(copy.folder) || Self.reservedFolders.contains(copy.folder) {
            copy.folder = "Notes"
        }
        copy.attachments = note.attachments.map { attachment in
            var fresh = attachment
            fresh.id = UUID()
            return fresh
        }
        var idMap: [UUID: UUID] = [:]
        copy.canvasBlocks = note.canvasBlocks.map { block in
            var fresh = block
            let newID = UUID()
            idMap[block.id] = newID
            fresh.id = newID
            return fresh
        }
        copy.connections = note.connections.map { connection in
            var fresh = connection
            fresh.id = UUID()
            if let source = connection.sourceID { fresh.sourceID = idMap[source] }
            if let destination = connection.destinationID { fresh.destinationID = idMap[destination] }
            return fresh
        }
        // The snapshot carries its own drawing bytes; the live cache may hold a
        // newer version of the same file, so never read from it here.
        let base = copy.id.uuidString.lowercased()
        func bytes(_ name: String?) -> Data? {
            guard let name else { return nil }
            return assets.first { $0.name == name }?.data
        }
        copy.drawingFile = nil
        copy.drawingPreviewFile = nil
        copy.drawingStrokeFile = nil
        if let data = bytes(note.drawingFile) {
            copy.drawingFile = try? DrawingMedia.storePNG(data, name: "\(base).png")
        }
        if let data = bytes(note.drawingPreviewFile) {
            copy.drawingPreviewFile = try? DrawingMedia.storePNG(data, name: "preview-\(base).png")
        }
        if let data = bytes(note.drawingStrokeFile) {
            copy.drawingStrokeFile = try? DrawingMedia.storeStrokeData(data, noteID: copy.id)
        }
        return copy
    }

    /// Opens a note by id, from a `notesy://note/<id>` link or the menu bar.
    /// Returns false when the note is not in this library.
    @discardableResult
    @objc func openNoteByID(_ raw: String) -> Bool {
        guard let id = UUID(uuidString: raw), let note = notes.first(where: { $0.id == id }) else { return false }
        if activeTag != nil {
            activeTag = nil
            folderHeader.stringValue = folderDisplayName(selectedFolder)
            rebuildFolderRows()
        }
        if !visibleNotes.contains(where: { $0.id == note.id }) {
            selectedFolder = note.isTrashed ? "Trash" : note.folder
            folderHeader.stringValue = folderDisplayName(selectedFolder)
            rebuildFolderRows()
            notesTable.reloadData()
        }
        selectNote(note.id)
        window?.makeKeyAndOrderFront(nil)
        return true
    }

    /// A new note from the menu bar or the global hotkey: switch to a folder
    /// that holds notes, create one, and put the caret in the body.
    func newNoteForCapture() {
        prepareListForNewNote()
        rebuildFolderRows()
        createNote()
        window?.makeFirstResponder(editor)
    }

    /// Puts the caret in the search field, used by the menu bar item.
    func focusSearch() {
        window?.makeFirstResponder(searchField)
    }

    /// Titles of the last `count` edited notes, for the menu bar's recent list.
    func recentNoteTitles(_ count: Int) -> [(id: UUID, title: String)] {
        notes.filter { !$0.isTrashed }
            .sorted { $0.modified > $1.modified }
            .prefix(count)
            .map { ($0.id, $0.title.isEmpty ? "Untitled" : $0.title) }
    }

    // MARK: - Note links

    /// Who points at this note. Long note titles shorten to keep the band one line.
    private func updateBacklinks(for note: WorkspaceNote) {
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let links = title.isEmpty ? [] : NoteLinks.backlinks(to: title, in: notes, excluding: note.id)
        let names = links.prefix(4).map { $0.title.isEmpty ? "Untitled" : $0.title }
        backlinksLabel.stringValue = names.isEmpty ? "" : "Linked from: " + names.joined(separator: " · ")
        backlinksLabel.toolTip = links.isEmpty ? nil : links.map(\.title).joined(separator: "\n")
        backlinksLabel.isHidden = names.isEmpty
        needsLayout = true
    }

    /// Follows `[[Title]]`. Clears a tag filter first: a link that lands on a
    /// hidden note would otherwise do nothing.
    @objc func openNote(titled title: String) {
        let needle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let live = notes.filter { !$0.isTrashed }
        guard let match = live.first(where: { $0.title.lowercased() == needle })
                ?? live.first(where: { $0.title.lowercased().hasPrefix(needle) }) else {
            let alert = NSAlert()
            alert.messageText = "No note called “\(title)”"
            alert.informativeText = "Create it now, or rename this link to match an existing note."
            alert.addButton(withTitle: "Create Note")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            prepareListForNewNote()
            let note = WorkspaceNote(title: title, body: "", folder: targetFolder)
            notes.insert(note, at: 0)
            rebuildFolderRows()
            notesTable.reloadData()
            selectNote(note.id)
            save()
            return
        }
        if activeTag != nil {
            activeTag = nil
            folderHeader.stringValue = folderDisplayName(selectedFolder)
            rebuildFolderRows()
        }
        if !visibleNotes.contains(where: { $0.id == match.id }) {
            selectedFolder = match.folder
            folderHeader.stringValue = folderDisplayName(match.folder)
            rebuildFolderRows()
        }
        notesTable.reloadData()
        selectNote(match.id)
    }

    // MARK: - Lock

    /// Locks or unlocks the selected note, asking for Touch ID or the account
    /// password to unlock. Locking is instant; unlocking is a gate.
    @objc func toggleLockForSelectedNote() {
        guard let note = selectedNote else { NSSound.beep(); return }
        if note.isLocked {
            unlockSelectedNote()
        } else {
            lockSelectedNote()
        }
    }

    private func lockSelectedNote() {
        guard let id = selectedNoteID, let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].isLocked = true
        notes[index].modified = Date()
        notesTable.reloadData()
        // Redraw the detail pane now: otherwise the body stayed on screen under
        // a note that was already locked, until the next selection.
        selectNote(id)
        save()
    }

    private func unlockSelectedNote() {
        guard let id = selectedNoteID, let note = notes.first(where: { $0.id == id }) else { return }
        Task { [weak self] in
            guard let self else { return }
            guard await NoteLock.authenticate(reason: "Unlock \\(note.title) in Notesy") else {
                NSSound.beep()
                return
            }
            if let index = self.notes.firstIndex(where: { $0.id == id }) {
                self.notes[index].isLocked = false
                self.notes[index].modified = Date()
            }
            self.notesTable.reloadData()
            self.selectNote(id)
            self.save()
        }
    }

    // MARK: - Clipboard

    /// Markdown for pasting into a wiki, a commit message or a chat.
    @objc func copyAsMarkdown() {
        guard let note = selectedNote else { NSSound.beep(); return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("# \(note.title)\n\n\(note.body)\n", forType: .string)
    }

    /// The editor's own attributed text, so bold and formatting survive.
    @objc func copyAsRichText() {
        guard let note = selectedNote else { NSSound.beep(); return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if !note.isCanvas, !note.isDrawing {
            pasteboard.writeObjects([editor.attributedString()])
        } else {
            let attributed = NSAttributedString(string: "\(note.title)\n\n\(note.body)")
            pasteboard.writeObjects([attributed])
        }
    }

    // MARK: - Move

    /// Every folder a note can live in, in sidebar order.
    private var movableFolders: [String] {
        folders.filter { !Self.reservedFolders.contains($0) }.sorted()
    }

    /// A submenu of real folders, so a note can be filed without dragging.
    private func moveToFolderMenu(for note: WorkspaceNote) -> NSMenu {
        let menu = NSMenu()
        for folder in movableFolders where folder != note.folder {
            let item = NSMenuItem(title: folderDisplayName(folder), action: #selector(moveNoteToFolder(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = [note.id.uuidString, folder]
            menu.addItem(item)
        }
        if menu.items.isEmpty {
            let none = NSMenuItem(title: "No Other Folders", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        return menu
    }

    @objc private func moveNoteToFolder(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], pair.count == 2,
              let id = UUID(uuidString: pair[0]) else { return }
        // Right-clicking inside a multi-selection files the whole selection.
        let ids = selectedNoteIDs.contains(id) ? selectedNoteIDs : [id]
        isBatchingSave = true
        for target in ids {
            guard let index = notes.firstIndex(where: { $0.id == target }) else { continue }
            notes[index].folder = pair[1]
            notes[index].modified = Date()
        }
        isBatchingSave = false
        rebuildFolderRows()
        notesTable.reloadData()
        selectNote(id)
        save()
    }

    @objc private func insertChecklist() { insertAtCursor("☐ ") }

    /// Table button: opens a small chooser under the button so the member can
    /// pick 2 × 2, 3 × 3, 4 × 4 or type their own columns × rows.
    ///
    /// On a canvas or drawing note there is no visible text page to put it on,
    /// so once a size is chosen a fresh text note is opened in a new tab
    /// instead of writing into the hidden editor.
    @objc private func showTableSizePicker() {
        if let note = selectedNote, note.isLocked { NSSound.beep(); return }
        guard let button = tableButton,
              let surface = toolbarSurface(for: button) ?? button.superview,
              let hostWindow = surface.window else { return }
        TableSizePicker.present(below: surface, in: hostWindow, theme: theme) { [weak self] columns, rows in
            self?.insertTable(columns: columns, rows: rows)
        }
    }

    private func insertTable(columns: Int, rows: Int) {
        if let note = selectedNote, note.isLocked { NSSound.beep(); return }
        let editable = selectedNote.map { !$0.isCanvas && !$0.isDrawing } ?? false
        if !editable {
            let title = selectedNote == nil ? "New Note" : "Table"
            createTextNote(titled: title)
        }
        guard selectedNoteID != nil, selectedNote != nil, !editorScroll.isHidden else { return }
        insertTableAtCursor(columns: columns, rows: rows)
    }

    private func createTextNote(titled title: String) {
        prepareListForNewNote()
        var note = WorkspaceNote(title: title, body: "", folder: targetFolder)
        note.modified = Date()
        notes.insert(note, at: 0)
        rebuildFolderRows()
        notesTable.reloadData()
        selectNote(note.id)
        window?.makeFirstResponder(editor)
    }

    private func insertTableAtCursor(columns: Int, rows: Int) {
        let insertion = NoteTable.insertion(columns: columns, rows: rows)
        let selection = editor.selectedRange()
        let current = editor.string as NSString
        let needsLeadingBreak = selection.location > 0
            && selection.location <= current.length
            && current.character(at: selection.location - 1) != 10

        let payload = NSMutableAttributedString()
        let breakAttributes = defaultEditorAttributes()
        if needsLeadingBreak {
            payload.append(NSAttributedString(string: "\n", attributes: breakAttributes))
        }
        payload.append(insertion.attributed)

        guard editor.shouldChangeText(in: selection, replacementString: payload.string) else { return }
        editor.textStorage?.replaceCharacters(in: selection, with: payload)
        editor.didChangeText()
        editorHasTable = true
        if let index = notes.firstIndex(where: { $0.id == selectedNoteID }) {
            notes[index].richBody = NoteTable.rtf(from: editor.textStorage ?? NSTextStorage())
            notes[index].modified = Date()
            scheduleStoreSave()
        }

        let base = selection.location + (needsLeadingBreak ? 1 : 0)
        let caret = base + insertion.caretOffset
        editor.setSelectedRange(NSRange(location: caret, length: 0))
        if insertion.caretOffset < insertion.attributed.length {
            editor.typingAttributes = insertion.attributed.attributes(at: insertion.caretOffset, effectiveRange: nil)
        }
        window?.makeFirstResponder(editor)
    }

    /// What typing outside a table should look like: the editor's own font on
    /// a plain paragraph, with no cell block attached.
    private func defaultEditorAttributes() -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: 15),
            .foregroundColor: theme.textPrimary,
            .paragraphStyle: NSParagraphStyle.default
        ]
    }

    @objc private func formatMenu() {
        let menu = NSMenu()
        let formats: [(String, String, CGFloat, NSFont.Weight)] = [
            ("Title", "textformat.size.larger", 24, .bold),
            ("Heading", "textformat.size", 18, .semibold),
            ("Body", "textformat", 15, .regular),
            ("Monospaced", "chevron.left.forwardslash.chevron.right", 14, .regular)
        ]
        for (title, symbol, size, weight) in formats {
            let item = NSMenuItem(title: title, action: #selector(applyFormat(_:)), keyEquivalent: "")
            item.target = self
            item.image = popupSymbol(symbol)
            item.representedObject = ["size": size, "weight": weight.rawValue] as [String: Any]
            menu.addItem(item)
        }
        popUpMenu(menu, below: formatButton)
    }

    @objc private func applyFormat(_ sender: NSMenuItem) {
        guard let values = sender.representedObject as? [String: Any], let size = values["size"] as? CGFloat,
              let weightValue = values["weight"] as? CGFloat else { return }
        let weight = NSFont.Weight(rawValue: weightValue)
        let font = sender.title == "Monospaced" ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        let range = editor.selectedRange()
        let text = editor.string as NSString
        let target = range.length == 0 ? NSRange(location: 0, length: text.length) : range
        editor.textStorage?.addAttribute(.font, value: font, range: target)
        textDidChange(Notification(name: NSText.didChangeNotification, object: editor))
    }

    // MARK: - Apple Notes import

    /// Single entry point for one-click import: the toolbar button and the
    /// Settings panel both call this with no arguments.
    @objc func importAppleNotes() {
        guard !isImportingNotes else { return }
        isImportingNotes = true
        showImportProgress()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let imported = try AppleNotesImporter.importAll()
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isImportingNotes = false
                    self.hideImportProgress { [weak self] in
                        self?.mergeImportedNotes(imported)
                    }
                }
            } catch let error as AppleNotesImporterError {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isImportingNotes = false
                    self.hideImportProgress { [weak self] in
                        self?.presentImportError(error)
                    }
                }
            } catch {
                let message = error.localizedDescription
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isImportingNotes = false
                    self.hideImportProgress { [weak self] in
                        self?.presentImportError(.failed(message))
                    }
                }
            }
        }
    }

    private func showImportProgress() {
        // A sheet without a window is impossible; import anyway, silently.
        guard let window, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "Importing Apple Notes…"
        alert.informativeText = "Reading your notes and folders. This can take a few seconds."
        let spinner = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        spinner.style = .spinning
        spinner.controlSize = .regular
        spinner.startAnimation(nil)
        alert.accessoryView = spinner
        alert.addButton(withTitle: "Importing…").isEnabled = false
        importProgressAlert = alert
        alert.beginSheetModal(for: window, completionHandler: nil)
    }

    /// Ends the progress sheet, then runs `completion` only once the sheet is
    /// actually detached from the window.
    ///
    /// `endSheet` is not synchronous with `attachedSheet`: the window keeps
    /// pointing at the progress sheet for the whole dismissal animation. A
    /// result alert presented during that window would find the window busy and
    /// fall back to a free-floating modal window, so hide-then-present has to be
    /// sequenced through this completion.
    private func hideImportProgress(completion: (() -> Void)? = nil) {
        guard let alert = importProgressAlert, let window, alert.window.sheetParent === window else {
            // No sheet was ever shown (no window, or a sheet was already up).
            importProgressAlert = nil
            completion?()
            return
        }
        importProgressAlert = nil
        let progressWindow = alert.window
        window.endSheet(progressWindow, returnCode: .OK)
        // `importProgressAlert` is cleared above so a second import cannot
        // short-circuit through the guard; the completion must still wait for
        // THIS sheet to actually detach, otherwise the result sheet is
        // presented while the window is still busy and falls back to a
        // separate blocking modal.
        waitForImportSheetToClose(progressWindow, attempts: 20, completion: completion)
    }

    /// Polls until the ended sheet is gone (first check after 0.3s, then every
    /// 0.1s, up to ~2s) so the next sheet is only attached once this one has
    /// finished dismissing.
    private func waitForImportSheetToClose(_ progressWindow: NSWindow, attempts: Int,
                                           completion: (() -> Void)?) {
        guard attempts > 0 else {
            completion?()
            return
        }
        let delay: TimeInterval = attempts == 20 ? 0.3 : 0.1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            if self.window?.attachedSheet === progressWindow {
                self.waitForImportSheetToClose(progressWindow, attempts: attempts - 1, completion: completion)
            } else {
                completion?()
            }
        }
    }

    /// Merges the importer's result into the store. `notes` / `folders` are
    /// built in local copies, assigned under the batching guard, then written
    /// to disk by one explicit `save()`.
    private func mergeImportedNotes(_ imported: [ImportedNote]) {
        var folderSet = Set(folders)
        var newFolders = folders
        var newNotes = notes
        var knownSourceIDs = Set(notes.compactMap(\.sourceID))
        var importedCount = 0
        var updatedCount = 0
        var skippedCount = 0
        var touchedFolders = Set<String>()

        for note in imported {
            // A note at the root of Apple Notes has no folder path.
            let components = note.folderPath.isEmpty ? ["Notes"] : note.folderPath
            var prefix: [String] = []
            for component in components {
                prefix.append(component)
                let path = prefix.joined(separator: "/")
                if folderSet.insert(path).inserted { newFolders.append(path) }
            }
            let folderPath = components.joined(separator: "/")
            touchedFolders.insert(folderPath)

            if let index = newNotes.firstIndex(where: { $0.sourceID == note.identifier }) {
                // Earlier imports stored Apple Notes' plaintext title line in
                // the body. Remove that exact repeated line on re-import while
                // preserving all other local edits and note metadata.
                if let cleanedBody = AppleNotesImporter.removeRepeatedTitle(
                    from: newNotes[index].body, title: newNotes[index].title
                ) {
                    newNotes[index].body = cleanedBody
                    updatedCount += 1
                } else {
                    skippedCount += 1
                }
                continue
            }
            // A note already in the store by hand (pre-import copy): adopt it
            // instead of storing a duplicate.
            if let index = newNotes.firstIndex(where: {
                $0.sourceID == nil && $0.folder == folderPath && $0.title == note.title && $0.body == note.body
            }) {
                newNotes[index].sourceID = note.identifier
                knownSourceIDs.insert(note.identifier)
                updatedCount += 1
                continue
            }
            newNotes.append(WorkspaceNote(title: note.title, body: note.body, folder: folderPath,
                                          isCanvas: false, sourceID: note.identifier))
            knownSourceIDs.insert(note.identifier)
            importedCount += 1
        }

        isBatchingSave = true
        notes = newNotes
        folders = newFolders
        isBatchingSave = false
        save()

        rebuildFolderRows()
        notesTable.reloadData()
        reselectVisibleNote()

        let summary = AppleNotesImportSummary(imported: importedCount, updated: updatedCount,
                                              skipped: skippedCount, folders: touchedFolders.count)
        // Already called from `hideImportProgress`'s completion: the progress
        // sheet is gone, so this attaches as a sheet on the main window.
        presentImportResult(summary)
    }

    private func presentImportResult(_ summary: AppleNotesImportSummary) {
        print("[import] result: imported=\(summary.imported) updated=\(summary.updated) skipped=\(summary.skipped) folders=\(summary.folders) window=\(window != nil) attachedSheet=\(window?.attachedSheet != nil)")
        let alert = NSAlert()
        alert.messageText = "Import Complete"
        if summary.imported == 0 && summary.updated == 0 && summary.skipped > 0 {
            alert.informativeText = "All \(summary.skipped) notes are already imported. Nothing was changed."
        } else {
            var text = "Imported \(summary.imported) notes into \(summary.folders) folders."
            if summary.skipped > 0 { text += " Skipped \(summary.skipped) notes that were already imported." }
            if summary.updated > 0 { text += " Updated \(summary.updated) existing matches." }
            alert.informativeText = text
        }
        alert.addButton(withTitle: "OK")
        presentImportAlert(alert)
    }

    private func presentImportError(_ error: AppleNotesImporterError) {
        print("[import] error: \(error.localizedDescription)")
        let alert = NSAlert()
        switch error {
        case .notAuthorized:
            alert.alertStyle = .warning
            alert.messageText = "Notesy can’t access Apple Notes"
            alert.informativeText = "Allow Notesy to control the Notes app, then try importing again: System Settings › Privacy & Security › Automation."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "OK")
            presentImportAlert(alert) { response in
                guard response == .alertFirstButtonReturn,
                      let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
                NSWorkspace.shared.open(url)
            }
        case .noNotes, .notesUnavailable, .failed:
            alert.messageText = "Import Failed"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "OK")
            presentImportAlert(alert)
        }
    }

    private func presentImportAlert(_ alert: NSAlert, completion: ((NSApplication.ModalResponse) -> Void)? = nil) {
        if let window, window.attachedSheet == nil {
            alert.beginSheetModal(for: window, completionHandler: completion)
        } else if let window {
            // A sheet is still attached (the progress sheet animating away).
            // Retry as a sheet once it clears instead of spawning a separate
            // blocking modal window that lands behind other apps.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.presentImportAlert(alert, completion: completion)
            }
        } else {
            let response = alert.runModal()
            completion?(response)
        }
    }

    private func insertAtCursor(_ string: String) {
        if selectedNoteID == nil { newNote() }
        editor.insertText(string, replacementRange: editor.selectedRange())
        window?.makeFirstResponder(editor)
    }

    @objc private func attachFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .pdf, .plainText, .rtf, .rtfd, .html, .jpeg, .png, .tiff, .gif, .bmp]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        
        guard let note = selectedNote else { return }
        
        if note.isCanvas {
            // For canvas: create a card with the image/file
            guard let canvas = canvasViews[note.id]?.canvasView else { return }
            let visible = canvas.visibleRect
            let box = canvas.addBox(frame: NSRect(x: visible.midX - 140, y: visible.midY - 95, width: 280, height: 190), title: url.deletingPathExtension().lastPathComponent)
            if let image = NSImage(contentsOf: url) {
                // Copy the picture in so the card survives the file moving.
                let base = url.deletingPathExtension().lastPathComponent
                box.displayImage(image, assetName: CanvasImageMedia.store(image, baseName: base), sourceURL: url)
            }
            box.noteBody = "Attachment: \(url.lastPathComponent)"
        } else {
            // For text notes: add to attachments array and insert reference
            if let index = notes.firstIndex(where: { $0.id == note.id }) {
                let mimeType = mimeTypeForURL(url)
                let attachment = Attachment(fileName: url.lastPathComponent, fileURL: url, mimeType: mimeType)
                notes[index].attachments.append(attachment)
                insertAtCursor("\n[Attachment: \(url.lastPathComponent)]\n")
                rebuildAttachmentStrip()
            }
        }
    }
    
    private func mimeTypeForURL(_ url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "tiff", "tif": return "image/tiff"
        case "bmp": return "image/bmp"
        case "pdf": return "application/pdf"
        case "txt": return "text/plain"
        case "rtf": return "application/rtf"
        case "html", "htm": return "text/html"
        default: return "application/octet-stream"
        }
    }

    @objc private func shareNote() {
        guard let note = selectedNote else { return }
        let picker = NSSharingServicePicker(items: ["\(note.title)\n\n\(note.body)"])
        if let button = shareButton, let surface = toolbarSurface(for: button) ?? button.superview {
            picker.show(relativeTo: surface.bounds, of: surface, preferredEdge: .minY)
        } else {
            picker.show(relativeTo: NSRect(x: bounds.maxX - 100, y: 0, width: 1, height: 1), of: self, preferredEdge: .minY)
        }
    }

    @objc private func deleteSelectedNote() {
        let ids = selectedNoteIDs
        guard !ids.isEmpty else { return }
        // A note already in Trash is deleted for real; everything else lands in
        // Trash, which is recoverable until the user empties it.
        for note in ids.compactMap({ id in notes.first { $0.id == id } }) where note.isTrashed {
            permanentlyDelete(note.id)
        }
        moveNotesToTrash(ids)
    }

    // MARK: - Duplicate, copy, paste

    /// `⌘D`: a full copy of the note, in the same folder, selected and ready to
    /// edit. Drawing files are copied too: sharing them would let an edit to
    /// the duplicate rewrite the original's ink.
    @objc func duplicateSelectedNote() {
        let ids = selectedNoteIDs
        guard !ids.isEmpty else {
            NSSound.beep()
            return
        }
        var titles = Set(notes.map(\.title))
        var copies: [UUID] = []
        for id in ids {
            guard let index = notes.firstIndex(where: { $0.id == id }) else { continue }
            let copy = copyOf(notes[index], titles: titles)
            titles.insert(copy.title)
            notes.insert(copy, at: index + 1)
            copies.append(copy.id)
        }
        guard !copies.isEmpty else { return }
        rebuildFolderRows()
        notesTable.reloadData()
        // Leave the copies selected so they can be filed or deleted together.
        let rows = IndexSet(copies.compactMap { row(for: $0) })
        isSyncingSelection = true
        if let last = copies.last { selectNote(last) } else { notesTable.selectRowIndexes(rows, byExtendingSelection: false) }
        isSyncingSelection = false
        notesTable.selectRowIndexes(rows, byExtendingSelection: false)
        save()
    }

    private func copyOf(_ note: WorkspaceNote, titles: Set<String>) -> WorkspaceNote {
        var copy = note
        copy.id = UUID()
        copy.title = NoteDuplication.title(for: note.title, existing: Array(titles))
        copy.modified = Date()
        copy.isPinned = false
        copy.isTrashed = false
        copy.deletedAt = nil
        // A copy is a new note: Apple Notes must not treat it as the import
        // source and update it on the next import.
        copy.sourceID = nil
        copy.attachments = note.attachments.map { attachment in
            var fresh = attachment
            fresh.id = UUID()
            return fresh
        }
        let base = copy.id.uuidString.lowercased()
        if let name = note.drawingFile, let data = DrawingMedia.data(for: name) {
            copy.drawingFile = try? DrawingMedia.storePNG(data, name: "\(base).png")
        }
        if let name = note.drawingPreviewFile, let data = DrawingMedia.data(for: name) {
            copy.drawingPreviewFile = try? DrawingMedia.storePNG(data, name: "preview-\(base).png")
        }
        if let name = note.drawingStrokeFile, let data = DrawingMedia.strokeData(for: name) {
            copy.drawingStrokeFile = try? DrawingMedia.storeStrokeData(data, noteID: copy.id)
        }
        // Canvas cards need fresh ids so the two canvases move independently;
        // the connections between them have to follow the same map.
        var idMap: [UUID: UUID] = [:]
        copy.canvasBlocks = note.canvasBlocks.map { block in
            var fresh = block
            let newID = UUID()
            idMap[block.id] = newID
            fresh.id = newID
            return fresh
        }
        copy.connections = note.connections.map { connection in
            var fresh = connection
            fresh.id = UUID()
            if let source = connection.sourceID { fresh.sourceID = idMap[source] }
            if let destination = connection.destinationID { fresh.destinationID = idMap[destination] }
            return fresh
        }
        return copy
    }

    /// Where a new or pasted note lands: the selected folder, or Notes when the
    /// selection is a view (All iCloud, Trash, Canvas, Drawings).
    private var targetFolder: String {
        let views: Set<String> = ["All iCloud", "Canvas", "Drawings", "Trash"]
        if views.contains(selectedFolder) { return "Notes" }
        if folders.contains(selectedFolder) || Self.reservedFolders.contains(selectedFolder) {
            return selectedFolder
        }
        return "Notes"
    }

    /// `⌘C` with the list focused copies the whole note. Inside the text view
    /// the field editor handles copy first, so text copy is unaffected.
    @objc func copy(_ sender: Any?) {
        guard let id = selectedNoteID, let note = notes.first(where: { $0.id == id }) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let data = try? JSONEncoder().encode(note) {
            pasteboard.setData(data, forType: Self.notePasteboardType)
        }
        pasteboard.setString("\(note.title)\n\n\(note.body)", forType: .string)
    }

    /// `⌘V` pastes a copied note, or plain text from another app as a new note.
    @objc func paste(_ sender: Any?) {
        let pasteboard = NSPasteboard.general
        if let data = pasteboard.data(forType: Self.notePasteboardType),
           let note = try? JSONDecoder().decode(WorkspaceNote.self, from: data) {
            insertPasted(note)
            return
        }
        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var note = WorkspaceNote(title: Self.title(from: text), body: text, folder: targetFolder)
        note.modified = Date()
        insertPasted(note)
    }

    private func insertPasted(_ note: WorkspaceNote) {
        var copy = copyOf(note, titles: Set(notes.map(\.title)))
        copy.folder = targetFolder
        notes.insert(copy, at: 0)
        rebuildFolderRows()
        notesTable.reloadData()
        selectNote(copy.id)
        save()
    }

    /// First non-empty line, trimmed to a sane title length.
    private static func title(from text: String) -> String {
        let firstLine = text
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        if firstLine.isEmpty { return "Pasted Note" }
        return String(firstLine.prefix(60))
    }

    // MARK: - Undo

    /// The text editor and the drawing canvas each own an undo manager; this is
    /// the fallback for when the menu sends `undo:` with the list focused.
    @objc func undo(_ sender: Any?) {
        guard let manager = window?.firstResponder?.undoManager, manager.canUndo else {
            NSSound.beep()
            return
        }
        manager.undo()
    }

    @objc func redo(_ sender: Any?) {
        guard let manager = window?.firstResponder?.undoManager, manager.canRedo else {
            NSSound.beep()
            return
        }
        manager.redo()
    }

    /// Deletes notes that have been in the Trash longer than a month, and stamps
    /// notes that were already deleted before `deletedAt` existed so retention
    /// cannot purge them on the day this ships.
    private func applyTrashRetention() {
        let now = Date()
        var changed = false
        isBatchingSave = true
        for index in notes.indices where notes[index].isTrashed && notes[index].deletedAt == nil {
            notes[index].deletedAt = now
            changed = true
        }
        let expired = TrashRetention.expired(in: notes, now: now)
        guard !expired.isEmpty else {
            isBatchingSave = false
            if changed { notesTable.reloadData(); updateTrashCount(); save() }
            return
        }
        for note in expired {
            if let f = note.drawingFile { DrawingMedia.remove(f) }
            if let p = note.drawingPreviewFile { DrawingMedia.remove(p) }
            if let s = note.drawingStrokeFile { DrawingMedia.removeStrokeFile(s) }
            canvasViews.removeValue(forKey: note.id)?.removeFromSuperview()
            drawingViews.removeValue(forKey: note.id)?.removeFromSuperview()
        }
        let ids = Set(expired.map(\.id))
        notes.removeAll { ids.contains($0.id) }
        forgetTabs(ids)
        isBatchingSave = false
        notesTable.reloadData()
        updateTrashCount()
        // One write for the whole pass, however many notes expired.
        save()
    }

    private func moveNoteToTrash(_ id: UUID) {
        moveNotesToTrash([id])
    }

    /// Trashes a whole selection with one write, so ten notes do not mean ten
    /// saves of the library.
    private func moveNotesToTrash(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        isBatchingSave = true
        for id in ids {
            guard let index = notes.firstIndex(where: { $0.id == id }) else { continue }
            notes[index].isTrashed = true
            notes[index].deletedAt = Date()
            notes[index].isPinned = false
            notes[index].modified = Date()
            // Ink that is still being drawn would be lost the moment the view is
            // torn down; flush the sidecar first.
            flushDrawingSave(id: id)
            drawingViews.removeValue(forKey: id)?.removeFromSuperview()
            canvasViews.removeValue(forKey: id)?.removeFromSuperview()
            if sketchNoteID == id { sketchNoteID = nil }
        }
        isBatchingSave = false
        forgetTabs(Set(ids))
        selectedNoteID = nil
        notesTable.reloadData()
        updateTrashCount()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
        save()
    }

    private func permanentlyDelete(_ id: UUID) {
        canvasViews.removeValue(forKey: id)?.removeFromSuperview()
        drawingViews.removeValue(forKey: id)?.removeFromSuperview()
        if let note = notes.first(where: { $0.id == id }) {
            if let f = note.drawingFile { DrawingMedia.remove(f) }
            if let p = note.drawingPreviewFile { DrawingMedia.remove(p) }
            if let s = note.drawingStrokeFile { DrawingMedia.removeStrokeFile(s) }
        }
        if sketchNoteID == id { sketchNoteID = nil }
        notes.removeAll { $0.id == id }
        forgetTabs(Set([id]))
        self.selectedNoteID = nil
        notesTable.reloadData()
        updateTrashCount()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
    }

    private func restoreFromTrash(_ id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].isTrashed = false
        notes[index].deletedAt = nil
        notes[index].modified = Date()
        notesTable.reloadData()
        updateTrashCount()
        selectNote(id)
    }

    /// Permanently removes every trashed note and its associated media files.
    private func emptyTrash() {
        let trashed = notes.filter { $0.isTrashed }
        guard !trashed.isEmpty else { return }
        for note in trashed {
            if let f = note.drawingFile { DrawingMedia.remove(f) }
            if let pf = note.drawingPreviewFile { DrawingMedia.remove(pf) }
            if let sf = note.drawingStrokeFile { DrawingMedia.removeStrokeFile(sf) }
            canvasViews.removeValue(forKey: note.id)?.removeFromSuperview()
            drawingViews.removeValue(forKey: note.id)?.removeFromSuperview()
        }
        notes.removeAll { $0.isTrashed }
        // Save immediately so the deletion is durable even if the app crashes next.
        save()
        notesTable.reloadData()
        updateTrashCount()
        if let first = visibleNotes.first { selectNote(first.id) } else { showEmptyEditor() }
    }

    @objc func emptyTrashAction() {
        let count = notes.filter { $0.isTrashed }.count
        guard count > 0 else { return }
        let alert = NSAlert()
        alert.messageText = "Empty Trash?"
        alert.informativeText = "\(count.formatted()) note\(count == 1 ? "" : "s") will be permanently deleted. This can't be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Empty Trash")
        alert.addButton(withTitle: "Cancel")
        if let window, window.isVisible {
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn { self.emptyTrash() }
            }
        } else {
            if alert.runModal() == .alertFirstButtonReturn { self.emptyTrash() }
        }
    }

    private func updateTrashCount() {
        let count = notes.filter { $0.isTrashed }.count
        for row in folderRows {
            guard let button = (row as? FolderRowContentView)?.button else { continue }
            if button.identifier?.rawValue == "Trash" {
                button.title = count > 0 ? "Trash (\(count))" : "Trash"
            }
        }
    }

    @objc private func showSettings() { onOpenSettings?() }

    @objc private func addCanvasCard() {
        guard let canvas = selectedNote.flatMap({ canvasViews[$0.id] }) else { return }
        let visible = canvas.canvasView.visibleRect
        let offset = CGFloat(canvas.canvasView.cards.count % 7) * 28
        _ = canvas.canvasView.addBox(frame: NSRect(x: visible.midX - 140 + offset, y: visible.midY - 95 + offset, width: 280, height: 190), title: "New card")
    }

    private var selectedNote: WorkspaceNote? { notes.first { $0.id == selectedNoteID } }

    /// Loads the sidecar stroke data for a note, or nil when there is none.
    private func loadingStrokeData(_ note: WorkspaceNote) -> Data? {
        guard let fname = note.drawingStrokeFile else { return nil }
        return DrawingMedia.strokeData(for: fname)
    }

    private func drawingView(for note: WorkspaceNote) -> DrawingEditorView {
        if let existing = drawingViews[note.id] { return existing }
        let view = DrawingEditorView(frame: detailBodyFrame)
        view.configure(theme: theme)
        view.onDrawingChanged = { [weak self] in self?.scheduleDrawingSave(id: note.id) }
        view.canvas.onStrokeCommitted = { [weak self] in self?.saveDrawing(id: note.id) }
        drawingViews[note.id] = view
        view.isHidden = true
        addSubview(view)
        needsLayout = true
        return view
    }

    // MARK: - Sketching on a text note

    /// Trash is a clearing house, not a workspace: every glass circle stays in
    /// the toolbar, but only navigation and New Note keep their symbols. The
    /// per-note controls below therefore leave their circle visible in Trash
    /// and hide just the glyph.
    private var isTrashFolder: Bool { selectedFolder == "Trash" }

    private func setSketchControlVisible(_ visible: Bool) {
        if isTrashFolder {
            sketchButton?.isHidden = true
            if let sketchButton { toolbarSurface(for: sketchButton)?.isHidden = false }
            return
        }
        sketchButton?.isHidden = !visible
        if let sketchButton { toolbarSurface(for: sketchButton)?.isHidden = !visible }
    }

    private func updateSketchControl(for note: WorkspaceNote?) {
        guard let note, !note.isCanvas, !note.isDrawing else {
            setSketchControlVisible(false)
            return
        }
        setSketchControlVisible(true)
        let sketching = sketchNoteID == note.id
        sketchButton?.image = NSImage(
            systemSymbolName: sketching ? "text.alignleft" : "pencil.tip.crop.circle",
            accessibilityDescription: sketching ? "Back to text" : "Sketch on this note"
        )
        sketchButton?.toolTip = sketching ? "Back to text" : "Draw on this note"
    }

    /// Opens the handwriting surface on an ordinary text note, or returns it to
    /// the text editor. The ink is stored in the same sidecar as a drawing note,
    /// so a note can hold text and a sketch at the same time.
    @objc func toggleSketch() {
        guard let note = selectedNote, !note.isCanvas, !note.isDrawing else { return }
        if sketchNoteID == note.id {
            flushDrawingSave(id: note.id)
            sketchNoteID = nil
        } else {
            sketchNoteID = note.id
        }
        needsLayout = true
        selectNote(note.id)
        notesTable.reloadData()
        layoutToolbar()
    }

    private func canvasView(for note: WorkspaceNote) -> WorkspaceScrollView {
        if let existing = canvasViews[note.id] { return existing }
        let scroll = WorkspaceScrollView(frame: detailFrame)
        // Float the canvas as a rounded sheet on the desk, like the other surfaces.
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 14
        scroll.layer?.masksToBounds = true
        scroll.layer?.borderWidth = 0.5
        scroll.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.7).cgColor
        scroll.canvasView.neutralPaper = themeID == .basic
        scroll.canvasView.restore(blocks: note.canvasBlocks, connections: note.connections)
        if note.canvasBlocks.isEmpty {
            let box = scroll.canvasView.addBox(frame: NSRect(x: 420, y: 320, width: 320, height: 240), title: note.title)
            box.noteBody = note.body
        }
        canvasViews[note.id] = scroll
        scroll.canvasView.onCanvasChanged = { [weak self] in self?.saveCanvas(id: note.id) }
        wireCanvasButtons(scroll, id: note.id)
        scroll.frame = detailFrame
        scroll.isHidden = true
        addSubview(scroll)
        // The canvas is created lazily, long after the panels were added, so it
        // would otherwise paint over the Quick Switcher, the find bar and the
        // notices. Put the overlay stack back on top of it.
        raiseOverlaySurfaces()
        return scroll
    }

    /// Re-stacks the floating surfaces above everything else. Called whenever a
    /// view is added late (a canvas) or a panel is shown, so a panel is never
    /// buried under the page it belongs to.
    private func raiseOverlaySurfaces() {
        let ordered = [buttonLayer, savedPill, zoomHUD, lockedNotice, statusNotice,
                       lockCard, findBarGlass, tabShelf, quickSwitcherGlass]
        for surface in ordered where surface.superview === self && !surface.isHidden {
            addSubview(surface, positioned: .above, relativeTo: nil)
        }
    }

    private func saveCanvas(id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }), let canvas = canvasViews[id]?.canvasView else { return }
        notes[index].canvasBlocks = canvas.exportBlocks()
        notes[index].connections = canvas.connections
        notes[index].modified = Date()
        scheduleStoreSave()
    }

    /// Debounced persistence: waits 0.7s after the last ink change before writing.
    private func scheduleDrawingSave(id: UUID) {
        // Cancel any previous pending save for a different note.
        drawingSaveWorkItem?.cancel()
        pendingDrawingSave = id
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingDrawingSave = nil
            self.saveDrawing(id: id)
        }
        drawingSaveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    private func saveDrawing(id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }),
              let dv = drawingViews[id] else { return }
        // A drawing that was erased back to empty must stop loading its old ink.
        guard !dv.isEmpty else {
            if let strokeName = notes[index].drawingStrokeFile {
                DrawingMedia.removeStrokeFile(strokeName)
                notes[index].drawingStrokeFile = nil
            }
            if let previewName = notes[index].drawingPreviewFile {
                DrawingMedia.remove(previewName)
                notes[index].drawingPreviewFile = nil
            }
            notes[index].modified = Date()
            scheduleStoreSave()
            return
        }
        // Flush strokes to sidecar.
        if let strokeName = try? DrawingMedia.storeStrokeData(dv.strokeData, noteID: id) {
            notes[index].drawingStrokeFile = strokeName
        }
        // Render a small preview thumbnail for the list.
        if let thumb = dv.thumbnail(size: NSSize(width: 320, height: 240)) {
            if let previewName = try? DrawingMedia.storePNG(image: thumb, name: "preview-\(id)") {
                notes[index].drawingPreviewFile = previewName
            }
        }
        notes[index].modified = Date()
        scheduleStoreSave()
    }

    /// Force-flush a pending debounce so switching away from a drawing does not
    /// lose uncommitted ink.
    private func flushDrawingSave(id: UUID) {
        drawingSaveWorkItem?.cancel()
        drawingSaveWorkItem = nil
        pendingDrawingSave = nil
        saveDrawing(id: id)
    }

    private func selectNote(_ id: UUID) {
        guard !isSelectingNote else { return }
        isSelectingNote = true
        defer { isSelectingNote = false }
        selectedNoteID = id
        UserDefaults.standard.set(id.uuidString, forKey: Self.noteDefaultsKey)
        if let row = row(for: id), !isSyncingSelection {
            notesTable.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        guard let note = selectedNote else { showEmptyEditor(); return }
        // The shelf is a quick-switch list: selecting from the regular notes
        // list adds that note to the shelf, while selecting an existing shelf
        // item activates it.
        // Trashed notes read-only in the Trash view don't become tabs.
        if !note.isTrashed {
            let newTab = isOpeningInNewTab || (tabState.count > 0 && !tabState.contains(id))
            isOpeningInNewTab = false
            tabState.activate(id, newTab: newTab)
            persistOpenTabs()
            rebuildTabStrip(animated: true)
        }
        // A find bar's ranges belong to the note that was open, so it closes
        // rather than highlighting the same offsets in a different note.
        if !findBarGlass.isHidden { hideFindBar() }
        isUpdatingEditor = true
        titleField.stringValue = note.title
        loadEditorBody(note)
        isUpdatingEditor = false
        setCanvasControlsVisible(note.isCanvas)
        updateStats(for: note)
        updateSketchControl(for: note)
        layoutToolbar()
        // A locked note shows its title and a card, not the editor. The body
        // stays hidden even if the editor still holds it.
        if note.isLocked {
            for (canvasID, view) in canvasViews { view.isHidden = true }
            for view in drawingViews.values { view.isHidden = true }
            pageCard.isHidden = false
            titleField.stringValue = note.title
            titleField.isHidden = false
            editorScroll.isHidden = true
            zoomHUD.isHidden = true
            zoomHUD.removeFromSuperview()
            setCanvasControlsVisible(false)
            setSketchControlVisible(false)
            rebuildButtonLayer()
            rebuildAttachmentStrip()
            updateBacklinks(for: note)
            return
        }
        if note.isDrawing || sketchNoteID == id {
            let sketching = !note.isDrawing
            let dv = drawingView(for: note)
            // A drawing note is its own sheet; a sketch on a text note has to
            // leave the page showing so ink lands on top of the words.
            dv.showsPaper = !sketching
            dv.configure(theme: theme)
            dv.noteIdentity = id
            // A sketch sits on top of the text page, and imported art is a
            // raster, so both stay the size of the pane. A blank drawing note
            // gets a large page that pans and zooms.
            let paneSize = CGSize(width: max(detailBodyFrame.width, 320),
                                  height: max(detailBodyFrame.height, 240))
            if sketching {
                dv.setCanvasSize(paneSize)
            } else if let stored = note.drawingCanvasSize {
                dv.setCanvasSize(CGSize(width: stored.width, height: stored.height))
            } else if note.drawingStrokeFile != nil || note.drawingFile != nil {
                // Authored before pages existed: freeze today's pane geometry so
                // the ink stops sliding when the window is resized.
                dv.setCanvasSize(paneSize)
                if let index = notes.firstIndex(where: { $0.id == id }) {
                    notes[index].drawingCanvasSize = CanvasSize(width: paneSize.width,
                                                                height: paneSize.height)
                }
            } else {
                dv.setCanvasSize(DrawingEditorView.defaultCanvasSize)
            }
            dv.load(strokeData: loadingStrokeData(note), imageFile: note.drawingFile)
            loadedDrawingID = id
            for (canvasID, view) in canvasViews { view.isHidden = true }
            pageCard.isHidden = false
            titleField.isHidden = false
            editorScroll.isHidden = !sketching
            zoomHUD.isHidden = true
            zoomHUD.removeFromSuperview()
            for view in drawingViews.values { view.isHidden = view !== dv }
            dv.isHidden = false
            dv.window?.makeFirstResponder(dv.canvas)
        } else if note.isCanvas {
            let selectedCanvas = canvasView(for: note)
            for (canvasID, view) in canvasViews { view.isHidden = canvasID != id }
            pageCard.isHidden = true
            titleField.isHidden = false
            editorScroll.isHidden = true
            selectedCanvas.isHidden = false
            zoomHUD.isHidden = false
            // Canvas scroll views are added after the HUD, so re-raise it above
            // whichever canvas is on screen; otherwise the HUD is painted under it.
            addSubview(zoomHUD, positioned: .above, relativeTo: nil)
            layoutHUD()
        } else {
            for canvas in canvasViews.values { canvas.isHidden = true }
            for view in drawingViews.values { view.isHidden = true }
            pageCard.isHidden = false
            titleField.isHidden = false
            editorScroll.isHidden = false
            zoomHUD.isHidden = true
            zoomHUD.removeFromSuperview()
        }
        rebuildButtonLayer()
        rebuildAttachmentStrip()
        updateBacklinks(for: note)
    }

    /// Loads a note body into the editor, restoring the real table grid when
    /// the note carries an archived rich body.
    private func loadEditorBody(_ note: WorkspaceNote) {
        if let data = note.richBody,
           let attributed = NoteTable.attributed(fromRTF: data) {
            editor.textStorage?.setAttributedString(attributed)
            if let storage = editor.textStorage {
                editorHasTable = NoteTable.containsTable(in: storage)
            } else {
                editorHasTable = false
            }
        } else {
            editor.string = note.body
            editorHasTable = false
        }
        editor.typingAttributes = defaultEditorAttributes()
    }

    private func showEmptyEditor() {
        selectedNoteID = nil
        tabState.select(id: nil)
        titleField.stringValue = ""
        editor.string = ""
        editorHasTable = false
        pageCard.isHidden = true
        titleField.isHidden = true
        editorScroll.isHidden = true
        zoomHUD.isHidden = true
        setCanvasControlsVisible(false)
        for canvas in canvasViews.values { canvas.isHidden = true }
        for view in drawingViews.values { view.isHidden = true }
        loadedDrawingID = nil
        statsLabel.stringValue = ""
        statsLabel.isHidden = true
        setSketchControlVisible(false)
        rebuildButtonLayer()
        rebuildAttachmentStrip()
        backlinksLabel.stringValue = ""
        backlinksLabel.isHidden = true
    }

    /// Hide the glass as well as its hosted button. Hiding only the button
    /// leaves an empty white control behind in regular note mode.
    private func setCanvasControlsVisible(_ visible: Bool) {
        // In Trash the two canvas circles stay in place (blank) regardless of
        // which trashed note is selected.
        for button in canvasControlButtons {
            button.isHidden = !visible || isTrashFolder
        }
        for surface in canvasControlSurfaces { surface.isHidden = !(visible || isTrashFolder) }
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard row >= 0, row < visibleNotes.count else { return nil }
        let item = NSPasteboardItem()
        item.setString(visibleNotes[row].id.uuidString, forType: Self.noteDragType)
        return item
    }

    // MARK: - Drag and drop

    /// Files dropped on the window: another `.nty` library opens through the
    /// same flow as Finder, images become drawing notes. Notes dragged out of
    /// the list land in whichever folder is under the pointer.
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        dragOperation(for: sender, at: sender.draggingLocation)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        dragOperation(for: sender, at: sender.draggingLocation)
    }

    private func dragOperation(for sender: NSDraggingInfo, at point: NSPoint) -> NSDragOperation {
        if sender.draggingPasteboard.availableType(from: [Self.noteDragType]) != nil {
            return folderPath(at: point) != nil ? .move : []
        }
        guard !isLibraryLocked else { return [] }
        let urls = fileURLs(from: sender)
        return urls.contains { $0.pathExtension.lowercased() == "nty" || isImageFile($0) } ? .copy : []
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        dragOperation(for: sender, at: sender.draggingLocation) != []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let raw = sender.draggingPasteboard.string(forType: Self.noteDragType),
           let id = UUID(uuidString: raw) {
            guard let folder = folderPath(at: sender.draggingLocation) else { return false }
            return moveNote(id: id, to: folder)
        }
        let urls = fileURLs(from: sender)
        guard !urls.isEmpty, !isLibraryLocked else { return false }
        var handled = false
        for url in urls {
            if url.pathExtension.lowercased() == "nty" {
                // Let the drop finish before a modal sheet takes over.
                DispatchQueue.main.async { [weak self] in
                    self?.onOpenLibraryFile?(url)
                }
                handled = true
            } else if isImageFile(url) {
                addDrawingNotes(from: [url])
                handled = true
            }
        }
        return handled
    }

    private func fileURLs(from info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    private func isImageFile(_ url: URL) -> Bool {
        ["png", "jpg", "jpeg", "heic", "tiff", "gif", "bmp"].contains(url.pathExtension.lowercased())
    }

    /// The folder row under a window-space point, using the frames the sidebar
    /// actually laid out rather than hit-testing through the glass.
    private func folderPath(at windowPoint: NSPoint) -> String? {
        guard !folderRows.isEmpty, folderStack.window != nil else { return nil }
        let point = folderStack.convert(windowPoint, from: nil)
        guard folderStack.bounds.contains(point) else { return nil }
        for (index, row) in folderRows.enumerated() {
            if row.frame.insetBy(dx: 0, dy: -2).contains(point), index < folderPaths.count {
                return folderPaths[index]
            }
        }
        return nil
    }

    /// Moves a note into a folder. Trash is the one reserved folder that means
    /// something for a drop; the rest are views, not destinations.
    private func moveNote(id: UUID, to folder: String) -> Bool {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return false }
        if folder == "Trash" {
            notes[index].isTrashed = true
            notes[index].modified = Date()
            rebuildFolderRows()
            notesTable.reloadData()
            save()
            if selectedNoteID == id { showEmptyEditor() }
            return true
        }
        guard folder != "All iCloud", folder != "Quick Notes",
              folder != "Canvas", folder != "Drawings" else { return false }
        notes[index].folder = folder
        notes[index].modified = Date()
        rebuildFolderRows()
        notesTable.reloadData()
        save()
        return true
    }

    func numberOfRows(in tableView: NSTableView) -> Int { listRows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard listRows.indices.contains(row) else { return nil }
        let effectiveTheme = theme.resolved(for: effectiveAppearance)
        guard let note = listRows[row].note else {
            // A quiet heading, the way Notes marks a change of day.
            let cell = NSTableCellView()
            let label = NSTextField(labelWithString: {
                if case .header(let title) = listRows[row] { return title }
                return ""
            }())
            label.font = .systemFont(ofSize: 11, weight: .semibold)
            label.textColor = effectiveTheme.textSecondary
            label.frame = NSRect(x: 12, y: 4, width: listColumnWidth - 24, height: 16)
            cell.addSubview(label)
            cell.setAccessibilityElement(false)
            return cell
        }

        let cell = NoteRowCellView()
        let content = NoteListRowContent(note: note)
        let heading = NSTextField(labelWithString: content.title)
        heading.font = .systemFont(ofSize: 13, weight: .semibold)
        heading.textColor = effectiveTheme.textPrimary

        var rowLabels: [NSTextField] = [heading]
        if let dateText = content.date {
            let date = NSTextField(labelWithString: dateText)
            date.font = .systemFont(ofSize: 11)
            date.textColor = effectiveTheme.textSecondary
            rowLabels.append(date)
        }
        if let previewText = content.preview {
            let preview = NSTextField(labelWithString: previewText)
            preview.font = .systemFont(ofSize: 11)
            preview.textColor = effectiveTheme.textSecondary
            rowLabels.append(preview)
        }
        for label in rowLabels {
            label.translatesAutoresizingMaskIntoConstraints = true
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 1
            label.cell?.lineBreakMode = .byTruncatingTail
            label.cell?.truncatesLastVisibleLine = true
        }
        // Frames are laid out in NoteRowCellView.layout(): the table shifts
        // its cell view right past the row edge, so a cell-relative width
        // still let the ellipsis land on the selection card's border.
        cell.hasPin = note.isPinned
        cell.labels = rowLabels
        if note.isLocked {
            let lock = NSImageView()
            lock.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Locked note")
            lock.contentTintColor = effectiveTheme.textSecondary
            lock.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            lock.imageScaling = .scaleProportionallyDown
            lock.setAccessibilityLabel("Locked note")
            cell.lockView = lock
        }
        // Color label dot on the left side of the row.
        if note.noteColor != .none {
            let dot = NSView(frame: NSRect(x: 4, y: 26, width: 8, height: 8))
            // Without this the view has no layer and the dot drew nothing at all.
            dot.wantsLayer = true
            dot.layer?.backgroundColor = note.noteColor.nsColor.cgColor
            dot.layer?.cornerRadius = 4
            cell.addSubview(dot)
        }
        if note.isPinned {
            let pin = NSImageView()
            pin.image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: "Pinned")
            pin.contentTintColor = effectiveTheme.accentColor
            pin.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            cell.pinView = pin
        }
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = notesTable.selectedRow
        guard listRows.indices.contains(row), let note = listRows[row].note else { return }
        isSyncingSelection = true
        selectNote(note.id)
        isSyncingSelection = false
    }

    /// Every selected note, in list order. Falls back to the open note so a
    /// toolbar action with no table focus still has a target.
    var selectedNoteIDs: [UUID] {
        let ids = notesTable.selectedRowIndexes.compactMap { row -> UUID? in
            guard listRows.indices.contains(row) else { return nil }
            return listRows[row].note?.id
        }
        if ids.isEmpty, let id = selectedNoteID { return [id] }
        return ids
    }

    /// Headings are labels, not rows: clicking one must not clear the selection
    /// on the note underneath.
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        listRows.indices.contains(row) && listRows[row].note != nil
    }

    /// Headings are a slim band; notes keep the standard row height.
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        listRows.indices.contains(row) && listRows[row].note == nil ? 26 : 72
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let effectiveTheme = theme.resolved(for: effectiveAppearance)
        return CozyTableRowView(accentColor: effectiveTheme.accentColor, selectionHighlight: effectiveTheme.selectionHighlight)
    }

    func textDidChange(_ notification: Notification) {
        guard !isUpdatingEditor, let id = selectedNoteID, let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].body = editor.string
        if editorHasTable, let storage = editor.textStorage {
            if editor.string.isEmpty {
                editorHasTable = false
                notes[index].richBody = nil
            } else if NoteTable.containsTable(in: storage) {
                notes[index].richBody = NoteTable.rtf(from: storage)
            } else {
                // The member deleted the whole table; drop back to a plain note.
                editorHasTable = false
                notes[index].richBody = nil
            }
        }
        notes[index].modified = Date()
        updateStats(for: notes[index])
        scheduleStoreSave()
        // Ranges shift as text is typed, so an open find bar recomputes instead
        // of highlighting whatever now sits at the old offsets.
        if !findBarGlass.isHidden, !findBar.query.isEmpty {
            refreshFind(for: findBar.query, caseSensitive: findBar.isCaseSensitive, moveToFirst: false)
        }
    }

    func textDidEndEditing(_ notification: Notification) {
        // Ending an edit is delivered while AppKit is still tearing down the
        // field editor. Rebuilding the note UI synchronously here can reach a
        // half-destroyed editor (the ⌘. crash), so hop to the next turn.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.notesTable.reloadData()
            if let id = self.selectedNoteID { self.selectNote(id) }
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        // Typing in the toolbar search filters the list; only the title field
        // feeds text back into the note.
        if let field = notification.object as? NSTextField, field === searchField {
            searchChanged()
            return
        }
        guard !isUpdatingEditor, let id = selectedNoteID, let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].title = titleField.stringValue
        notes[index].modified = Date()
        if notes[index].isCanvas, let firstCard = canvasViews[id]?.canvasView.cards.first?.1 {
            firstCard.title = titleField.stringValue
        }
        scheduleStoreSave()
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        if let field = notification.object as? NSTextField, field === searchField { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.notesTable.reloadData()
            if let id = self.selectedNoteID { self.selectNote(id) }
        }
    }

    /// ⌘. is AppKit's cancel. Without an override it falls through to the
    /// default responder while the inline editor is live; end the edit on the
    /// next turn instead so the field editor is never rebuilt mid-teardown.
    override func cancelOperation(_ sender: Any?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.window?.firstResponder is NSTextView {
                self.window?.makeFirstResponder(nil)
            }
        }
    }


    private var storeURL: URL { NoteStore.shared.storeURL }

    private func load() {
        isRestoring = true
        defer { isRestoring = false }
        if let saved = NoteStore.shared.load() {
            notes = saved.notes
            folders = saved.folders
            savedSearches = saved.savedSearches
            isLibraryLocked = false
        } else if NoteStore.shared.storeIsLocked {
            // The file is here but its key is not. Show an empty, read-only
            // library rather than seeding starters over data we cannot open.
            isLibraryLocked = true
            notes = []
            folders = ["Notes"]
        } else {
            // First run: seed the workspace with a couple of starter notes.
            notes = [
                WorkspaceNote(title: "Welcome to Notesy", body: "Your notes live here. Create folders, write freely, and switch to Canvas when you want to arrange ideas spatially.", folder: "Notes"),
                WorkspaceNote(title: "A note can be more than text", body: "Use the toolbar to add checklist items, tables, and attachments. Your edits save automatically on this Mac.", folder: "Notes")
            ]
        }
    }

    /// Loads the store one run-loop turn after the view is built, so the
    /// window is on screen before the keychain is touched. A keychain that
    /// hesitates now costs an empty note list for a moment instead of a
    /// launch that never paints.
    private func loadAfterFirstPaint() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Drawings that a previous build kept beside the store move into
            // the cache first, so the next save embeds them in Notes.nty.
            DrawingMedia.migrateLegacyFiles()
            self.load()
            self.repairFeatureCanvasLayoutIfNeeded()
            self.applyTrashRetention()
            SpotlightIndex.update(notes: self.notes, force: true)
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_SPOTLIGHT"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    SpotlightIndex.reportIndexedCount { count in
                        FileHandle.standardError.write(Data("spotlight query: \(count) items\n".utf8))
                    }
                }
            }
            self.restoreLastFolder()
            self.rebuildFolderRows()
            self.notesTable.reloadData()
            self.restoreOpenTabs()
            self.selectRememberedNote()
            // Debug seam: tick the first checklist box through the same path a
            // click takes, so the toggle can be proven without gestures.
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_CHECKLIST"] != nil,
               let note = self.notes.first(where: { $0.body.contains("☐") || $0.body.contains("[ ]") }) {
                self.selectNote(note.id)
                let text = self.editor.string as NSString
                let box = text.range(of: "☐")
                if box.location != NSNotFound {
                    self.editor.toggleChecklist(atCharacter: box.location)
                }
            }
            // Debug seam: restore the newest note in the newest snapshot, the
            // same call the picker makes after the alert.
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_RESTORE"] != nil {
                let folder = NoteStore.shared.backupsURL
                let names = LibraryBackup.sorted((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
                if let newest = names.first,
                   let inspected = NoteStore.shared.inspect(url: folder.appendingPathComponent(newest)),
                   let note = inspected.saved.notes.first(where: { !$0.isTrashed }) {
                    let date = newest
                        .replacingOccurrences(of: LibraryBackup.filePrefix, with: "")
                        .replacingOccurrences(of: LibraryBackup.fileSuffix, with: "")
                    self.insertRestored(note, assets: inspected.envelope.assets, date: date)
                }
            }
            // Debug seam: lock the first unlocked note, the way the menu item would.
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_LOCK"] != nil,
               let index = notes.firstIndex(where: { !$0.isLocked }) {
                notes[index].isLocked = true
                notesTable.reloadData()
                selectNote(notes[index].id)
                save()
            }
            // Debug seam: unlock the first locked note (tests LA without prompting).
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_UNLOCK"] != nil,
               let index = notes.firstIndex(where: { $0.isLocked }) {
                notes[index].isLocked = false
                notesTable.reloadData()
                selectNote(notes[index].id)
                save()
            }
            // Debug seam: run a bulk action over the first three notes, the way
            // a shift-click selection then a menu command would.
            if let bulk = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_BULK"] {
                let rows = IndexSet(self.listRows.enumerated()
                    .filter { $0.element.note != nil }
                    .prefix(3)
                    .map(\.offset))
                self.notesTable.selectRowIndexes(rows, byExtendingSelection: false)
                switch bulk {
                case "trash": self.deleteSelectedNote()
                case "duplicate": self.duplicateSelectedNote()
                case "pin": self.togglePinForSelectedNote()
                case let command where command.hasPrefix("move:"):
                    let folder = String(command.dropFirst(5))
                    self.isBatchingSave = true
                    for id in self.selectedNoteIDs {
                        if let index = self.notes.firstIndex(where: { $0.id == id }) {
                            self.notes[index].folder = folder
                        }
                    }
                    self.isBatchingSave = false
                    self.rebuildFolderRows()
                    self.notesTable.reloadData()
                    self.save()
                default: break
                }
            }
            self.debugExportCanvasIfRequested()
            self.debugImageCardIfRequested()
            // Debug seam: follow a `[[link]]` by title, the same call a click makes.
            if let title = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_LINK"] {
                self.openNote(titled: title)
            }
            // Debug seam: type into the search field so `#tag` filtering can be
            // captured without keystrokes.
            if let text = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_SEARCH"] {
                self.searchField.stringValue = text
                self.searchChanged()
            }

            // Debug seam: pin, list or clear saved searches without driving the
            // context menus, which cannot be opened on a locked screen.
            if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_SAVED_SEARCH"] {
                if raw == "report" {
                    let lines = self.savedSearches.map { "\($0.name)=\($0.query)" }.joined(separator: " | ")
                    NSLog("saved search report: %@", lines.isEmpty ? "(none)" : lines)
                } else if raw.hasPrefix("select|") {
                    // Runs a pinned search exactly as clicking its row does, so
                    // the whole-library scope can be checked without a click.
                    let name = String(raw.dropFirst("select|".count))
                    if let search = self.savedSearches.first(where: { $0.name == name }) {
                        self.activeTag = nil
                        self.activeSavedSearchID = search.id
                        self.query = search.query
                        self.searchField.stringValue = search.query
                        self.folderHeader.stringValue = search.name
                        self.rebuildFolderRows()
                        self.notesTable.reloadData()
                        NSLog("saved search: ran %@ while folder %@ -> %d visible (header %@)",
                              search.query, self.selectedFolder, self.visibleNotes.count, self.folderHeader.stringValue)
                    } else {
                        NSLog("saved search: no search named %@", name)
                    }
                } else if raw == "clear" {
                    self.savedSearches = []
                    self.rebuildFolderRows()
                    self.notesTable.reloadData()
                    NSLog("saved search: cleared")
                } else {
                    let parts = raw.components(separatedBy: "|")
                    let name = parts.first ?? raw
                    let query = parts.count > 1 ? parts[1] : raw
                    self.savedSearches.append(SavedSearch(name: name, query: query))
                    self.rebuildFolderRows()
                    self.notesTable.reloadData()
                    NSLog("saved search: added %@ -> %@ (%d total)", name, query, self.savedSearches.count)
                }
            }
            // Debug seam for find-and-replace and the outline: drives the same
            // code paths as the menus, which cannot be clicked on a locked screen.
            if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_FIND"] {
                // `Note title@@query|replacement` targets one note; without the
                // `@@` prefix the first note containing the query is used.
                let spec = raw.components(separatedBy: "@@")
                let body = spec.last ?? raw
                let wantedTitle = spec.count > 1 ? spec.first : nil
                let parts = body.components(separatedBy: "|")
                let query = parts.first ?? body
                let replacement: String? = parts.count > 1 ? parts[1] : nil
                let target = wantedTitle.flatMap { title in
                    self.notes.first(where: { $0.title == title })
                } ?? self.notes.first(where: {
                    !$0.isCanvas && !$0.isDrawing && !$0.isLocked && $0.body.contains(query)
                })
                if let target {
                    self.selectNote(target.id)
                    let before = (self.editor.string as NSString).length
                    self.showFindInNote()
                    self.findBar.prepare(query: query, showsReplace: replacement != nil)
                    self.refreshFind(for: query, caseSensitive: false, moveToFirst: true)
                    NSLog("find: %@ -> %d matches in %d chars (note: %@)",
                          query, self.findMatches.count, before, target.title)
                    if let replacement {
                        self.replaceAllMatches(with: replacement)
                        NSLog("find: replace all with %@ -> %d matches left, %d chars now",
                              replacement, self.findMatches.count, (self.editor.string as NSString).length)
                    } else if let rawSteps = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_FIND_STEPS"],
                              let steps = Int(rawSteps), steps > 0 {
                        // Walk the matches so the wrap-around and the "n of m"
                        // counter are exercised, not just the first hit.
                        for _ in 0..<steps { self.stepFind(forward: true) }
                        NSLog("find: after %d next -> showing %d of %d", steps,
                              self.findMatchIndex + 1, self.findMatches.count)
                    }
                } else {
                    NSLog("find: no note contains %@", query)
                }
            }
            if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_OUTLINE"] {
                let title = raw == "1" ? nil : raw
                if let target = self.notes.first(where: { note in
                    !note.isCanvas && !note.isDrawing && (title == nil ? !note.body.isEmpty : note.title == title)
                }) {
                    self.selectNote(target.id)
                    let headings = NoteOutline.headings(in: target.body)
                    let described = headings.map { "\($0.level):\($0.title)" }.joined(separator: " | ")
                    NSLog("outline: %@ -> %d headings: %@", target.title, headings.count,
                          described.isEmpty ? "(none)" : described)
                }
            }
            // Debug seam: open the Quick Switcher with a typed query, so the
            // panel can be inspected without keystrokes.
            if let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_QUICK"] {
                if let canvasNote = self.notes.first(where: { $0.isCanvas }) {
                    self.selectNote(canvasNote.id)
                }
                self.showQuickSwitcher()
                self.quickSwitcher.searchField.stringValue = raw
                self.quickSwitcher.debugSearch(raw)
                NSLog("quick: query %@ -> %d results, panel %@, glass hidden=%d",
                      raw, self.quickSwitcher.tableView.numberOfRows,
                      NSStringFromRect(self.quickSwitcherGlass.frame),
                      self.quickSwitcherGlass.isHidden ? 1 : 0)
                NSLog("quick: selected %@ canvas=%d, canvases=%d",
                      self.selectedNote?.title ?? "(none)",
                      self.selectedNote?.isCanvas == true ? 1 : 0,
                      self.canvasViews.count)
                let order = self.subviews.enumerated().map { "\($0.offset):\(String(describing: type(of: $0.element)))" }
                NSLog("quick: subview order %@", order.joined(separator: " | "))
            }
            // Debug seam for the duplicate/copy/paste round trip, which cannot
            // be driven by keystrokes on a locked screen. It does overwrite the
            // clipboard, so it is opt-in only.
            if let dupHook = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_DUPLICATE"] {
                // `drawing` picks the first drawing so the file-copy path runs.
                let target = dupHook == "drawing"
                    ? (self.notes.first(where: { $0.isDrawing && ($0.drawingFile != nil || $0.drawingStrokeFile != nil) })
                        ?? self.notes.first(where: { $0.isDrawing }))
                    : self.visibleNotes.first
                if let target {
                    self.selectNote(target.id)
                    self.duplicateSelectedNote()
                    if dupHook != "drawing" {
                        self.copy(nil)
                        self.paste(nil)
                    }
                }
            }
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_FEATURE_CANVAS"] != nil {
                createFeatureCanvas()
            }
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_NEW_DRAWING"] != nil {
                self.newDrawing()
                if let id = self.selectedNoteID, let dv = self.drawingViews[id] {
                    NSLog("drawing page=%.0fx%.0f viewport=%.0fx%.0f",
                          dv.canvasSize.width, dv.canvasSize.height,
                          dv.bounds.width, dv.bounds.height)
                }
            }
            // Debug seam: prove a drawing page pans and zooms, then report the
            // geometry a gesture would have produced.
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_DRAWING_SCROLL"] != nil {
                // A fresh drawing note, so the page is bigger than the window.
                self.newDrawing()
                self.window?.contentView?.layoutSubtreeIfNeeded()
                if let id = self.selectedNoteID, let dv = self.drawingViews[id] {
                    NSLog("drawing scroll before: %@", dv.debugScrollReport())
                    dv.debugScroll(to: NSPoint(x: 500, y: 900), magnification: 2)
                    self.window?.contentView?.layoutSubtreeIfNeeded()
                    NSLog("drawing scroll after: %@", dv.debugScrollReport())
                }
            }
            // Debug seam: seed buttons, either on a note or on a canvas card,
            // so both surfaces can be captured without the editor dialog.
            if let hook = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_BUTTONS"] {
                if hook == "report" {
                    let report = self.notes.filter { !$0.buttons.isEmpty }.map { note -> String in
                        let summary = note.buttons.map { button -> String in
                            let position = button.position.map { "\(Int($0.x)),\(Int($0.y))" } ?? "none"
                            let size = button.size.map { "\(Int($0.width))x\(Int($0.height))" } ?? "none"
                            return "\(button.title)[\(position) \(size) \(button.colorHex ?? "accent")]"
                        }.joined(separator: " | ")
                        return "\(note.title): \(summary)"
                    }
                    for line in report { NSLog("buttons report: %@", line) }
                } else if hook == "canvas", let canvasNote = self.notes.first(where: { $0.isCanvas }) {
                    self.prepareListForNewNote()
                    self.selectNote(canvasNote.id)
                    let canvas = self.canvasView(for: canvasNote)
                    _ = canvas.canvasView.addButtonCard(button: NoteButton(
                        title: "Quick Switcher",
                        kind: .command,
                        target: ButtonCommand.quickSwitcher.rawValue))
                    self.saveCanvas(id: canvasNote.id)
                    NSLog("buttons: canvas cards=%d", canvas.canvasView.cards.count)
                } else {
                    let demo = WorkspaceNote(
                        title: "Button Demo",
                        body: "Buttons sit above this line. Click one to run it.\n\nRight-click a button to edit or remove it. Add another with Edit ▸ Insert Button… (⇧⌘B).",
                        folder: self.selectedFolder,
                        buttons: [NoteButton(title: "Open Features", kind: .note, target: "Notesy Features",
                                             position: CanvasPoint(x: 40, y: 36),
                                             size: CanvasSize(width: 210, height: 46),
                                             colorHex: "#E5484D"),
                                  NoteButton(title: "Notesy Website", kind: .url, target: "https://example.com",
                                             position: CanvasPoint(x: 64, y: 116),
                                             size: CanvasSize(width: 178, height: 34),
                                             colorHex: "#3E63DD"),
                                  NoteButton(title: "New Drawing", kind: .command, target: ButtonCommand.newDrawing.rawValue,
                                             position: CanvasPoint(x: 330, y: 62),
                                             size: CanvasSize(width: 152, height: 64),
                                             colorHex: "#30A46C")])
                    self.notes.insert(demo, at: 0)
                    self.rebuildFolderRows()
                    self.notesTable.reloadData()
                    self.selectNote(demo.id)
                    self.save()
                    NSLog("buttons: note buttons=%d", demo.buttons.count)
                }
            }
            // Debug seam: drag and resize a seeded button, then report the
            // geometry that got persisted.
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_BUTTON_DRAG"] != nil {
                self.window?.contentView?.layoutSubtreeIfNeeded()
                if let chip = self.buttonChips.first {
                    NSLog("button drag: before frame=%@ stored=%@",
                          NSStringFromRect(chip.frame),
                          chip.button.position.map { "\(Int($0.x)),\(Int($0.y))" } ?? "none")
                    chip.debugDrag(by: CGSize(width: -140, height: 120),
                                   resizeBy: CGSize(width: 90, height: 26))
                    NSLog("button drag: after frame=%@", NSStringFromRect(chip.frame))
                    self.save()
                    if let stored = self.selectedNote?.buttons.first(where: { $0.id == chip.button.id }) {
                        NSLog("button drag: stored position=%@ size=%@",
                              stored.position.map { "\(Int($0.x)),\(Int($0.y))" } ?? "none",
                              stored.size.map { "\(Int($0.width))x\(Int($0.height))" } ?? "none")
                    }
                }
            }
            // Debug seam: press a seeded button through AppKit's own click path.
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_BUTTON_CLICK"] != nil {
                if let chip = self.buttonChips.first {
                    NSLog("button click: chip=%@ before=%@", chip.button.title, self.selectedNote?.title ?? "none")
                    chip.debugClick()
                    NSLog("button click: after=%@", self.selectedNote?.title ?? "none")
                } else if let note = self.notes.first(where: { $0.isCanvas }) {
                    self.selectNote(note.id)
                    let card = self.canvasView(for: note).canvasView.cards.first { $0.1.button != nil }
                    NSLog("button click: card=%@", card?.1.button?.title ?? "none")
                    card?.1.debugClickButton()
                    NSLog("button click: quick switcher visible=%d", self.quickSwitcherGlass.isHidden ? 0 : 1)
                }
            }
            if let colorName = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_COLOR"],
               let color = NoteColor(rawValue: colorName),
               let index = self.notes.firstIndex(where: { $0.title == "Notesy Features" }) ?? self.notes.indices.first {
                // Debug seam for the list-row color dot; never set in normal use.
                self.notes[index].noteColor = color
                self.notesTable.reloadData()
                self.save()
            }
            if ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_EDIT"] != nil,
               let index = self.notes.indices.first {
                // Debug seam for the end-to-end save test; never set in normal use.
                self.notes[index].body += " ✎"
                self.notes[index].modified = Date()
                self.loadEditorBody(self.notes[index])
                self.save()
            }
            if self.isLibraryLocked {
                self.showLockedNotice()
            } else {
                self.offerNewerConflictCopy()
                self.applySimulatedNoticeIfNeeded()
            }
        }
    }

    /// Screenshot hook: render a notice (or the saved pill) without waiting for
    /// a disk to fill up or a second Mac to write. Never shown in normal use.
    private func applySimulatedNoticeIfNeeded() {
        guard let kind = ProcessInfo.processInfo.environment["CANVASNOTES_SIMULATE_NOTICE"]?.lowercased() else { return }
        switch kind {
        case "save-failure":
            showStatus(.saveFailure,
                       text: "Your last change could not be saved. The disk is full. Notes.nty on disk is unchanged.",
                       primaryTitle: "Try Again", primary: {},
                       secondaryTitle: "Dismiss", secondary: nil)
        case "disk-newer":
            showStatus(.diskNewer,
                       text: "Notes.nty changed after this window opened and now holds newer notes. Notesy did not overwrite them.",
                       primaryTitle: "Load Newer", primary: {},
                       secondaryTitle: "Keep Mine", secondary: {})
        case "conflict":
            showStatus(.conflict,
                       text: "iCloud left a second copy of your library (“Notes 2.nty”) with notes newer than the ones open here. Merging keeps both sides.",
                       primaryTitle: "Merge Copy", primary: {},
                       secondaryTitle: "Later", secondary: nil)
        case "saved":
            savedPill.isHidden = false
            savedPill.alphaValue = 1
        default:
            break
        }
    }

    /// Reopens the folder and note the member was in last time. A saved note
    /// that no longer exists falls back to the first note in view.
    private func restoreLastFolder() {
        guard let saved = UserDefaults.standard.string(forKey: Self.folderDefaultsKey),
              saved != selectedFolder,
              Self.reservedFolders.contains(saved) || folders.contains(saved) || saved == "All iCloud" else { return }
        selectedFolder = saved
        folderHeader.stringValue = folderDisplayName(saved)
    }

    private func selectRememberedNote() {
        if let raw = UserDefaults.standard.string(forKey: Self.noteDefaultsKey),
           let id = UUID(uuidString: raw),
           visibleNotes.contains(where: { $0.id == id }) {
            selectNote(id)
            return
        }
        if let first = visibleNotes.first {
            selectNote(first.id)
        } else {
            showEmptyEditor()
        }
    }

    /// Re-reads the library from disk and rebuilds the UI around it. Used after
    /// an import, after loading a newer file, and after merging a copy.
    func reloadFromStore() {
        let folder = selectedFolder
        let noteID = selectedNoteID
        load()
        applyTrashRetention()
        rebuildFolderRows()
        notesTable.reloadData()
        if Self.reservedFolders.contains(folder) || folders.contains(folder) {
            selectedFolder = folder
            folderHeader.stringValue = folderDisplayName(folder)
        }
        if let noteID, visibleNotes.contains(where: { $0.id == noteID }) {
            selectNote(noteID)
        } else if let first = visibleNotes.first {
            selectNote(first.id)
        } else {
            showEmptyEditor()
        }
        rebuildTabStrip(animated: false)
        if isLibraryLocked {
            showLockedNotice()
        } else {
            lockedNotice.isHidden = true
        }
    }

    /// iCloud writes a second file when two Macs save at once. If that copy has
    /// notes newer than the ones open here, say so instead of ignoring it.
    private func offerNewerConflictCopy() {
        guard !isLibraryLocked, let currentNewest = LibraryMerge.newestModified(in: notes) else { return }
        for url in NoteStore.shared.conflictCopyURLs().prefix(8) {
            guard let (saved, _) = NoteStore.shared.inspect(url: url),
                  let newest = LibraryMerge.newestModified(in: saved.notes),
                  newest > currentNewest else { continue }
            let name = url.lastPathComponent
            showStatus(.conflict,
                       text: "iCloud left a second copy of your library (“\(name)”) with notes newer than the ones open here. Merging keeps both sides.",
                       primaryTitle: "Merge Copy",
                       primary: { [weak self] in self?.mergeConflictCopy(url) },
                       secondaryTitle: "Later",
                       secondary: nil)
            return
        }
    }

    private func mergeConflictCopy(_ url: URL) {
        guard let (incoming, _) = NoteStore.shared.inspect(url: url) else {
            hideStatus()
            return
        }
        let before = notes.count
        NoteStore.shared.backupNow(reason: "before-merge")
        let merged = LibraryMerge.merge(local: SavedNotes(notes: notes, folders: folders, savedSearches: savedSearches), incoming: incoming)
        isBatchingSave = true
        notes = merged.notes
        folders = merged.folders
        isBatchingSave = false
        let result = NoteStore.shared.save(SavedNotes(notes: notes, folders: folders, savedSearches: savedSearches),
                                           mode: .machine, password: nil, force: true)
        archiveConflictCopy(url)
        hideStatus()
        reloadFromStore()
        switch result {
        case .failed:
            handleSaveResult(result)
        default:
            showStatus(.none,
                       text: "Merged \(merged.notes.count - before) notes from “\(url.lastPathComponent)”. Both copies are now in this library.",
                       primaryTitle: nil,
                       primary: nil,
                       secondaryTitle: "OK",
                       secondary: nil)
        }
    }

    /// Keeps the merged copy in the backup folder so it is not offered again,
    /// without deleting a file the member might still want.
    private func archiveConflictCopy(_ url: URL) {
        let manager = FileManager.default
        try? manager.createDirectory(at: NoteStore.shared.backupsURL, withIntermediateDirectories: true)
        let name = url.deletingPathExtension().lastPathComponent + "-merged.nty"
        let destination = NoteStore.shared.backupsURL.appendingPathComponent(name)
        try? manager.removeItem(at: destination)
        try? manager.moveItem(at: url, to: destination)
    }

    /// Explains a locked library inline. Shows the migration button only when
    /// a keychain key exists that could open the store.
    private func showLockedNotice() {
        guard isLibraryLocked else {
            lockedNotice.isHidden = true
            return
        }
        // Nothing in the editor can be searched or jumped to while the library
        // is locked, and the strip would sit on top of the notice.
        if !findBarGlass.isHidden { hideFindBar() }
        let canAdopt = NoteStore.shared.canAdoptKeychainKey
        lockedNoticeButton.title = canAdopt ? "Move Key" : "Try Again"
        lockedNoticeLabel.stringValue = canAdopt
            ? "Your library is locked. Notes.nty was left untouched: its key is still in your login keychain and macOS did not release it. Move the key onto this Mac to open the notes."
            : "Your library is locked. Notes.nty was left untouched because the key that opens it is not available on this Mac. Import an encrypted backup to restore it."
        lockedNotice.isHidden = false
        raiseOverlaySurfaces()
        needsLayout = true
    }

    @objc private func unlockLibraryTapped() {
        if NoteStore.shared.canAdoptKeychainKey {
            lockedNoticeButton.isEnabled = false
            NoteStore.shared.adoptKeychainKey { [weak self] success in
                guard let self else { return }
                self.lockedNoticeButton.isEnabled = true
                self.reloadAfterUnlock()
                guard !success, self.isLibraryLocked else { return }
                self.lockedNoticeLabel.stringValue = "The keychain did not give up a key that opens Notes.nty, so the library was not changed. Import an encrypted backup from Settings → Library & Backup if you have one."
            }
        } else {
            reloadAfterUnlock()
        }
    }

    private func reloadAfterUnlock() {
        load()
        rebuildFolderRows()
        notesTable.reloadData()
        if let first = visibleNotes.first {
            selectNote(first.id)
            lockedNotice.isHidden = true
        } else {
            showEmptyEditor()
            showLockedNotice()
        }
    }

    /// Migration: pull in the user's notes from the previous app's store so
    /// nothing is lost when the file format changes. The old store is still
    /// readable (unencrypted JSON), and NoteStore.load() already walks the
    /// legacy paths.
    private func migrateFromOldStore() -> SavedNotes? {
        NoteStore.shared.load()
    }

    /// Coalesces in-place note edits into one atomic store write. Mutating
    /// `notes[index]` does not fire `notes`'s `didSet`, so typing a note body
    /// or title never reached disk until an unrelated structural change.
    private func scheduleStoreSave() {
        guard !isRestoring, !isBatchingSave else { return }
        storeSaveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.storeSaveWorkItem = nil
            self?.save()
        }
        storeSaveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Writes everything pending: used when the app quits or the window closes.
    @discardableResult
    func flushPendingSaves() -> StoreSaveResult? {
        storeSaveWorkItem?.cancel()
        storeSaveWorkItem = nil
        drawingSaveWorkItem?.cancel()
        drawingSaveWorkItem = nil
        if let id = pendingDrawingSave {
            pendingDrawingSave = nil
            saveDrawing(id: id)
        }
        return save()
    }

    /// ⌘S: flush, and say so when the write actually landed.
    func saveNow() {
        guard !isLibraryLocked else { return }
        let result = flushPendingSaves()
        switch result {
        case .written, .unchanged:
            flashSaved()
        default:
            break
        }
    }

    @discardableResult
    private func save() -> StoreSaveResult? {
        guard !isRestoring, !isBatchingSave, !isLibraryLocked, isViewLoaded else { return nil }
        let result = NoteStore.shared.save(SavedNotes(notes: notes, folders: folders, savedSearches: savedSearches))
        if case .written = result { SpotlightIndex.update(notes: notes) }
        handleSaveResult(result)
        return result
    }

    /// Turns a write result into something the member can see. Silent failure
    /// is how a full disk eats an afternoon of notes.
    private func handleSaveResult(_ result: StoreSaveResult) {
        switch result {
        case .written, .unchanged:
            if statusKind == .saveFailure || statusKind == .diskNewer { hideStatus() }
        case .failed(let reason):
            showStatus(.saveFailure,
                       text: "Your last change could not be saved. \(reason) Notes.nty on disk is unchanged.",
                       primaryTitle: "Try Again",
                       primary: { [weak self] in self?.save() },
                       secondaryTitle: "Dismiss",
                       secondary: nil)
        case .newerOnDisk:
            showStatus(.diskNewer,
                       text: "Notes.nty changed after this window opened and now holds newer notes. Notesy did not overwrite them.",
                       primaryTitle: "Load Newer",
                       primary: { [weak self] in self?.reloadFromStore() },
                       secondaryTitle: "Keep Mine",
                       secondary: { [weak self] in self?.forceSave() })
        }
    }

    /// Writes even when the file on disk looks newer. Only reached from the
    /// notice's explicit "Keep Mine", never from autosave.
    private func forceSave() {
        guard !isRestoring, !isBatchingSave, !isLibraryLocked, isViewLoaded else { return }
        handleSaveResult(NoteStore.shared.save(SavedNotes(notes: notes, folders: folders, savedSearches: savedSearches),
                                               mode: .machine, password: nil, force: true))
    }

    /// True once this view is actually inside a window. Before that, `save()`
    /// would write an empty store back over the file we just loaded.
    private var isViewLoaded: Bool { window != nil }

    // MARK: - Public menu actions

    func newCanvas() {
        if ["All iCloud", "Canvas", "Drawings"].contains(selectedFolder) {
            selectedFolder = "Notes"
            folderHeader.stringValue = folderDisplayName(selectedFolder)
            rebuildFolderRows()
        }
        let note = WorkspaceNote(title: "New Canvas", body: "", folder: selectedFolder, isCanvas: true)
        notes.append(note)
        notesTable.reloadData()
        selectNote(note.id)
    }

    @objc func showFindPanel() {
        window?.makeFirstResponder(searchField)
    }

    // MARK: - Find in note

    /// ⌥⌘F. The selection seeds the query, the way every native find does.
    @objc func showFindInNote() {
        presentFindBar(showsReplace: false)
    }

    /// ⇧⌥⌘F.
    @objc func showFindAndReplace() {
        presentFindBar(showsReplace: true)
    }

    @objc func findNextMatch() {
        guard !findBarGlass.isHidden else { presentFindBar(showsReplace: false); return }
        stepFind(forward: true)
    }

    @objc func findPreviousMatch() {
        guard !findBarGlass.isHidden else { presentFindBar(showsReplace: false); return }
        stepFind(forward: false)
    }

    private func presentFindBar(showsReplace: Bool) {
        guard let note = selectedNote, !note.isCanvas, !note.isDrawing else {
            NSSound.beep()
            return
        }
        let selection = editor.selectedRange()
        let source = editor.string as NSString
        var seed = ""
        if selection.length > 0, selection.length <= 120,
           NSMaxRange(selection) <= source.length {
            let selected = source.substring(with: selection)
            // A multi-line selection is not a query anyone meant to type.
            if !selected.contains("\n") { seed = selected }
        }
        if seed.isEmpty { seed = findBar.query }
        findBar.prepare(query: seed, showsReplace: showsReplace)
        findBar.isHidden = false
        findBarGlass.isHidden = false
        addSubview(findBarGlass, positioned: .above, relativeTo: nil)
        // Fade the strip in over the page so it does not pop.
        findBarGlass.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
            context.allowsImplicitAnimation = true
            findBarGlass.animator().alphaValue = 1
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
        findBar.focusQuery()
        refreshFind(for: findBar.query, caseSensitive: findBar.isCaseSensitive, moveToFirst: true)
    }

    private func hideFindBar() {
        guard !findBarGlass.isHidden else { return }
        findBar.isHidden = true
        clearFindHighlights()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.7, 0.5)
            context.allowsImplicitAnimation = true
            findBarGlass.animator().alphaValue = 0
            needsLayout = true
            layoutSubtreeIfNeeded()
        } completionHandler: { [weak self] in
            DispatchQueue.main.async { [weak self] in
                self?.findBarGlass.isHidden = true
                self?.findBarGlass.alphaValue = 1
                if let note = self?.selectedNote, !note.isLocked, !note.isCanvas, !note.isDrawing {
                    self?.window?.makeFirstResponder(self!.editor)
                }
            }
        }
    }

    private func clearFindHighlights() {
        findMatches = []
        findMatchIndex = 0
        let whole = NSRange(location: 0, length: (editor.string as NSString).length)
        if whole.length > 0, let layout = editor.layoutManager {
            layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)
        }
        findBar.updateStatus("")
    }

    /// Recomputes every match and paints them. `moveToFirst` scrolls to the
    /// match nearest the caret, which is what a typed query should do.
    private func refreshFind(for query: String, caseSensitive: Bool, moveToFirst: Bool) {
        findMatches = NoteFind.ranges(in: editor.string, query: query, caseSensitive: caseSensitive)
        guard !findMatches.isEmpty else {
            findMatchIndex = 0
            let whole = NSRange(location: 0, length: (editor.string as NSString).length)
            if whole.length > 0, let layout = editor.layoutManager {
                layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)
            }
            findBar.updateStatus(query.isEmpty ? "" : "No matches")
            return
        }
        let caret = editor.selectedRange().location
        findMatchIndex = findMatches.firstIndex { $0.location >= caret } ?? 0
        paintFindHighlights()
        if moveToFirst { scrollToCurrentMatch() }
    }

    private func paintFindHighlights() {
        let whole = NSRange(location: 0, length: (editor.string as NSString).length)
        guard let layout = editor.layoutManager, whole.length > 0 else { return }
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)
        // The page is cream paper, so a wash of the accent (itself pale amber)
        // reads as nothing. A saturated highlight is what people expect from a
        // find bar, and it stays legible in dark appearance too.
        for (index, match) in findMatches.enumerated() {
            let isCurrent = index == findMatchIndex
            let color = isCurrent
                ? NSColor.systemOrange.withAlphaComponent(0.55)
                : NSColor.systemYellow.withAlphaComponent(0.42)
            layout.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: match)
            if isCurrent {
                layout.addTemporaryAttribute(.underlineColor, value: NSColor.systemOrange, forCharacterRange: match)
            } else {
                layout.removeTemporaryAttribute(.underlineColor, forCharacterRange: match)
            }
        }
        findBar.updateStatus("\(findMatchIndex + 1) of \(findMatches.count)")
    }

    /// The native find indicator (the yellow pulse) marks the current match, so
    /// the editor keeps its selection and typing never moves into the note.
    private func scrollToCurrentMatch() {
        guard findMatches.indices.contains(findMatchIndex) else { return }
        let match = findMatches[findMatchIndex]
        editor.scrollRangeToVisible(match)
        editor.showFindIndicator(for: match)
    }

    private func stepFind(forward: Bool) {
        guard !findMatches.isEmpty else {
            refreshFind(for: findBar.query, caseSensitive: findBar.isCaseSensitive, moveToFirst: true)
            return
        }
        findMatchIndex = forward
            ? (findMatchIndex + 1) % findMatches.count
            : (findMatchIndex - 1 + findMatches.count) % findMatches.count
        paintFindHighlights()
        scrollToCurrentMatch()
    }

    private func replaceCurrentMatch(with replacement: String) {
        guard findMatches.indices.contains(findMatchIndex) else {
            NSSound.beep()
            return
        }
        let match = findMatches[findMatchIndex]
        guard editor.shouldChangeText(in: match, replacementString: replacement) else { return }
        editor.textStorage?.replaceCharacters(in: match, with: replacement)
        editor.didChangeText()
        refreshFind(for: findBar.query, caseSensitive: findBar.isCaseSensitive, moveToFirst: false)
        scrollToCurrentMatch()
    }

    private func replaceAllMatches(with replacement: String) {
        let query = findBar.query
        guard !query.isEmpty else { NSSound.beep(); return }
        let result = NoteFind.replacingAll(in: editor.string, query: query,
                                           with: replacement, caseSensitive: findBar.isCaseSensitive)
        guard result.count > 0 else { NSSound.beep(); return }
        let whole = NSRange(location: 0, length: (editor.string as NSString).length)
        guard editor.shouldChangeText(in: whole, replacementString: result.text) else { return }
        editor.textStorage?.replaceCharacters(in: whole, with: result.text)
        editor.didChangeText()
        refreshFind(for: query, caseSensitive: findBar.isCaseSensitive, moveToFirst: false)
        findBar.updateStatus("Replaced \(result.count)")
    }

    // MARK: - Outline

    /// View ▸ Outline, and the toolbar's list button: a menu of the note's
    /// headings, indented by level, that moves the caret to one.
    @objc func showOutline() {
        guard let note = selectedNote, !note.isCanvas, !note.isDrawing else {
            NSSound.beep()
            return
        }
        guard !note.isLocked else {
            NSSound.beep()
            return
        }
        let headings = NoteOutline.headings(in: note.body)
        guard !headings.isEmpty else {
            presentOutlineEmptyState()
            return
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for heading in headings {
            let item = NSMenuItem(title: heading.title, action: #selector(jumpToHeading(_:)), keyEquivalent: "")
            item.target = self
            item.indentationLevel = min(3, max(0, heading.level - 1))
            item.representedObject = NSValue(range: heading.range)
            menu.addItem(item)
        }
        popUpMenu(menu, below: outlineButton, style: .outline)
    }

    private func presentOutlineEmptyState() {
        let alert = NSAlert()
        alert.messageText = "No Headings Yet"
        alert.informativeText = "Start a line with #, underline a line with ---, or write a short ALL-CAPS line, and it will appear here."
        alert.addButton(withTitle: "OK")
        if let window { alert.beginSheetModal(for: window) }
    }

    @objc private func jumpToHeading(_ sender: NSMenuItem) {
        guard let range = (sender.representedObject as? NSValue)?.rangeValue else { return }
        window?.makeFirstResponder(editor)
        editor.setSelectedRange(NSRange(location: range.location, length: 0))
        editor.scrollRangeToVisible(range)
        editor.showFindIndicator(for: range)
    }

    @objc func toggleSidebar() {
        showsSidebar.toggle()
        animateLayout()
    }

    @objc func toggleNotesList() {
        showsNotesList.toggle()
        animateLayout()
    }

    @objc func toggleToolbar() {
        showsToolbar.toggle()
        animateLayout()
    }

    /// Focus mode hides every column but the page. It remembers what was
    /// visible, so leaving the mode puts the workspace back exactly as it was.
    @objc func toggleFocusMode() {
        if let restore = focusRestore {
            showsSidebar = restore.sidebar
            showsNotesList = restore.list
            showsToolbar = restore.toolbar
            focusRestore = nil
        } else {
            focusRestore = (showsSidebar, showsNotesList, showsToolbar)
            showsSidebar = false
            showsNotesList = false
            showsToolbar = false
        }
        animateLayout()
    }

        /// Toggles the quick switcher panel. Pressing ⌘O a second time closes it.
    @objc func showQuickSwitcher() {
        if !quickSwitcherGlass.isHidden {
            hideQuickSwitcher()
            return
        }
        quickSwitcher.prepare(notes: notes.filter { !$0.isTrashed }, selected: selectedNoteID)
        quickSwitcherGlass.frame = NSRect(x: (bounds.width - 520) / 2, y: (bounds.height - 420) / 2, width: 520, height: 420)
        quickSwitcherGlass.isHidden = false
        addSubview(quickSwitcherGlass, positioned: .above, relativeTo: nil)
        // Fade in so the panel feels like it materialises rather than popping.
        quickSwitcherGlass.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
            quickSwitcherGlass.animator().alphaValue = 1
        }
        window?.makeFirstResponder(quickSwitcher.searchField)
    }
    @objc func hideQuickSwitcher() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.7, 0.5)
            quickSwitcherGlass.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.quickSwitcherGlass.isHidden = true
                self.quickSwitcherGlass.alphaValue = 1
                self.window?.makeFirstResponder(self)
            }
        }
    }

    var isFocusMode: Bool { focusRestore != nil }

    // MARK: - Pinning

    @objc func togglePinForSelectedNote() {
        let ids = selectedNoteIDs
        guard !ids.isEmpty else { NSSound.beep(); return }
        // Pin everything when anything is unpinned; unpin only when all are pinned.
        let allPinned = ids.allSatisfy { id in notes.first { $0.id == id }?.isPinned == true }
        isBatchingSave = true
        for id in ids {
            guard let index = notes.firstIndex(where: { $0.id == id }) else { continue }
            notes[index].isPinned = !allPinned
        }
        isBatchingSave = false
        notesTable.reloadData()
        let rows = IndexSet(ids.compactMap { row(for: $0) })
        isSyncingSelection = true
        if let first = ids.first { selectNote(first) }
        isSyncingSelection = false
        notesTable.selectRowIndexes(rows, byExtendingSelection: false)
        save()
    }

    private func setPinned(_ pinned: Bool, noteID: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == noteID }) else { return }
        notes[index].isPinned = pinned
        notesTable.reloadData()
        // The row moved, so reselect the note it represents rather than the row.
        selectNote(noteID)
    }

    private func contextMenu(forRow row: Int) -> NSMenu? {
        guard listRows.indices.contains(row), let note = listRows[row].note else { return nil }
        let menu = NSMenu()

        let count = selectedNoteIDs.contains(note.id) ? selectedNoteIDs.count : 1
        let suffix = count > 1 ? " \(count) Notes" : " Note"
        let pin = NSMenuItem(title: note.isPinned ? "Unpin" + suffix : "Pin" + suffix,
                             action: #selector(contextPin(_:)), keyEquivalent: "")
        pin.target = self
        pin.representedObject = note.id
        menu.addItem(pin)

        let share = NSMenuItem(title: "Share Note…", action: #selector(contextShare(_:)), keyEquivalent: "")
        share.target = self
        share.representedObject = note.id
        menu.addItem(share)

        let duplicate = NSMenuItem(title: "Duplicate" + suffix, action: #selector(contextDuplicate(_:)), keyEquivalent: "")
        duplicate.target = self
        duplicate.representedObject = note.id
        menu.addItem(duplicate)

        let move = NSMenuItem(title: "Move" + suffix + " to Folder", action: nil, keyEquivalent: "")
        move.submenu = moveToFolderMenu(for: note)
        menu.addItem(move)

        let copyMarkdown = NSMenuItem(title: "Copy as Markdown", action: #selector(contextCopyMarkdown(_:)), keyEquivalent: "")
        copyMarkdown.target = self
        copyMarkdown.representedObject = note.id
        menu.addItem(copyMarkdown)

        let insertButton = NSMenuItem(title: note.isCanvas ? "Add Button Card…" : "Insert Button…",
                                      action: #selector(contextInsertButton(_:)), keyEquivalent: "")
        insertButton.target = self
        insertButton.representedObject = note.id
        insertButton.isEnabled = !note.isLocked
        menu.addItem(insertButton)

        menu.addItem(.separator())
        if note.isTrashed {
            let restore = NSMenuItem(title: "Restore Note", action: #selector(contextRestore(_:)), keyEquivalent: "")
            restore.target = self
            restore.representedObject = note.id
            menu.addItem(restore)
        }
        let color = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        color.submenu = colorMenu(for: note)
        menu.addItem(color)
        let lock = NSMenuItem(title: note.isLocked ? "Unlock Note" : "Lock Note",
                              action: #selector(contextLock(_:)), keyEquivalent: "")
        lock.target = self
        lock.representedObject = note.id
        menu.addItem(lock)
        let delete = NSMenuItem(title: note.isTrashed ? "Delete Forever" : "Move" + suffix + " to Trash",
                                action: #selector(contextDelete(_:)), keyEquivalent: "")
        delete.target = self
        delete.representedObject = note.id
        menu.addItem(delete)
        return menu
    }

    /// A radio-style list of label colors for the row under the pointer.
    private func colorMenu(for note: WorkspaceNote) -> NSMenu {
        let menu = NSMenu()
        for (index, color) in NoteColor.allCases.enumerated() {
            let item = NSMenuItem(title: color.displayName,
                                  action: #selector(contextSetColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = note.id
            item.tag = index
            item.state = note.noteColor == color ? .on : .off
            item.image = color.menuSwatch
            menu.addItem(item)
        }
        return menu
    }

    @objc private func contextSetColor(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              NoteColor.allCases.indices.contains(sender.tag) else { return }
        let color = NoteColor.allCases[sender.tag]
        let ids = selectedNoteIDs.contains(id) ? selectedNoteIDs : [id]
        isBatchingSave = true
        for noteID in ids {
            guard let index = notes.firstIndex(where: { $0.id == noteID }) else { continue }
            notes[index].noteColor = color
        }
        isBatchingSave = false
        notesTable.reloadData()
        save()
    }

    @objc private func contextInsertButton(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        if selectedNoteID != id { selectNote(id) }
        insertButton()
    }

    @objc private func contextCopyMarkdown(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        selectNote(id)
        copyAsMarkdown()
    }

    @objc private func contextDuplicate(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        if !selectedNoteIDs.contains(id) { selectNote(id) }
        duplicateSelectedNote()
    }

    @objc private func contextRestore(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        restoreFromTrash(id)
    }

    @objc private func contextPin(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let note = notes.first(where: { $0.id == id }) else { return }
        if selectedNoteIDs.contains(id) {
            togglePinForSelectedNote()
        } else {
            setPinned(!note.isPinned, noteID: id)
        }
    }

    @objc private func contextLock(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let note = notes.first(where: { $0.id == id }) else { return }
        if selectedNoteIDs.contains(id) {
            toggleLockForSelectedNote()
        } else {
            // Lock/unlock act on the selection, so right-clicking a row that is
            // not selected must move the selection there first.
            selectNote(id)
            if note.isLocked { unlockSelectedNote() } else { lockSelectedNote() }
        }
    }

    @objc private func contextShare(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        selectNote(id)
        shareNote()
    }

    @objc private func contextDelete(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        if !selectedNoteIDs.contains(id) { selectNote(id) }
        deleteSelectedNote()
    }

    // MARK: - Word count

    private func updateStats(for note: WorkspaceNote?) {
        guard let note, !note.isDrawing, !note.isCanvas else {
            statsLabel.stringValue = ""
            statsLabel.isHidden = true
            return
        }
        let words = editor.string.split { $0.isWhitespace }.count
        guard words > 0 else {
            statsLabel.stringValue = ""
            statsLabel.isHidden = true
            return
        }
        let minutes = max(1, Int((Double(words) / 200).rounded(.up)))
        statsLabel.stringValue = "\(words.formatted()) \(words == 1 ? "word" : "words") · \(minutes) min read"
        statsLabel.isHidden = false
    }

    // MARK: - Export and print

    @objc func exportMarkdown() {
        guard let note = selectedNote else { NSSound.beep(); return }
        let panel = NSSavePanel()
        panel.title = "Export Note"
        panel.nameFieldStringValue = Self.exportFileName(for: note.title, extension: "md")
        if let type = UTType(filenameExtension: "md") { panel.allowedContentTypes = [type] }
        let markdown = note.isCanvas
            ? CanvasExport.markdown(title: note.title, blocks: note.canvasBlocks)
            : "# \(note.title)\n\n\(note.body)\n"
        run(panel) { [weak self] url in
            do {
                try markdown.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                self?.presentExportProblem("Couldn't write the file: \(error.localizedDescription)")
            }
        }
    }

    /// Plain text, for pasting somewhere that does not speak Markdown. A canvas
    /// becomes its cards, in reading order.
    @objc func exportPlainText() {
        guard let note = selectedNote else { NSSound.beep(); return }
        let panel = NSSavePanel()
        panel.title = "Export Note as Text"
        panel.nameFieldStringValue = Self.exportFileName(for: note.title, extension: "txt")
        panel.allowedContentTypes = [.plainText]
        let text = note.isCanvas
            ? CanvasExport.plainText(title: note.title, blocks: note.canvasBlocks)
            : "\(note.title)\n\n\(note.body)\n"
        run(panel) { [weak self] url in
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                self?.presentExportProblem("Couldn't write the file: \(error.localizedDescription)")
            }
        }
    }

    /// A drawing note as a flat PNG: the paper and the ink, at 2048 px. A canvas
    /// exports its whole board the same way, at 2x for a crisp result.
    @objc func exportDrawingPNG() {
        guard let note = selectedNote else { NSSound.beep(); return }
        let png: Data?
        if note.isCanvas {
            png = CanvasExportView(title: note.title, blocks: note.canvasBlocks,
                                   connections: note.connections,
                                   pageSize: CanvasExport.contentBounds(for: note.canvasBlocks).size)
                .pngData(pixelScale: 2)
            guard png != nil else {
                presentExportProblem("The canvas could not be rendered.")
                return
            }
        } else {
            guard note.isDrawing else {
                presentExportProblem("Select a drawing or canvas note to export it as an image.")
                return
            }
            let image = drawingViews[note.id]?.thumbnail(size: NSSize(width: 2048, height: 2048))
                ?? note.drawingPreviewFile.flatMap { DrawingMedia.image(for: $0) }
                ?? note.drawingFile.flatMap { DrawingMedia.image(for: $0) }
            guard let image,
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff) else {
                presentExportProblem("The drawing could not be rendered.")
                return
            }
            png = rep.representation(using: .png, properties: [:])
        }
        guard let png else {
            presentExportProblem("The note could not be rendered.")
            return
        }
        let panel = NSSavePanel()
        panel.title = note.isCanvas ? "Export Canvas as PNG" : "Export Drawing as PNG"
        panel.nameFieldStringValue = Self.exportFileName(for: note.title, extension: "png")
        panel.allowedContentTypes = [.png]
        run(panel) { [weak self] url in
            do {
                try png.write(to: url, options: .atomic)
            } catch {
                self?.presentExportProblem("Couldn't write the file: \(error.localizedDescription)")
            }
        }
    }

    @objc func exportPDF() {
        guard let note = selectedNote else { NSSound.beep(); return }
        guard let window else { return }
        let panel = NSSavePanel()
        panel.title = "Export Note as PDF"
        panel.nameFieldStringValue = Self.exportFileName(for: note.title, extension: "pdf")
        panel.allowedContentTypes = [.pdf]
        // A canvas can be taller or wider than a sheet. The picker is how the
        // member chooses between one shrunk page and the board at the size it
        // was drawn; text notes have nothing to choose.
        var layoutPicker: NSPopUpButton?
        if note.isCanvas {
            let picker = NSPopUpButton(frame: .zero, pullsDown: false)
            for layout in CanvasExport.Layout.allCases {
                picker.addItem(withTitle: layout.title)
                picker.lastItem?.representedObject = layout.rawValue
            }
            picker.selectItem(withTitle: Self.lastExportLayout().title)
            let label = NSTextField(labelWithString: "Pages:")
            let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 34))
            label.frame = NSRect(x: 0, y: 8, width: 48, height: 20)
            picker.frame = NSRect(x: 52, y: 4, width: 300, height: 25)
            accessory.addSubview(label)
            accessory.addSubview(picker)
            panel.accessoryView = accessory
            layoutPicker = picker
        }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            let chosen = (layoutPicker?.selectedItem?.representedObject as? String)
                .flatMap(CanvasExport.Layout.init(rawValue:)) ?? .fitToPage
            UserDefaults.standard.set(chosen.rawValue, forKey: Self.exportLayoutDefaultsKey)
            self?.writePDF(for: note, to: url, layout: chosen)
        }
    }

    /// Writes the PDF for one note. A canvas goes straight through the export
    /// renderer, so the pages are vector and a tiled board comes out as the same
    /// document the printer would see.
    private func writePDF(for note: WorkspaceNote, to url: URL, layout: CanvasExport.Layout) {
        if note.isCanvas {
            let content = Self.pageContentSize(Self.printInfo(for: note))
            let data: Data
            if layout == .actualSize {
                data = CanvasPagesView(title: note.title, blocks: note.canvasBlocks,
                                       connections: note.connections, pageSize: content).pdfData()
            } else {
                data = CanvasExportView(title: note.title, blocks: note.canvasBlocks,
                                        connections: note.connections, pageSize: content).pdfData()
            }
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                presentExportProblem("Couldn't write the file: \(error.localizedDescription)")
            }
            return
        }
        let info = Self.printInfo(for: note)
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        let content = Self.pageContentSize(info)
        let operation = NSPrintOperation(view: self.printableView(for: note, pageSize: content), printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        if !operation.run() {
            presentExportProblem("Couldn't write the PDF.")
        }
    }

    @objc func printNote() {
        printNote(layout: .fitToPage)
    }

    /// Prints the board at the size it was drawn, over as many sheets as it
    /// needs. Fit-to-page stays ⌘P; this is the readable version.
    @objc func printNoteActualSize() {
        printNote(layout: .actualSize)
    }

    private func printNote(layout: CanvasExport.Layout) {
        guard let note = selectedNote else { NSSound.beep(); return }
        guard let window else { NSSound.beep(); return }
        let info = Self.printInfo(for: note)
        let content = Self.pageContentSize(info)
        let view = printableView(for: note, pageSize: content, layout: layout)
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = true
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    private func run(_ panel: NSSavePanel, then handler: @escaping (URL) -> Void) {
        guard let window else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            handler(url)
        }
    }

    private static let exportLayoutDefaultsKey = "canvasExportLayout"

    /// The layout the member picked last time, so a second export is one click.
    private static func lastExportLayout() -> CanvasExport.Layout {
        UserDefaults.standard.string(forKey: exportLayoutDefaultsKey)
            .flatMap(CanvasExport.Layout.init(rawValue:)) ?? .fitToPage
    }

    private static func printInfo(for note: WorkspaceNote? = nil) -> NSPrintInfo {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.paperSize = NSSize(width: 612, height: 792)
        info.orientation = .portrait
        info.topMargin = 54
        info.bottomMargin = 54
        info.leftMargin = 54
        info.rightMargin = 54
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        // A canvas is as wide as its cards need, so a landscape board gets a
        // landscape sheet instead of a strip down the middle of a portrait page.
        if let note, note.isCanvas {
            let board = CanvasExport.contentBounds(for: note.canvasBlocks)
            if board.width > board.height * 1.05 {
                info.orientation = .landscape
            }
        }
        return info
    }

    /// Printable size, accounting for a landscape sheet: rotation happens at
    /// print time, so the paper's width and height swap.
    /// Printable size. `NSPrintInfo` keeps `paperSize` in portrait terms and
    /// swaps it when the orientation is landscape, so margins are subtracted
    /// from whatever the paper reports rather than swapping a second time.
    private static func pageContentSize(_ info: NSPrintInfo) -> NSSize {
        NSSize(width: info.paperSize.width - info.leftMargin - info.rightMargin,
               height: info.paperSize.height - info.topMargin - info.bottomMargin)
    }

    private static func exportFileName(for title: String, extension ext: String) -> String {
        let cleaned = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(cleaned.isEmpty ? "Untitled" : cleaned).\(ext)"
    }

    /// A page-sized view AppKit can paginate: a text view for notes, the
    /// rendered ink for drawings, and a laid-out board for canvases (a text
    /// view would print blank paper).
    private func printableView(for note: WorkspaceNote, pageSize: NSSize,
                               layout: CanvasExport.Layout = .fitToPage) -> NSView {
        if note.isCanvas {
            if layout == .actualSize {
                return CanvasPagesView(title: note.title, blocks: note.canvasBlocks,
                                       connections: note.connections, pageSize: pageSize)
            }
            return CanvasExportView(title: note.title, blocks: note.canvasBlocks,
                                    connections: note.connections, pageSize: pageSize)
        }
        if note.isDrawing {
            let imageView = NSImageView(frame: NSRect(origin: .zero, size: pageSize))
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.image = drawingViews[note.id]?.thumbnail(size: NSSize(width: pageSize.width * 2, height: pageSize.height * 2))
                ?? note.drawingPreviewFile.flatMap { DrawingMedia.image(for: $0) }
                ?? note.drawingFile.flatMap { DrawingMedia.image(for: $0) }
            return imageView
        }

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: pageSize.width, height: pageSize.height))
        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: pageSize.width, height: .greatestFiniteMagnitude)

        let body = NSMutableAttributedString(
            string: note.title + "\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: 24, weight: .bold), .foregroundColor: NSColor.black]
        )
        body.append(NSAttributedString(
            string: note.body,
            attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]
        ))
        textView.textStorage?.setAttributedString(body)

        // NSTextView paginates itself, but it has to be tall enough to lay the
        // whole note out first, otherwise the print job stops after one page.
        if let layout = textView.layoutManager, let container = textView.textContainer {
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container).height
            textView.frame.size.height = max(pageSize.height, used + 8)
        }
        return textView
    }

    /// Debug seam: export a canvas through the same view the PDF and print
    /// commands use, then report the page and the byte count. The save panel
    /// cannot be driven on a locked screen. `list` reports every canvas.
    private func debugExportCanvasIfRequested() {
        guard let raw = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_EXPORT"] else { return }
        if raw == "list" {
            for canvas in notes.filter({ $0.isCanvas }) {
                let images = canvas.canvasBlocks.filter { $0.assetName != nil || $0.assetURL != nil }.count
                NSLog("export: canvas %@ [%@] -> %d cards, %d images, folder %@",
                      canvas.title, canvas.id.uuidString, canvas.canvasBlocks.count, images, canvas.folder)
            }
        }
        let wanted = raw == "1" ? nil : raw
        guard let canvas = notes.first(where: { $0.isCanvas && (wanted == nil || $0.title == wanted) }) else {
            if raw != "list" { NSLog("export: no canvas note to export") }
            return
        }
        selectNote(canvas.id)
        let info = Self.printInfo(for: canvas)
        let content = Self.pageContentSize(info)
        let view = printableView(for: canvas, pageSize: content)
        let directory = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_EXPORT_DIR"]
            ?? NSTemporaryDirectory()
        let base = (canvas.title.isEmpty ? "canvas" : canvas.title)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        guard let exporter = view as? CanvasExportView else {
            NSLog("export: %@ did not produce a canvas page", canvas.title)
            return
        }
        let pdf = exporter.pdfData()
        let pdfURL = URL(fileURLWithPath: directory).appendingPathComponent(base + ".pdf")
        try? pdf.write(to: pdfURL)
        let document = CGDataProvider(data: pdf as CFData).flatMap { CGPDFDocument($0) }
        let pages = document?.numberOfPages ?? -1
        let media = document?.page(at: 1)?.getBoxRect(.mediaBox).size ?? .zero
        NSLog("export: %@ -> %d cards, paper %.0fx%.0f, page %.0fx%.0f %@, pdf %d bytes, %d pages, media %.0fx%.0f",
              canvas.title, canvas.canvasBlocks.count,
              info.paperSize.width, info.paperSize.height,
              content.width, content.height,
              info.orientation == .landscape ? "landscape" : "portrait",
              pdf.count, pages, media.width, media.height)
        for block in canvas.canvasBlocks where block.assetName != nil || block.assetURL != nil {
            let name = block.assetName ?? "-"
            let image = CanvasImageMedia.image(for: block)
            let path = block.assetURL?.path ?? DrawingMedia.url(for: name).path
            let exists = block.assetName.map { DrawingMedia.exists($0) }
                ?? block.assetURL.map { FileManager.default.fileExists(atPath: $0.path) }
                ?? false
            NSLog("export: card \"%@\" asset=%@ exists=%d image=%dx%d legacy=%@",
                  block.text, name, exists ? 1 : 0,
                  Int(image?.size.width ?? 0), Int(image?.size.height ?? 0),
                  block.assetURL?.path ?? "-")
        }
        // The tiled layout is a different document, so the seam renders it too:
        // page count is the thing that proves a big board is readable.
        let area = Self.pageContentSize(Self.printInfo(for: canvas))
        let tiled = CanvasPagesView(title: canvas.title, blocks: canvas.canvasBlocks,
                                    connections: canvas.connections, pageSize: area)
        let tiledPDF = tiled.pdfData()
        let tiledURL = URL(fileURLWithPath: directory).appendingPathComponent(base + "-actual.pdf")
        try? tiledPDF.write(to: tiledURL)
        let tiledDocument = CGDataProvider(data: tiledPDF as CFData).flatMap { CGPDFDocument($0) }
        NSLog("export: actual size -> %d pages, pdf %d bytes, first media %.0fx%.0f, at %@",
              tiledDocument?.numberOfPages ?? -1, tiledPDF.count,
              tiledDocument?.page(at: 1)?.getBoxRect(.mediaBox).width ?? 0,
              tiledDocument?.page(at: 1)?.getBoxRect(.mediaBox).height ?? 0,
              tiledURL.path)
        // Printing goes through NSPrintOperation, not `pdfData`, so prove the
        // pagination contract by asking the print system to save a PDF of the
        // same view. This is the path behind File ▸ Print at Actual Size.
        let printInfo = Self.printInfo(for: canvas)
        printInfo.jobDisposition = .save
        let printURL = URL(fileURLWithPath: directory).appendingPathComponent(base + "-print.pdf")
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = printURL
        let operation = NSPrintOperation(view: tiled, printInfo: printInfo)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        let ran = operation.run()
        let printed = (try? Data(contentsOf: printURL)) ?? Data()
        let printedDocument = CGDataProvider(data: printed as CFData).flatMap { CGPDFDocument($0) }
        NSLog("export: print pipeline -> ran=%d pages=%d bytes=%d at %@",
              ran ? 1 : 0, printedDocument?.numberOfPages ?? -1, printed.count, printURL.path)
        if let png = exporter.pngData(pixelScale: 2) {
            let pngURL = URL(fileURLWithPath: directory).appendingPathComponent(base + ".png")
            try? png.write(to: pngURL)
            NSLog("export: png %d bytes at %@", png.count, pngURL.path)
        }
        NSLog("export: text %d chars, markdown %d chars",
              CanvasExport.plainText(title: canvas.title, blocks: canvas.canvasBlocks).count,
              CanvasExport.markdown(title: canvas.title, blocks: canvas.canvasBlocks).count)
    }

    /// Debug seam: drop a picture on a canvas card the way a drag does, then
    /// read the store back and prove the bytes are inside `Notes.nty` — delete
    /// the original file and render the card anyway.
    private func debugImageCardIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_IMAGE_CARD"] else { return }
        let sourceURL = URL(fileURLWithPath: path)
        guard let image = NSImage(contentsOf: sourceURL) else {
            NSLog("image card: cannot read %@", path)
            return
        }
        let canvas: WorkspaceNote
        if let existing = notes.first(where: { $0.isCanvas }) {
            canvas = existing
        } else {
            let fresh = WorkspaceNote(title: "Image Test", body: "", folder: "Notes", isCanvas: true)
            notes.append(fresh)
            notesTable.reloadData()
            canvas = fresh
        }
        selectNote(canvas.id)
        guard let host = canvasViews[canvas.id]?.canvasView else {
            NSLog("image card: no canvas view for %@", canvas.title)
            return
        }
        let box = host.addBox(frame: NSRect(x: 80, y: 80, width: 280, height: 190),
                              title: sourceURL.deletingPathExtension().lastPathComponent)
        host.glassBox(box, didReceiveImage: image, sourceURL: sourceURL)
        NSLog("image card: dropped %@ (%.0fx%.0f) on \"%@\"",
              sourceURL.lastPathComponent, image.size.width, image.size.height, canvas.title)
        flushPendingSaves()

        guard let saved = NoteStore.shared.load(),
              let reloaded = saved.notes.first(where: { $0.id == canvas.id }),
              let block = reloaded.canvasBlocks.first(where: { $0.assetName != nil }),
              let name = block.assetName else {
            NSLog("image card: FAILED - the saved canvas has no asset name")
            return
        }
        let assetBytes = DrawingMedia.data(for: name)?.count ?? 0
        let storeBytes = (try? Data(contentsOf: NoteStore.shared.storeURL).count) ?? 0
        // The original file is no longer needed: a library picture must stand
        // on its own bytes.
        try? FileManager.default.removeItem(at: sourceURL)
        let probe = CanvasExportView(title: "probe", blocks: [block], connections: [],
                                     pageSize: NSSize(width: 320, height: 320))
        let rendered = probe.pngData(pixelScale: 1)
        let drawn = rendered.flatMap(NSBitmapImageRep.init(data:)).map(Self.centerHasInk) ?? false
        NSLog("image card: \"%@\" name=%@ asset=%d bytes, library=%d bytes, source deleted, renders=%d",
              block.text, name, assetBytes, storeBytes, drawn ? 1 : 0)
    }

    /// True when the middle of a rendered card is not paper-white, which is how
    /// a blank card differs from one holding a picture.
    private static func centerHasInk(_ rep: NSBitmapImageRep) -> Bool {
        let x0 = rep.pixelsWide / 4, x1 = rep.pixelsWide - x0
        let y0 = rep.pixelsHigh / 4, y1 = rep.pixelsHigh - y0
        var y = y0
        while y < y1 {
            var x = x0
            while x < x1 {
                if let color = rep.colorAt(x: x, y: y),
                   color.redComponent < 0.98 || color.greenComponent < 0.98 || color.blueComponent < 0.98 {
                    return true
                }
                x += 8
            }
            y += 8
        }
        return false
    }

    private func presentExportProblem(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn't export the note"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        if let window, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private func animateLayout() {
        // Toggling a flag does not mark the view dirty, so ask for a layout pass
        // explicitly; otherwise the frames never update and the buttons look dead.
        needsLayout = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
            context.allowsImplicitAnimation = true
            layoutSubtreeIfNeeded()
        }
    }

    @objc func zoomCanvasIn() {
        guard let canvas = selectedNote.flatMap({ canvasViews[$0.id] }) else { return }
        canvas.setZoomScale(canvas.zoomScale * 1.15)
        zoomLabel.stringValue = "\(Int(canvas.zoomScale * 100))%"
    }

    @objc func zoomCanvasOut() {
        guard let canvas = selectedNote.flatMap({ canvasViews[$0.id] }) else { return }
        canvas.setZoomScale(canvas.zoomScale / 1.15)
        zoomLabel.stringValue = "\(Int(canvas.zoomScale * 100))%"
    }

    /// Zooms so every card is visible, then centres the content. A canvas with
    /// no cards simply returns to actual size.
    @objc func fitCanvas() {
        guard let note = selectedNote, let canvas = canvasViews[note.id] else { return }
        let content = canvas.canvasView.subviews.reduce(NSRect.zero) { $0.union($1.frame) }
        guard !content.isEmpty, content.width > 1, content.height > 1 else {
            canvas.setZoomScale(1.0)
            zoomLabel.stringValue = "100%"
            return
        }
        let visible = canvas.contentSize
        let padding: CGFloat = 80
        let scale = min((visible.width - padding) / content.width,
                        (visible.height - padding) / content.height)
        canvas.setZoomScale(scale)
        let origin = NSPoint(x: content.midX - (visible.width / canvas.zoomScale) / 2,
                             y: content.midY - (visible.height / canvas.zoomScale) / 2)
        canvas.contentView.scroll(to: origin)
        canvas.reflectScrolledClipView(canvas.contentView)
        zoomLabel.stringValue = "\(Int(canvas.zoomScale * 100))%"
    }

    @objc func actualSizeCanvas() {
        guard let canvas = selectedNote.flatMap({ canvasViews[$0.id] }) else { return }
        canvas.setZoomScale(1.0)
        zoomLabel.stringValue = "100%"
    }

    func showWelcomeGuide() {
        // The launch guide and Help > Notesy Help can both fire; never stack
        // two overlays, or the two text layers draw on top of each other.
        for case let existing as OnboardingGuideView in subviews {
            existing.removeFromSuperview()
        }
        let guide = OnboardingGuideView(frame: bounds)
        guide.theme = theme
        guide.autoresizingMask = [.width, .height]
        addSubview(guide, positioned: .above, relativeTo: nil)
        guide.frame = bounds
        guide.start()
    }
    
    /// Sync all UI colors to match the current theme
    private func syncThemeColors() {
        // `theme` is already resolved for the appearance in effect.
        let effectiveTheme = theme

        // The backdrop sits behind every glass surface; tinting it with the
        // accent is what makes a theme read as more than a border color.
        backdrop.accent = effectiveTheme.accentColor
        backdrop.neutral = themeID == .basic
        // Floating buttons sit on the page card, so their backing follows the
        // theme instead of staying the colour it was built with.
        for chip in buttonChips {
            chip.background = effectiveTheme.contentBackground
        }

        // Apply accent color tint to all glass surfaces
        let tint = effectiveTheme.accentColor.withAlphaComponent(0.12)
        toolbarGlass.tintColor = tint
        sidebarGlass.tintColor = tint
        listCard.tintColor = tint
        zoomHUD.tintColor = tint
        toolbarReveal.tintColor = tint

        // The Quick Switcher and the find bar float over note text. Their glass
        // rim stays, but the reading area is nearly opaque, because a result row
        // you can read the note through is a bug, not a material.
        let overlayFill = effectiveTheme.contentBackground.withAlphaComponent(0.94)
        quickSwitcher.layer?.backgroundColor = overlayFill.cgColor
        findBar.wantsLayer = true
        findBar.layer?.cornerRadius = 12
        findBar.layer?.masksToBounds = true
        findBar.layer?.backgroundColor = overlayFill.cgColor

        // Set content background colors on the glass surfaces' content views.
        // Translucent so the glass still refracts; the reading surfaces below
        // stay opaque so text contrast never depends on the wallpaper.
        let barFill = effectiveTheme.contentBackground.withAlphaComponent(0.45)
        let panelFill = effectiveTheme.contentBackground.withAlphaComponent(0.55)
        toolbarGlass.contentView?.layer?.backgroundColor = barFill.cgColor
        sidebarGlass.contentView?.layer?.backgroundColor = panelFill.cgColor
        listCard.contentView?.layer?.backgroundColor = panelFill.cgColor
        pageCard.fillColor = effectiveTheme.contentBackground
        pageCard.borderColor = effectiveTheme.borderColor
        // Textured paper (when enabled) is drawn on the page card itself, so the
        // title band, the text and any overlay ink all share one sheet.
        let paper = PaperTexture.image(for: effectiveTheme)
        pageCard.image = paper
        
        // Notes table
        notesTable.backgroundColor = effectiveTheme.contentBackground
        notesTable.gridColor = effectiveTheme.borderColor
        
        // Editor
        editor.backgroundColor = paper == nil ? effectiveTheme.contentBackground : .clear
        editor.textColor = effectiveTheme.textPrimary
        editor.insertionPointColor = effectiveTheme.accentColor
        // Existing body text keeps its attributes; only the base color changes.
        if let storage = editor.textStorage, storage.length > 0 {
            isUpdatingEditor = true
            storage.addAttribute(.foregroundColor,
                                 value: effectiveTheme.textPrimary,
                                 range: NSRange(location: 0, length: storage.length))
            isUpdatingEditor = false
        }

        // Toolbar icons follow the theme rather than the system label color.
        for button in leftToolbarButtons + formattingToolbarButtons + rightToolbarButtons + canvasControlButtons {
            button.contentTintColor = effectiveTheme.textSecondary
        }
        newNoteButton?.contentTintColor = effectiveTheme.accentColor
        toolbarRevealButton.contentTintColor = effectiveTheme.textPrimary
        
        // Title field
        titleField.textColor = effectiveTheme.textPrimary
        titleField.backgroundColor = effectiveTheme.contentBackground
        
        // Search field (transparent inside its own glass pill)
        searchField.textColor = effectiveTheme.textPrimary
        searchIconButton.contentTintColor = effectiveTheme.textSecondary
        
        // Folder header
        folderHeader.textColor = effectiveTheme.textSecondary
        
        // Zoom HUD
        zoomHUD.contentView?.layer?.backgroundColor = effectiveTheme.cardBackground.cgColor
        zoomLabel.textColor = effectiveTheme.textPrimary
        
        // Toolbar reveal
        toolbarReveal.contentView?.layer?.backgroundColor = effectiveTheme.cardBackground.cgColor
        
        // Rebuild folder rows with new theme colors
        rebuildFolderRows()

        // Keep an open guide in step with the theme.
        for case let guide as OnboardingGuideView in subviews {
            guide.theme = effectiveTheme
        }
        
        // Reload notes table to update selection colors
        notesTable.reloadData()
        
        // Update canvas views
        for canvas in canvasViews.values {
            canvas.backgroundColor = effectiveTheme.contentBackground
            canvas.canvasView.neutralPaper = themeID == .basic
        }
        // Drawing editors keep their own paper + palette in step with the theme.
        for drawing in drawingViews.values {
            drawing.configure(theme: effectiveTheme)
        }
        // The tab shelf and its items follow the theme too.
        tabShelf.tintColor = tint
        tabShelf.contentView?.layer?.backgroundColor = effectiveTheme.contentBackground.withAlphaComponent(0.6).cgColor
        tabAddButton.contentTintColor = effectiveTheme.textSecondary
        for item in tabItems { item.theme = effectiveTheme }
        layoutTabItems()
        // Force redraw
        needsDisplay = true
    }
}

/// Top-down container for the sidebar's folder rows. Rows are placed by frame,
/// so the scroll view's document height can be computed without Auto Layout.
/// Quick switcher: ⌘K fuzzy search over all notes, jump on Return.
@MainActor
private final class QuickSwitcherView: NSView {
    var onSelect: ((UUID) -> Void)?
    var onCancel: (() -> Void)?

    let searchField = NSSearchField()
    let tableView = NSTableView()
    let scrollView = NSScrollView()

    /// Everything the switcher may match against. A locked note contributes its
    /// title only; a canvas contributes its card text as well as its body.
    static func searchableText(for note: WorkspaceNote) -> String {
        guard !note.isLocked else { return "" }
        var parts: [String] = [note.body]
        for block in note.canvasBlocks {
            parts.append(block.text)
            parts.append(block.body)
        }
        return parts.joined(separator: "\n")
    }

    /// One-line preview under a result.
    static func previewText(for note: WorkspaceNote) -> String {
        if note.isLocked { return "Locked note" }
        if note.isCanvas { return "Canvas \u{00b7} \(note.canvasBlocks.count) cards" }
        return note.body.replacingOccurrences(of: "\n", with: " ")
    }

    private var allNotes: [WorkspaceNote] = []
    private var filtered: [WorkspaceNote] = []
    private var selectedFilterIndex = 0

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 12
        setup()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
        col.title = "Notes"
        col.width = 480
        tableView.addTableColumn(col)
        tableView.headerView = nil
        tableView.rowHeight = 44
        tableView.dataSource = self
        tableView.delegate = self
        tableView.backgroundColor = .clear
        tableView.gridColor = .clear
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.intercellSpacing = .zero
        tableView.selectionHighlightStyle = .regular
        tableView.target = self
        tableView.doubleAction = #selector(activateSelected)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        addSubview(scrollView)

        searchField.placeholderString = "Quick Switcher \u{2014} type to search, \u{23ce} to open"
        searchField.target = self
        searchField.action = #selector(searchChanged)
        addSubview(searchField)
    }

    override func layout() {
        super.layout()
        let pad: CGFloat = 12
        searchField.frame = NSRect(x: pad, y: pad, width: bounds.width - pad * 2, height: 32)
        scrollView.frame = NSRect(x: 0, y: searchField.frame.maxY + 8, width: bounds.width, height: bounds.height - searchField.frame.maxY - pad - 8)
        tableView.frame = NSRect(origin: .zero, size: scrollView.contentSize)
    }

    func prepare(notes: [WorkspaceNote], selected: UUID?) {
        allNotes = notes
        searchField.stringValue = ""
        searchChanged()
        if let sel = selected, let idx = filtered.firstIndex(where: { $0.id == sel }) {
            tableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
            tableView.scrollRowToVisible(idx)
        } else if !filtered.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
    }

    /// Debug seam: run a query the way typing it would.
    func debugSearch(_ query: String) {
        searchField.stringValue = query
        searchChanged()
    }

    @objc private func searchChanged() {
        let q = searchField.stringValue
        let qLower = q.lowercased()
        let qChars = Array(qLower).map { String($0) }
        if qLower.isEmpty {
            filtered = allNotes
        } else {
            // Fuzzy scoring: prefer title matches, exact word matches, and
            // characters in order anywhere in the note.
            filtered = allNotes.compactMap { n -> (note: WorkspaceNote, score: Int)? in
                let title = n.title.lowercased()
                let body = QuickSwitcherView.searchableText(for: n).lowercased()
                var score = 0
                // Exact title match gets highest weight.
                if title == qLower { score += 1000 }
                // Title starts with query.
                else if title.hasPrefix(qLower) { score += 500 }
                // Query appears as whole word in title.
                else if title.split(separator: " ").contains(where: { String($0).lowercased() == qLower }) { score += 300 }
                // Any substring in title.
                else if title.contains(qLower) { score += 100 }
                // Body substring match.
                if body.contains(qLower) { score += 50 }
                // Fuzzy character-order match across title+body.
                var qi = 0
                for ch in (title + body) {
                    if qi < qLower.count, ch.lowercased() == qChars[qi] {
                        score += 1; qi += 1
                    }
                }
                guard score > 0 else { return nil }
                return (n, score)
            }.sorted { $0.score > $1.score }.map { $0.note }
        }
        tableView.reloadData()
        if !filtered.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
    }

    @objc private func activateSelected() {
        guard tableView.selectedRow >= 0, filtered.indices.contains(tableView.selectedRow) else { return }
        onSelect?(filtered[tableView.selectedRow].id)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 { // Return / Enter
            activateSelected()
            return
        }
        if event.keyCode == 53 { // Escape
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}

extension QuickSwitcherView: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard filtered.indices.contains(row) else { return nil }
        let note = filtered[row]
        let cell = NSTableCellView()
        let title = NSTextField(labelWithString: note.title)
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.textColor = .labelColor
        let body = QuickSwitcherView.previewText(for: note)
        let subtitle = NSTextField(labelWithString: String(body.prefix(80)))
        subtitle.font = .systemFont(ofSize: 11)
        subtitle.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [title, subtitle])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.frame = NSRect(x: 12, y: 8, width: 460, height: 28)
        cell.addSubview(stack)
        return cell
    }
}


private final class FlippedStackView: NSView {
    override var isFlipped: Bool { true }
}

/// Content of one folder-row glass: a single button inset from the left edge.
/// Frame layout keeps `NSGlassEffectView`'s internal content constraints happy.
private final class FolderRowContentView: NSView {
    fileprivate let button: NSButton
    private let leadingInset: CGFloat

    init(button: NSButton, leadingInset: CGFloat) {
        self.button = button
        self.leadingInset = leadingInset
        super.init(frame: .zero)
        addSubview(button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let height: CGFloat = 24
        button.frame = NSRect(
            x: leadingInset,
            y: max(0, (bounds.height - height) / 2),
            width: max(0, bounds.width - leadingInset - 12),
            height: height
        )
    }
}

/// Note list that builds a right-click menu for the row under the pointer.
/// The workspace supplies the items, because only it knows the note.
private final class NoteListTableView: NSTableView {
    var contextMenuForRow: ((Int) -> NSMenu?)?
    /// False for date headings, which are labels rather than notes.
    var canSelectRow: ((Int) -> Bool)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let row = self.row(at: point)
        guard row >= 0 else { return nil }
        if let canSelectRow, !canSelectRow(row) { return nil }
        // Right-clicking inside a multi-selection keeps it, so the menu can act
        // on every selected note.
        if !selectedRowIndexes.contains(row) {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        return contextMenuForRow?(row)
    }
}

/// Custom row view with theme-based selection
/// A note row cell whose labels follow the cell's real width.
///
/// AppKit's inset table style gives each cell horizontal padding inside the
/// column, so a stack sized from `listColumnWidth` was wider than the cell
/// itself; the truncation dots landed on the rounded selection border.
private final class NoteRowCellView: NSTableCellView {
    var labels: [NSTextField] = [] {
        didSet {
            oldValue.forEach { $0.removeFromSuperview() }
            for label in labels {
                label.translatesAutoresizingMaskIntoConstraints = true
                addSubview(label)
            }
            needsLayout = true
        }
    }
    var hasPin = false
    var pinView: NSImageView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let pinView { addSubview(pinView) }
            needsLayout = true
        }
    }
    /// Padlock shown under the title of a locked note, in the slot where the
    /// date and preview would sit on an unlocked row.
    var lockView: NSImageView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let lockView { addSubview(lockView) }
            needsLayout = true
        }
    }

    private var rowCardRect: NSRect? {
        // The row view draws its selection card 4 pt inside its bounds.
        var ancestor = superview
        while let current = ancestor {
            if let row = current as? NSTableRowView {
                return convert(row.bounds.insetBy(dx: 4, dy: 2), from: row)
            }
            ancestor = current.superview
        }
        return nil
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset: CGFloat = 12
        // Keep every label inside the selection card, with the same 12 pt
        // inner inset on the right as on the left. AppKit offsets the cell
        // view horizontally from its row, so bounds alone are not a safe cap;
        // before the row is attached, use the same inset from the known column
        // cell geometry so the first layout pass already truncates safely.
        let maxRight: CGFloat
        if let card = rowCardRect {
            maxRight = min(bounds.maxX, card.maxX) - inset
        } else {
            maxRight = bounds.width - 32
        }
        let labelWidth = max(0, maxRight - inset - (hasPin ? 16 : 0))
        let rows: [(y: CGFloat, height: CGFloat)] = [(8, 18), (27, 16), (44, 16)]
        // NSTableCellView's coordinate origin is bottom-left, so layout slots
        // are given top-down and converted here.
        func frameY(top: CGFloat, height: CGFloat) -> CGFloat {
            isFlipped ? top : bounds.height - top - height
        }
        for (index, label) in labels.enumerated() {
            let slot: (y: CGFloat, height: CGFloat)
            if index < rows.count {
                slot = rows[index]
            } else {
                slot = (8 + CGFloat(index) * 19, 16)
            }
            label.frame = NSRect(x: inset, y: frameY(top: slot.y, height: slot.height), width: labelWidth, height: slot.height)
        }
        if let pinView {
            pinView.frame = NSRect(x: max(inset, maxRight - 14), y: frameY(top: 33, height: 14), width: 14, height: 14)
        }
        if let lockView {
            lockView.frame = NSRect(x: inset, y: frameY(top: 30, height: 16), width: 16, height: 16)
        }
    }
}

private class CozyTableRowView: NSTableRowView {
    private let accentColor: NSColor
    private let selectionHighlight: NSColor
    
    init(accentColor: NSColor, selectionHighlight: NSColor) {
        self.accentColor = accentColor
        self.selectionHighlight = selectionHighlight
        super.init(frame: .zero)
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        let rect = bounds.insetBy(dx: 4, dy: 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        selectionHighlight.setFill()
        path.fill()
        
        // Subtle border: a full-strength accent reads as a hard outline for the
        // neutral Basic theme, so keep it to a hairline wash.
        accentColor.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 1.2
        path.stroke()
    }
    
    override func drawBackground(in dirtyRect: NSRect) {
        // Transparent background
    }
}


/// The page space floating buttons live in. Flipped, so a button's stored
/// position reads top-down like the page.
final class PageButtonLayer: NSView {
    override var isFlipped: Bool { true }

    /// The layer covers the whole page so buttons can sit anywhere, but only
    /// the buttons themselves should take a click: everything else belongs to
    /// the text or the drawing underneath.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}
