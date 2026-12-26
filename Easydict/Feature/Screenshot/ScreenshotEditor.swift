//
//  ScreenshotEditor.swift
//  Easydict
//
//  Created by msanuk on 2026/12/26.
//  Copyright © 2026 izual. All rights reserved.
//

import AppKit
import Combine
import SFSafeSymbols
import UniformTypeIdentifiers

// MARK: - ScreenshotEditor

/// Annotates a captured area in place. The image reaches the disk only when the user saves it.
@MainActor
final class ScreenshotEditor {
    // MARK: Internal

    static let shared = ScreenshotEditor()

    var isActive: Bool { panel != nil }

    /// Places the toolbar below the image, then above it, then inside when neither side has room.
    static func toolbarOrigin(size: CGSize, image: CGRect, visible: CGRect) -> CGPoint {
        let gap: CGFloat = 8
        let x = max(visible.minX + gap, min(image.maxX - size.width, visible.maxX - size.width - gap))
        var y = image.minY - gap - size.height
        if y < visible.minY { y = image.maxY + gap }
        if y + size.height > visible.maxY { y = max(image.minY, visible.minY) + gap }
        return CGPoint(x: x, y: y)
    }

    /// - Parameter rect: The captured area in screen points with a top-left origin.
    func show(_ image: NSImage, screen: NSScreen, rect: CGRect, anchor: CGPoint) {
        close()
        guard let cgImage = image.toCGImage() else { return }
        source = Source(image: image, screen: screen, anchor: anchor)

        let frame = CGRect(
            x: screen.frame.minX + rect.minX, y: screen.frame.maxY - rect.maxY,
            width: rect.width, height: rect.height
        )
        let canvas = ScreenshotCanvasView(image: cgImage, size: rect.size)
        canvas.onCommand = { [weak self] in self?.perform($0) }
        let panel = ScreenshotPanel(content: canvas, frame: frame, level: .popUpMenu)

        let toolbar = ScreenshotToolbar(canvas: canvas) { [weak self] in self?.perform($0) }
        let toolbarSize = toolbar.fittingSize
        let toolbarPanel = ScreenshotPanel(
            content: toolbar,
            frame: CGRect(
                origin: Self.toolbarOrigin(size: toolbarSize, image: frame, visible: screen.visibleFrame),
                size: toolbarSize
            ),
            level: .popUpMenu
        )
        // Keep typing and shortcuts on the canvas after a toolbar click.
        toolbarPanel.acceptsKey = false

        self.panel = panel
        self.canvas = canvas
        self.toolbar = toolbar
        BackgroundCursor.isEnabled = true
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(canvas)
        panel.addChildWindow(toolbarPanel, ordered: .above)
    }

    /// Runs the regular screenshot translation on the unannotated capture.
    func translate() {
        guard let source else { return }
        close()
        QueryWindowManager.shared.translateScreenshot(source.image, screen: source.screen, point: source.anchor)
    }

    /// Lets text be selected first. The next call copies the selection, or all text without one.
    func copyText() {
        guard let source, let canvas else { return }
        if let overlay = canvas.textOverlay {
            if overlay.copyText() { close() }
            return
        }
        if ScreenshotTextOverlay.isSupported {
            canvas.beginSelectingText()
            return
        }
        close()
        QueryWindowManager.shared.background.recognize(source.image, screen: source.screen, point: source.anchor)
    }

    func close() {
        guard let panel else { return }
        panel.childWindows?.forEach { $0.close() }
        panel.close()
        NSCursor.arrow.set()
        BackgroundCursor.isEnabled = false
        self.panel = nil
        canvas = nil
        toolbar = nil
        source = nil
    }

    // MARK: Private

    private struct Source {
        let image: NSImage
        let screen: NSScreen
        let anchor: CGPoint
    }

    private var source: Source?
    private var panel: ScreenshotPanel?
    private var canvas: ScreenshotCanvasView?
    private var toolbar: ScreenshotToolbar?

