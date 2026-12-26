//
//  PinnedScreenshotView.swift
//  Easydict
//
//  Created by msanuk on 2026/12/26.
//  Copyright © 2026 izual. All rights reserved.
//

import AppKit
import Carbon
import SFSafeSymbols

/// A screenshot kept above other windows. Drag to move; double-click or press Esc to close.
final class PinnedScreenshotView: NSView {
    // MARK: Lifecycle

    private init(image: CGImage, original: NSImage, size: CGSize) {
        self.image = image
        self.original = original
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor

        closeButton.clickBlock = { [weak self] _ in self?.closePin() }
        closeButton.isHidden = true
        addSubview(closeButton)
        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
        ])
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Internal

    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.draw(image, in: bounds)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        showCloseButton(true)
    }

    override func mouseExited(with event: NSEvent) {
        showCloseButton(false)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            closePin()
        } else {
            window?.makeKey()
            window?.performDrag(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        for (title, action) in [
            (NSLocalizedString("screenshot.editor.copy", comment: ""), #selector(copyImage)),
            (NSLocalizedString("menubar.screenshot_translate", comment: ""), #selector(translate)),
            (NSLocalizedString("screenshot.editor.close", comment: ""), #selector(closePin)),
        ] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        return menu
    }

    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape { closePin() }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
              event.shortcutCharacter == "c"
        else { return super.performKeyEquivalent(with: event) }
        copyImage()
        return true
    }

    static func pin(_ image: CGImage, original: NSImage, frame: CGRect) {
        let view = PinnedScreenshotView(image: image, original: original, size: frame.size)
        let panel = ScreenshotPanel(content: view, frame: frame, level: .floating)
        panels.insert(panel)
        panel.orderFrontRegardless()
        panel.makeFirstResponder(view)
        // No enter event arrives when the pointer is already inside.
        view.showCloseButton(frame.contains(NSEvent.mouseLocation))
    }

    // MARK: Private

    /// AppKit does not retain visible windows created in code.
    private static var panels: Set<ScreenshotPanel> = []

    private let image: CGImage
    private let original: NSImage
    private let closeButton: ScreenshotToolbarButton = {
        let button = ScreenshotToolbarButton(
            symbol: .xmark, toolTip: NSLocalizedString("screenshot.editor.close", comment: "") + " (Esc)"
        )
        button.style = .model
        return button
    }()

    private func showCloseButton(_ isInside: Bool) {
        // On a tiny pin the button would cover the content; the other ways to close remain.
        closeButton.isHidden = !isInside || min(bounds.width, bounds.height) < 56
    }

    @objc
    private func copyImage() {
        guard NSPasteboard.general.setScreenshot(image, size: bounds.size) else {
            NSSound.beep()
            return
        }
        AppToast.showCopied()
    }

    @objc
    private func translate() {
        guard let window, let screen = window.screen else { return }
        QueryWindowManager.shared.translateScreenshot(
            original, screen: screen, point: CGPoint(x: window.frame.maxX, y: window.frame.minY)
        )
    }

    @objc
    private func closePin() {
        guard let panel = window as? ScreenshotPanel else { return }
        panel.close()
        Self.panels.remove(panel)
    }
}
