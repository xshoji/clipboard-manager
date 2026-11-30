import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
private final class HistoryPanel: NSPanel {
    var onSaveImage: () -> Bool = { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if isKeyWindow, attachedSheet == nil, modifiers == .command,
           event.charactersIgnoringModifiers?.lowercased() == "s", onSaveImage() {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
protocol MainWindowLifecycle: AnyObject {
    func mainWindowInstallHotkeys()
    func mainWindowUninstallHotkeys()
    func confirmClearHistory()
}

/// Creates, positions and owns the history window and its visibility lifecycle.
@MainActor
final class MainWindowCoordinator: MainWindowLifecycle {
    let settings: AppSettings
    let viewModel: HistoryViewModel
    private(set) var windowController: MainWindowController?
    private let imageSaveDirectory: URL?
    private var isSavingImage = false
    var onInstallHotkeys: () -> Void = {}
    var onUninstallHotkeys: () -> Void = {}
    var onClearHistory: () -> Void = {}
    var onShowSettings: () -> Void = {}
    var onEditImage: (ClipboardItem) -> Void = { item in
        PreviewImageEditor.shared.editImage(item: item)
    }
    var onEditCurrentImage: (CurrentClipboardSnapshot) -> Void = { snapshot in
        PreviewImageEditor.shared.editImage(snapshot: snapshot)
    }

    init(settings: AppSettings, viewModel: HistoryViewModel, imageSaveDirectory: URL?) {
        self.settings = settings
        self.viewModel = viewModel
        self.imageSaveDirectory = imageSaveDirectory
    }

    func show(focusSearch: Bool) {
        AppActivator.shared.recordBeforeShowingMainWindow()
        if windowController == nil { makeWindow(focusSearch: focusSearch) }
        else if let panel = windowController?.window as? NSPanel {
            let staysAtLastUserOrigin = windowController?.lastUserFrame?.origin == panel.frame.origin
            if staysAtLastUserOrigin || windowController?.lastUserFrame == nil { position(panel) }
        }
        viewModel.start()
        viewModel.select(nil)
        Task {
            await viewModel.refreshAndSelectLatest()
            NotificationCenter.default.post(name: .resetSelectionToTop, object: nil)
        }
        windowController?.applyLevel()
        NSApp.activate(ignoringOtherApps: true)
        windowController?.showWindow(nil)
        windowController?.window?.makeKeyAndOrderFront(nil)
        onInstallHotkeys()
        if focusSearch { NotificationCenter.default.post(name: .focusSearchField, object: nil) }
    }

    private func makeWindow(focusSearch: Bool) {
        let panel = HistoryPanel(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .utilityWindow, .fullSizeContentView],
            backing: .buffered, defer: false)
        panel.onSaveImage = { [weak self] in self?.saveSelectedImage() ?? false }
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.level = settings.isAlwaysOnTop ? .floating : .normal
        position(panel)
        // The following closures keep Infrastructure side effects
        // (`AppActivator`, `PreviewImageEditor`) out of the UI layer. `MainView`
        // and `FooterBar` depend only on these callbacks, mirroring the
        // inward-only dependency direction enforced elsewhere via the
        // `AppActivating` / `ClipboardRepositoryPort` ports (review #4).
        let activatePreviousApp: () -> Void = {
            AppActivator.shared.activatePreviousApp()
        }
        let content = MainView(focusSearch: focusSearch, viewModel: viewModel,
            onClearHistory: { [weak self] in self?.confirmClearHistory() },
            onShowSettings: { [weak self] in self?.onShowSettings() },
            onActivatePreviousApp: activatePreviousApp,
            onEditImage: onEditImage,
            onEditCurrentImage: onEditCurrentImage).environment(settings)
        panel.contentView = NSHostingView(rootView: content)
        let controller = MainWindowController(window: panel, settings: settings)
        controller.lifecycle = self
        windowController = controller
    }

    private func saveSelectedImage() -> Bool {
        guard let item = viewModel.selectedItem, item.isImage,
              let window = windowController?.window else { return false }
        guard !isSavingImage else { return true }
        isSavingImage = true
        // The current clipboard can change before the save panel has opened.
        let currentImage = item.isCurrent ? viewModel.currentSnapshot?.imageData : nil

        Task {
            defer { isSavingImage = false }
            let data = item.isCurrent ? currentImage : await viewModel.imageData(id: item.id)
            let type: UTType? = if let data { await ImageFileExport.contentType(of: data) } else { nil }
            guard window.isKeyWindow, window.attachedSheet == nil else { return }
            guard let data, let type else {
                let alert = NSAlert()
                alert.messageText = "Image could not be saved"
                alert.informativeText = "The selected image is unavailable or its format could not be read."
                _ = await alert.beginSheetModal(for: window)
                return
            }

            let panel = NSSavePanel()
            panel.title = "Save Image"
            panel.nameFieldStringValue = "Clipboard Image"
            panel.allowedContentTypes = [type]
            if let imageSaveDirectory { panel.directoryURL = imageSaveDirectory }
            panel.canCreateDirectories = true
            guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }

            do {
                try await ImageFileExport.write(data, to: url)
            } catch {
                let alert = NSAlert(error: error)
                if window.isVisible {
                    _ = await alert.beginSheetModal(for: window)
                } else {
                    alert.runModal()
                }
            }
        }
        return true
    }

    private func position(_ window: NSWindow) {
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.visibleFrame.contains(cursor) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1000, height: 640)
        let size = window.frame.size
        var origin = CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        if settings.windowPositionMode == "nearCursor" {
            origin = CGPoint(x: cursor.x - size.width / 2, y: cursor.y - size.height / 2)
            origin.x = max(visible.minX, min(origin.x, visible.maxX - size.width))
            origin.y = max(visible.minY, min(origin.y, visible.maxY - size.height))
        }
        window.setFrameOrigin(origin)
    }

    func mainWindowInstallHotkeys() { onInstallHotkeys() }
    func mainWindowUninstallHotkeys() { onUninstallHotkeys() }
    func confirmClearHistory() { onClearHistory() }
}