    private func perform(_ command: ScreenshotCanvasView.Command) {
        switch command {
        case .copy:
            guard let panel, let image = canvas?.renderedImage(),
                  NSPasteboard.general.setScreenshot(image, size: panel.frame.size)
            else {
                NSSound.beep()
                return
            }
            close()
            AppToast.showCopied()
        case .pin:
            guard let panel, let source, let image = canvas?.renderedImage() else { return }
            PinnedScreenshotView.pin(image, original: source.image, frame: panel.frame)
            close()
        case .save:
            guard let panel, let image = canvas?.renderedImage() else { return }
            ScreenshotSaver.save(image, size: panel.frame.size, from: panel) { [weak self] in
                // A new capture may have replaced this one while the save panel was open.
                if self?.panel === panel { self?.close() }
            }
        case .copyText:
            copyText()
        case .translate:
            translate()
        case .close:
            close()
        case let .select(tool):
            toolbar?.select(tool)
        case let .resize(change):
            toolbar?.resize(by: change)
        }
    }
}

// MARK: - ScreenshotPanel

/// A borderless panel that takes keyboard input without activating Easydict.
final class ScreenshotPanel: NSPanel {
    // MARK: Lifecycle

    init(content: NSView, frame: CGRect, level: NSWindow.Level) {
        super.init(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        self.level = level
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        allowsToolTipsWhenApplicationIsInactive = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = content
        setFrame(frame, display: false)
    }

    // MARK: Internal

    override var canBecomeKey: Bool { acceptsKey }

    var acceptsKey = true
}

// MARK: - ScreenshotToolbar

private final class ScreenshotToolbar: NSVisualEffectView {
    // MARK: Lifecycle

    init(canvas: ScreenshotCanvasView, perform: @escaping (ScreenshotCanvasView.Command) -> ()) {
        self.canvas = canvas
        super.init(frame: .zero)
        material = .menu
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true

        for tool in ScreenshotTool.allCases {
            let button = ScreenshotToolbarButton(symbol: tool.icon, toolTip: "\(tool.title) (\(tool.rawValue + 1))")
            button.clickBlock = { [weak self] _ in self?.select(tool) }
            toolButtons.append(button)
        }
        for color in Self.colors {
            let button = ScreenshotToolbarButton(swatch: color)
            button.clickBlock = { [weak self] _ in self?.select(color) }
            colorButtons.append(button)
        }
        undoButton.clickBlock = { [weak canvas] _ in canvas?.undo() }
        let actions: [(SFSymbol, String, ScreenshotCanvasView.Command)] = [
            (.characterBubble, NSLocalizedString("menubar.screenshot_translate", comment: "") + " (T)", .translate),
            (.pin, NSLocalizedString("screenshot.editor.pin", comment: "") + " (P)", .pin),
            (.squareAndArrowDown, NSLocalizedString("screenshot.editor.save", comment: "") + " (S)", .save),
            (.xmark, NSLocalizedString("screenshot.editor.close", comment: "") + " (Esc)", .close),
            (.docOnDoc, NSLocalizedString("screenshot.editor.copy", comment: "") + " (↩)", .copy),
        ]
        let actionButtons = actions.map { symbol, toolTip, command in
            let button = ScreenshotToolbarButton(symbol: symbol, toolTip: toolTip)
            button.clickBlock = { _ in perform(command) }
            return button
        }

        textButton.clickBlock = { _ in perform(.copyText) }
        sizeSlider.target = self
        sizeSlider.action = #selector(applySize)
        sizeSlider.doubleValue = canvas.lineWidth

        let controls: [[NSView]] = [
            toolButtons, colorButtons, [sizePreview, sizeSlider], [undoButton], [textButton] + actionButtons,
        ]
        let groups = controls.map { views in
            let group = NSStackView(views: views)
            group.spacing = 4
            return group
        }
        let stack = NSStackView(views: groups)
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        canvas.onAnnotationsChange = { [weak self] in self?.updateUndo() }
        canvas.onTextSelectionModeChange = { [weak self] in self?.updateMode() }
        select(canvas.tool)
        select(Self.colors[0])
        updateUndo()
        applySize()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Internal

    func select(_ tool: ScreenshotTool) {
        guard let canvas else { return }
        canvas.tool = tool
        canvas.window?.invalidateCursorRects(for: canvas)
        updateMode()
    }

    func resize(by change: CGFloat) {
        sizeSlider.doubleValue += change
        applySize()
    }

    // MARK: Private

    private static let colors: [NSColor] = [.systemRed, .systemYellow, .systemGreen, .systemBlue]

    private weak var canvas: ScreenshotCanvasView?
    private var toolButtons: [ScreenshotToolbarButton] = []
    private var colorButtons: [ScreenshotToolbarButton] = []
    private let undoButton = ScreenshotToolbarButton(
        symbol: .arrowUturnBackward, toolTip: NSLocalizedString("screenshot.editor.undo", comment: "") + " (⌘Z)"
    )

    private let textButton = ScreenshotToolbarButton(symbol: .textViewfinder, toolTip: "")
    private let sizePreview = NSImageView()
    private let sizeSlider = ScreenshotSizeSlider()

    /// Sets the line width and font size, and shows the line width as a dot.
    @objc
    private func applySize() {
        guard let canvas else { return }
        let width = CGFloat(sizeSlider.doubleValue.rounded())
        canvas.lineWidth = width
        sizePreview.image = NSImage(size: CGSize(width: 14, height: 14), flipped: false) { rect in
            NSColor.labelColor.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: (rect.width - width) / 2, dy: (rect.height - width) / 2)).fill()
            return true
        }
    }

