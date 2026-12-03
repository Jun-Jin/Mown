import SwiftUI
import AppKit

@main
struct MownApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings.shared

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            ContentView(document: file.$document, fileURL: file.fileURL)
                .environmentObject(settings)
        }
        .commands {
            // ⌘N (File ▸ New) stays as DocumentGroup's built-in "new window".
            // New Tab keeps a fixed ⌘T (not rebindable). The view-mode commands
            // take their shortcuts from AppSettings, so the Settings ▸ Shortcuts
            // pane can rebind them.
            CommandGroup(after: .newItem) {
                Button("New Tab") { DocumentTabbing.newTab() }
                    .keyboardShortcut("t", modifiers: .command)
            }
            // Window ▸ Select Tab: ⌘1…⌘8 jump to that tab, ⌘9 to the last one,
            // matching Safari and other tabbed macOS apps. Fixed, not
            // rebindable. (Heading shortcuts use ⌥⌘1…6, so no clash.)
            CommandGroup(after: .windowArrangement) {
                Menu("Select Tab") {
                    ForEach(1...8, id: \.self) { number in
                        Button("Tab \(number)") { DocumentTabbing.selectTab(number: number) }
                            .keyboardShortcut(KeyEquivalent(Character(String(number))),
                                              modifiers: .command)
                    }
                    Button("Last Tab") { DocumentTabbing.selectLastTab() }
                        .keyboardShortcut("9", modifiers: .command)
                }
            }
            // Re-read the frontmost document from disk (⌘R) — for when another
            // program has rewritten the open file. Disabled for untitled
            // documents, which have nothing on disk to reload.
            CommandGroup(after: .saveItem) {
                ReloadDocumentMenuItem()
            }
            // Find bar for the editor. The NSTextView already enables it
            // (`usesFindBar`); SwiftUI just doesn't ship a Find menu, so these
            // items forward the standard text-finder actions to the focused
            // text view. "Find Previous" intentionally has no shortcut — the
            // conventional ⇧⌘G is taken by the Split-mode default; reach it via
            // the find bar's ‹ button (or rebind Split in Settings to free it).
            CommandGroup(after: .pasteboard) {
                Menu("Find") {
                    Button("Find…") { TextFinderCommand.perform(.showFindInterface) }
                        .keyboardShortcut("f", modifiers: .command)
                    Button("Find Next") { TextFinderCommand.perform(.nextMatch) }
                        .keyboardShortcut("g", modifiers: .command)
                    Button("Find Previous") { TextFinderCommand.perform(.previousMatch) }
                    Button("Use Selection for Find") { TextFinderCommand.perform(.setSearchString) }
                        .keyboardShortcut("e", modifiers: .command)
                }
            }
            CommandMenu("Format") {
                // Every item's shortcut comes from AppSettings (defaults defined
                // on FormatCommand), so the Settings ▸ Shortcuts pane can rebind
                // any of them.
                FormatCommandMenuItem(.bold, shortcut: settings.formatShortcut(.bold))
                FormatCommandMenuItem(.italic, shortcut: settings.formatShortcut(.italic))
                FormatCommandMenuItem(.code, shortcut: settings.formatShortcut(.code))
                FormatCommandMenuItem(.strikethrough, shortcut: settings.formatShortcut(.strikethrough))
                Divider()
                FormatCommandMenuItem(.link, shortcut: settings.formatShortcut(.link))
                Divider()
                Menu("Heading") {
                    FormatCommandMenuItem(.heading1, shortcut: settings.formatShortcut(.heading1))
                    FormatCommandMenuItem(.heading2, shortcut: settings.formatShortcut(.heading2))
                    FormatCommandMenuItem(.heading3, shortcut: settings.formatShortcut(.heading3))
                    FormatCommandMenuItem(.heading4, shortcut: settings.formatShortcut(.heading4))
                    FormatCommandMenuItem(.heading5, shortcut: settings.formatShortcut(.heading5))
                    FormatCommandMenuItem(.heading6, shortcut: settings.formatShortcut(.heading6))
                    Divider()
                    FormatCommandMenuItem(.increaseHeading, shortcut: settings.formatShortcut(.increaseHeading))
                    FormatCommandMenuItem(.decreaseHeading, shortcut: settings.formatShortcut(.decreaseHeading))
                }
                FormatCommandMenuItem(.blockquote, shortcut: settings.formatShortcut(.blockquote))
                FormatCommandMenuItem(.codeBlock, shortcut: settings.formatShortcut(.codeBlock))
                FormatCommandMenuItem(.taskToggle, shortcut: settings.formatShortcut(.taskToggle))
                Divider()
                FormatCommandMenuItem(.horizontalRule, shortcut: settings.formatShortcut(.horizontalRule))
                FormatCommandMenuItem(.insertTable, shortcut: settings.formatShortcut(.insertTable))
            }
            CommandGroup(after: .toolbar) {
                ViewModeMenuItem("Edit Mode", mode: .edit,
                                 shortcut: settings.editModeShortcut)
                ViewModeMenuItem("Preview Mode", mode: .preview,
                                 shortcut: settings.previewModeShortcut)
                ViewModeMenuItem("Split Mode", mode: .split,
                                 shortcut: settings.splitModeShortcut)
                Divider()
                // Browser-style zoom for the preview pane. Fixed ⌘+/⌘-/⌘0 to
                // match the platform convention; they drive the shared
                // `previewZoom` setting, so every window's preview tracks them.
                Button("Zoom In") { settings.zoomInPreview() }
                    .keyboardShortcut("+", modifiers: .command)
                Button("Zoom Out") { settings.zoomOutPreview() }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Actual Size") { settings.resetPreviewZoom() }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
                // Full Screen is a fixed ⌘↵, not rebindable.
                Button("Toggle Full Screen") {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                }
                .keyboardShortcut(.return, modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(settings)
        }
    }
}

