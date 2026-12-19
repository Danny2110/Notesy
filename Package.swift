// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Notesy",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Notesy", targets: ["NotesyApp"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1")
    ],
    targets: [
        .executableTarget(
            name: "NotesyApp",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: ".",
            exclude: ["dist", "docs", ".build", "scripts", "Icon", "assets", "Assets.xcassets", "tools", "website", "Tests", "Notesy.icns", "Notesy_v2_large.png"],
            sources: ["Sources/NotesyApp/main.swift", "Sources/NotesyApp/NotesWorkspaceView.swift", "Sources/NotesyApp/OnboardingGuideView.swift", "Sources/NotesyApp/Theme.swift", "Sources/NotesyApp/ThemeView.swift", "Sources/NotesyApp/AppleNotesDrawings.swift", "Sources/NotesyApp/DrawingCanvasView.swift", "Sources/NotesyApp/DrawingMedia.swift", "Sources/NotesyApp/DrawingNoteImport.swift", "Sources/NotesyApp/DrawingEditorView.swift", "NoteModel.swift", "WorkspaceScrollView.swift", "LiquidGlassBoxView.swift", "HapticCanvasView.swift", "Sources/NotesyApp/AppleNotesImporter.swift", "GlassSurface.swift", "Sources/NotesyApp/Updater.swift", "Sources/NotesyApp/NoteStore.swift", "Sources/NotesyApp/StoreKeyFile.swift", "Sources/NotesyApp/KeychainService.swift", "Sources/NotesyApp/SettingsView.swift", "Sources/NotesyApp/NoteEnvelope.swift", "Sources/NotesyApp/PBKDF2Service.swift", "Sources/NotesyApp/LibraryMaintenance.swift", "Sources/NotesyApp/NoteTools.swift", "Sources/NotesyApp/ChecklistTextView.swift", "Sources/NotesyApp/NoteFindBar.swift", "Sources/NotesyApp/NoteTable.swift", "Sources/NotesyApp/TableSizePicker.swift", "Sources/NotesyApp/NoteButtons.swift", "Sources/NotesyApp/CanvasExport.swift", "Sources/NotesyApp/CanvasImageMedia.swift", "Sources/NotesyApp/NotePreviewWindow.swift", "Sources/NotesyApp/NoteTabStrip.swift", "Sources/NotesyApp/NoteChooserWindow.swift", "Sources/NotesyApp/BackupRestorePicker.swift", "Sources/NotesyApp/SpotlightIndex.swift", "Sources/NotesyApp/NoteLock.swift", "Sources/NotesyApp/StyledPopupMenu.swift"]
        ),
        .testTarget(
            name: "NotesyAppTests",
            dependencies: ["NotesyApp"],
            path: "Tests/NotesyAppTests"
        )
    ]
)