    /// Highlights either the annotation tool or text selection.
    private func updateMode() {
        guard let canvas else { return }
        let isSelectingText = canvas.textOverlay != nil
        for (index, button) in toolButtons.enumerated() {
            button.isChosen = !isSelectingText && index == canvas.tool.rawValue
        }
        textButton.isChosen = isSelectingText
        let title = isSelectingText
            ? NSLocalizedString("screenshot.editor.copy_text", comment: "")
            : NSLocalizedString("screenshot.editor.select_text", comment: "")
        textButton.toolTip = title + " (C)"
    }

    private func select(_ color: NSColor) {
        canvas?.color = color
        for (index, button) in colorButtons.enumerated() { button.isChosen = Self.colors[index] == color }
    }

    private func updateUndo() {
        undoButton.isEnabled = canvas?.annotations.isEmpty == false
    }
}

// MARK: - ScreenshotSizeSlider

private final class ScreenshotSizeSlider: NSSlider {
    // MARK: Lifecycle

    init() {
        super.init(frame: .zero)
        minValue = ScreenshotAnnotation.lineWidths.lowerBound
        maxValue = ScreenshotAnnotation.lineWidths.upperBound
        controlSize = .small
        toolTip = NSLocalizedString("screenshot.editor.size", comment: "") + " (− / +)"
        widthAnchor.constraint(equalToConstant: 72).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Internal

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - ScreenshotToolbarButton

final class ScreenshotToolbarButton: QueryButton {
    // MARK: Lifecycle

    convenience init(symbol: SFSymbol, toolTip: String) {
        self.init(frame: .zero)
        image = NSImage(systemSymbol: symbol).withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        self.toolTip = toolTip
        fixSize()
    }

    convenience init(swatch color: NSColor) {
        self.init(frame: .zero)
        image = NSImage(size: CGSize(width: 14, height: 14), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        fixSize()
    }

    // MARK: Internal

    /// Selection uses an outline as well as color.
    var isChosen = false { didSet { updateAppearance() } }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateAppearance() {
        super.updateAppearance()
        if isChosen { contentTintColor = .controlAccentColor }
        layer?.borderWidth = isChosen ? 1.5 : 0
        layer?.borderColor = NSColor.controlAccentColor.cgColor
    }

    // MARK: Private

    private func fixSize() {
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 28).isActive = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true
    }
}

extension ScreenshotTool {
    fileprivate var icon: SFSymbol {
        switch self {
        case .rectangle: .rectangle
        case .arrow: .arrowUpRight
        case .pen: .scribble
        case .text: .textformat
        }
    }

    fileprivate var title: String {
        switch self {
        case .rectangle: NSLocalizedString("screenshot.editor.rectangle", comment: "")
        case .arrow: NSLocalizedString("screenshot.editor.arrow", comment: "")
        case .pen: NSLocalizedString("screenshot.editor.pen", comment: "")
        case .text: NSLocalizedString("screenshot.editor.text", comment: "")
        }
    }
}

// MARK: - ScreenshotSaver

/// Saves a screenshot as PNG at a place the user picks.
@MainActor
enum ScreenshotSaver {
    // MARK: Internal

    /// Saving again while the panel is open makes it save the latest image instead.
    /// - Parameter onSave: Runs after the file is written, not when the user cancels.
    static func save(_ image: CGImage, size: CGSize, from window: NSWindow, onSave: @escaping () -> () = {}) {
        request = Request(image: image, size: size, window: window, onSave: onSave)
        // The editor sits above menus, so it would cover the save panel.
        for window in [window] + (window.childWindows ?? [])
            where !loweredWindows.contains(where: { $0.window === window }) {
            loweredWindows.append((window, window.level))
            window.level = .floating
        }

        if let savePanel {
            savePanel.makeKeyAndOrderFront(nil)
            return
        }
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        savePanel.canCreateDirectories = true
        savePanel.nameFieldStringValue = "Easydict_\(String.fileTimestampFormatter().string(from: .now)).png"
        self.savePanel = savePanel
        savePanel.level = .modalPanel

        let previousApp = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        savePanel.begin { response in
            self.savePanel = nil
            for (window, level) in loweredWindows { window.level = level }
            loweredWindows = []
            guard let request else { return }
            self.request = nil
            let returnsFocus = previousApp.map { $0 != .current && $0.activate(options: []) } ?? false
            if response == .OK, let url = savePanel.url {
                do {
                    try NSBitmapImageRep.screenshot(request.image, size: request.size).pngData()
                        .write(to: url, options: .atomic)
                    request.onSave()
                    return
                } catch {
                    logError("Save screenshot failed: \(error)")
                    AppToast.banner(error.localizedDescription, kind: .error, on: request.window.screen)
                }
            }
            focus(request.window, afterDeactivation: returnsFocus)
        }
    }

    /// A new capture would cover an open save panel.
    static func cancel() {
        savePanel?.cancel(nil)
    }

    // MARK: Private

    private struct Request {
        let image: CGImage
        let size: CGSize
        let window: NSWindow
        let onSave: () -> ()
    }

    private static var request: Request?
    /// Windows moved below the save panel, with the levels to restore when it closes.
    private static var loweredWindows: [(window: NSWindow, level: NSWindow.Level)] = []
    private static var savePanel: NSSavePanel?
    private static var focusReturn: AnyCancellable?

    /// Easydict takes the key window away when it deactivates, so the screenshot gets it back afterwards.
    private static func focus(_ window: NSWindow, afterDeactivation: Bool) {
        guard afterDeactivation, NSApp.isActive else {
            if window.isVisible { window.makeKeyAndOrderFront(nil) }
            return
        }
        // The key window changes right after this notification, so wait for the next run loop pass.
        focusReturn = NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .first()
            .receive(on: DispatchQueue.main)
            .sink { [weak window] _ in
                if let window, window.isVisible { window.makeKeyAndOrderFront(nil) }
            }
    }
}

extension NSBitmapImageRep {
    /// Keeps the on-screen size of Retina captures.
    fileprivate static func screenshot(_ image: CGImage, size: CGSize) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(cgImage: image)
        bitmap.size = size
        return bitmap
    }

    fileprivate func pngData() throws -> Data {
        guard let data = representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

extension NSPasteboard {
    /// Offers PNG and TIFF.
    func setScreenshot(_ image: CGImage, size: CGSize) -> Bool {
        let bitmap = NSBitmapImageRep.screenshot(image, size: size)
        guard let png = try? bitmap.pngData(),
              let tiff = bitmap.tiffRepresentation
        else { return false }
        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        item.setData(tiff, forType: .tiff)
        clearContents()
        return writeObjects([item])
    }
}