/// Forwards a text-finder action up the responder chain to the focused
/// `NSTextView`, which hosts the editor's find bar. `sendAction(to: nil …)`
/// targets the first responder, so this is a no-op when the editor isn't
/// focused (e.g. preview-only mode). The action is carried on the sender's
/// `tag`, exactly as AppKit's own Find menu items do.
enum TextFinderCommand {
    static func perform(_ action: NSTextFinder.Action) {
        let item = NSMenuItem()
        item.tag = action.rawValue
        NSApp.sendAction(#selector(NSTextView.performTextFinderAction(_:)), to: nil, from: item)
    }
}

/// Applies `.keyboardShortcut` only when the setting actually has a key.
struct OptionalShortcut: ViewModifier {
    private let shortcut: KeyboardShortcutSetting

    init(_ shortcut: KeyboardShortcutSetting) { self.shortcut = shortcut }

    @ViewBuilder
    func body(content: Content) -> some View {
        if shortcut.isSet, let key = shortcut.keyEquivalent {
            content.keyboardShortcut(key, modifiers: shortcut.modifiers)
        } else {
            content
        }
    }
}

/// Action exposed by the frontmost document window so the global view-mode menu
/// items can drive only the focused window's view mode.
struct SetViewModeActionKey: FocusedValueKey {
    typealias Value = (ViewMode) -> Void
}

extension FocusedValues {
    var setViewMode: SetViewModeActionKey.Value? {
        get { self[SetViewModeActionKey.self] }
        set { self[SetViewModeActionKey.self] = newValue }
    }
}

/// Action exposed by the frontmost *file-backed* document window so the ⌘R
/// Refresh menu item reloads only the focused window — and disables itself when
/// the focused document is untitled (nothing on disk to reload).
struct ReloadDocumentActionKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var reloadDocument: ReloadDocumentActionKey.Value? {
        get { self[ReloadDocumentActionKey.self] }
        set { self[ReloadDocumentActionKey.self] = newValue }
    }
}

/// Action exposed by the frontmost editor so the global Format menu drives only
/// the focused window's editor. Absent in preview-only mode, which disables the
/// menu items.
struct FormatTextActionKey: FocusedValueKey {
    typealias Value = (InlineFormat) -> Void
}

extension FocusedValues {
    var formatText: FormatTextActionKey.Value? {
        get { self[FormatTextActionKey.self] }
        set { self[FormatTextActionKey.self] = newValue }
    }
}

/// Block-level counterpart to `formatText` for the Format menu's Tier 3 items.
struct FormatBlockActionKey: FocusedValueKey {
    typealias Value = (BlockFormat) -> Void
}

extension FocusedValues {
    var formatBlock: FormatBlockActionKey.Value? {
        get { self[FormatBlockActionKey.self] }
        set { self[FormatBlockActionKey.self] = newValue }
    }
}

/// Publishes the focused editor's formatting actions as scene values only while
/// `actions` is non-nil, so the Format menu's `@FocusedValue` items read `nil`
/// (and disable) whenever no editor is on screen (e.g. preview-only mode).
struct OptionalFormatAction: ViewModifier {
    let actions: EditorActions?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let actions {
            content
                .focusedSceneValue(\.formatText, actions.apply)
                .focusedSceneValue(\.formatBlock, actions.apply)
        } else {
            content
        }
    }
}

/// Publishes the ⌘R reload action as a scene value only while the focused
/// document is backed by a file on disk, so the Refresh menu item reads `nil`
/// (and disables) for untitled ⌘N/⌘T documents. The action targets the key
/// window, which is the focused document window at the moment ⌘R fires.
struct OptionalReloadAction: ViewModifier {
    let fileURL: URL?

    @ViewBuilder
    func body(content: Content) -> some View {
        if fileURL != nil {
            content.focusedSceneValue(\.reloadDocument) {
                DocumentReload.reload(window: NSApp.keyWindow)
            }
        } else {
            content
        }
    }
}

/// The ⌘R "Refresh" File-menu item. Fires the focused window's reload action and
/// disables when no file-backed document is focused (untitled docs, or none).
private struct ReloadDocumentMenuItem: View {
    @FocusedValue(\.reloadDocument) private var reload

    var body: some View {
        Button("Refresh") { reload?() }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(reload == nil)
    }
}

/// A Format-menu item for a `FormatCommand`. Fires the command's inline or
/// block action on the focused editor, applies its (rebindable) `shortcut`, and
/// disables when no editor is focused (e.g. preview-only mode). The shortcut is
/// passed in from `AppSettings` so the menu reflects the user's bindings.
private struct FormatCommandMenuItem: View {
    @FocusedValue(\.formatText) private var formatText
    @FocusedValue(\.formatBlock) private var formatBlock
    private let command: FormatCommand
    private let shortcut: KeyboardShortcutSetting

    init(_ command: FormatCommand, shortcut: KeyboardShortcutSetting) {
        self.command = command
        self.shortcut = shortcut
    }

    var body: some View {
        Button(command.title) {
            if let inline = command.inline { formatText?(inline) }
            else if let block = command.block { formatBlock?(block) }
        }
        .modifier(OptionalShortcut(shortcut))
        .disabled(isDisabled)
    }

    private var isDisabled: Bool {
        command.inline != nil ? formatText == nil : formatBlock == nil
    }
}

/// A menu item that switches the focused window to a specific `ViewMode`, with a
/// configurable keyboard shortcut. Disabled when no document window is focused.
private struct ViewModeMenuItem: View {
    @FocusedValue(\.setViewMode) private var setMode
    private let title: String
    private let mode: ViewMode
    private let shortcut: KeyboardShortcutSetting

    init(_ title: String, mode: ViewMode, shortcut: KeyboardShortcutSetting) {
        self.title = title
        self.mode = mode
        self.shortcut = shortcut
    }

    var body: some View {
        Button(title) { setMode?(mode) }
            .modifier(OptionalShortcut(shortcut))
            .disabled(setMode == nil)
    }
}
