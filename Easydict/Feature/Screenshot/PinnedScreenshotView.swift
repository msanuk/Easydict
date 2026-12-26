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

// MARK: - PinnedScreenshotView

/// A screenshot kept above other windows. Drag to move, scroll or pinch to zoom; double-click or press Esc to close.
final class PinnedScreenshotView: NSView, NSMenuItemValidation {
    // MARK: Lifecycle

    private init(image: CGImage, original: NSImage, size: CGSize) {
        self.image = image
        self.original = original
        self.originalSize = size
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

    /// Layer contents scale without redrawing the image at every zoom step.
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.contents = image
        layer?.contentsGravity = .resize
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

    override func scrollWheel(with event: NSEvent) {
        // Momentum would keep zooming after the fingers lift.
        guard event.momentumPhase.isEmpty else { return }
        // Up always zooms in, whether or not natural scrolling is on.
        let delta = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
        let step = event.hasPreciseScrollingDeltas ? delta / 200 : max(-3, min(delta, 3)) / 10
        zoom(to: scale * exp(step), around: NSEvent.mouseLocation)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let isSelectingText = textOverlay != nil
        for (title, action, key) in [
            (
                NSLocalizedString("screenshot.editor.copy", comment: ""),
                #selector(copyImage),
                isSelectingText ? "" : "c"
            ),
            (NSLocalizedString("screenshot.editor.save", comment: ""), #selector(saveImage), "s"),
            (NSLocalizedString("screenshot.editor.select_text", comment: ""), #selector(toggleTextSelection), ""),
            (
                NSLocalizedString("screenshot.editor.copy_text", comment: ""),
                #selector(copyText),
                isSelectingText ? "c" : ""
            ),
            (NSLocalizedString("menubar.screenshot_translate", comment: ""), #selector(translate), ""),
            ("", nil, ""),
            (NSLocalizedString("screenshot.editor.zoom_in", comment: ""), #selector(zoomIn), "+"),
            (NSLocalizedString("screenshot.editor.zoom_out", comment: ""), #selector(zoomOut), "-"),
            (NSLocalizedString("screenshot.editor.actual_size", comment: ""), #selector(zoomToActualSize), "0"),
            ("", nil, ""),
            (NSLocalizedString("screenshot.editor.close", comment: ""), #selector(closePin), ""),
        ] as [(String, Selector?, String)] {
            guard let action else {
                menu.addItem(.separator())
                continue
            }
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        return menu
    }

    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape {
            if textOverlay == nil { closePin() } else { endSelectingText() }
        } else if event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  event.shortcutCharacter == "c" {
            // Without Live Text there is nothing to select, so all text is copied.
            if textOverlay == nil, ScreenshotTextOverlay.isSupported { toggleTextSelection() } else { copyText() }
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        switch (event.shortcutCharacter, modifiers) {
        case ("c", .command): if textOverlay == nil { copyImage() } else { copyText() }
        case ("s", .command): saveImage()
        // "+" needs Shift on some keyboard layouts.
        case ("+", .command), ("+", [.command, .shift]), ("=", .command), ("=", [.command, .shift]): zoomIn()
        case ("-", .command): zoomOut()
        case ("0", .command): zoomToActualSize()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    /// Scales the image while the point under the pointer stays in place.
    static func zoomedFrame(_ frame: CGRect, to size: CGSize, around anchor: CGPoint) -> CGRect {
        CGRect(
            x: (anchor.x - (anchor.x - frame.minX) * size.width / frame.width).rounded(),
            y: (anchor.y - (anchor.y - frame.minY) * size.height / frame.height).rounded(),
            width: size.width.rounded(), height: size.height.rounded()
        )
    }

    static func pin(_ image: CGImage, original: NSImage, frame: CGRect) {
        let view = PinnedScreenshotView(image: image, original: original, size: frame.size)
        let panel = ScreenshotPanel(content: view, frame: frame, level: .floating)
        // The system shadow has a fixed size, so a smaller one is drawn in a window behind the image.
        panel.hasShadow = false
        let shadow = ScreenshotPanel(
            content: PinnedScreenshotShadowView(), frame: PinnedScreenshotShadowView.frame(around: frame),
            level: .floating
        )
        shadow.hasShadow = false
        shadow.acceptsKey = false
        shadow.ignoresMouseEvents = true
        panels.insert(panel)
        updateMagnifyMonitors()
        panel.orderFrontRegardless()
        // Attached to a hidden window, it would not always appear.
        panel.addChildWindow(shadow, ordered: .below)
        panel.makeFirstResponder(view)
        // No enter event arrives when the pointer is already inside.
        view.showCloseButton(frame.contains(NSEvent.mouseLocation))
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleTextSelection):
            menuItem.state = textOverlay == nil ? .off : .on
            return ScreenshotTextOverlay.isSupported
        case #selector(zoomIn): return scale < scaleRange.upperBound
        case #selector(zoomOut): return scale > scaleRange.lowerBound
        case #selector(zoomToActualSize): return scale != 1
        default: return true
        }
    }

    // MARK: Private

    /// AppKit does not retain visible windows created in code.
    private static var magnifyMonitors: [Any] = []
    /// The pin being pinched. It stays the target even if the pointer ends up outside.
    private static weak var magnifiedPin: PinnedScreenshotView?

    private static var panels: Set<ScreenshotPanel> = []

    private let image: CGImage
    private let original: NSImage
    private let originalSize: CGSize
    private var scale: CGFloat = 1
    private var textOverlay: ScreenshotTextOverlay?
    private let closeButton: ScreenshotToolbarButton = {
        let button = ScreenshotToolbarButton(
            symbol: .xmark, toolTip: NSLocalizedString("screenshot.editor.close", comment: "") + " (Esc)"
        )
        button.style = .model
        return button
    }()

    /// Keeps a pin large enough to grab, and its window small enough for the system to draw.
    private var scaleRange: ClosedRange<CGFloat> {
        let smallest = max(0.25, 24 / min(originalSize.width, originalSize.height))
        let largest = min(4, 5000 / max(originalSize.width, originalSize.height))
        return min(1, smallest) ... max(1, largest)
    }

    /// A pinch can be sent to the frontmost app instead of the pin under the pointer, so both are observed.
    private static func updateMagnifyMonitors() {
        if panels.isEmpty {
            magnifyMonitors.forEach(NSEvent.removeMonitor)
            magnifyMonitors = []
        } else if magnifyMonitors.isEmpty {
            magnifyMonitors = [
                NSEvent.addLocalMonitorForEvents(matching: .magnify) { magnify(with: $0) ? nil : $0 },
                NSEvent.addGlobalMonitorForEvents(matching: .magnify) { _ = magnify(with: $0) },
            ].compactMap { $0 }
        }
    }

    /// - Returns: Whether a pin handled the pinch.
    private static func magnify(with event: NSEvent) -> Bool {
        if event.phase.contains(.began) || magnifiedPin == nil {
            let number = NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
            magnifiedPin = panels.first { $0.windowNumber == number }?.contentView as? PinnedScreenshotView
        }
        guard let pin = magnifiedPin else { return false }
        pin.zoom(to: pin.scale * (1 + event.magnification), around: NSEvent.mouseLocation)
        if !event.phase.isDisjoint(with: [.ended, .cancelled]) { magnifiedPin = nil }
        return true
    }

    private func zoom(to newScale: CGFloat, around anchor: CGPoint) {
        guard let window else { return }
        let newScale = min(max(newScale, scaleRange.lowerBound), scaleRange.upperBound)
        guard newScale != scale else { return }
        scale = newScale
        let size = CGSize(width: originalSize.width * scale, height: originalSize.height * scale)
        let frame = Self.zoomedFrame(window.frame, to: size, around: anchor)
        window.setFrame(frame, display: true)
        window.childWindows?.forEach {
            $0.setFrame(PinnedScreenshotShadowView.frame(around: frame), display: true)
        }
        showCloseButton(frame.contains(NSEvent.mouseLocation))
    }

    private func zoomAroundCenter(to newScale: CGFloat) {
        guard let frame = window?.frame else { return }
        zoom(to: newScale, around: CGPoint(x: frame.midX, y: frame.midY))
    }

    @objc
    private func zoomIn() {
        zoomAroundCenter(to: scale * 1.25)
    }

    @objc
    private func zoomOut() {
        zoomAroundCenter(to: scale / 1.25)
    }

    @objc
    private func zoomToActualSize() {
        zoomAroundCenter(to: 1)
    }

    private func showCloseButton(_ isInside: Bool) {
        // On a tiny pin the button would cover the content; the other ways to close remain.
        closeButton.isHidden = !isInside || min(bounds.width, bounds.height) < 56
    }

    @objc
    private func copyImage() {
        guard NSPasteboard.general.setScreenshot(image, size: originalSize) else {
            NSSound.beep()
            return
        }
        AppToast.showCopied()
    }

    @objc
    private func saveImage() {
        guard let window else { return }
        ScreenshotSaver.save(image, size: originalSize, from: window)
    }

    @objc
    private func toggleTextSelection() {
        guard textOverlay == nil else {
            endSelectingText()
            return
        }
        guard ScreenshotTextOverlay.isSupported, let image = original.toCGImage() else { return }
        let overlay = ScreenshotTextOverlay(image: image, frame: bounds) { [weak self] in self?.endSelectingText() }
        addSubview(overlay, positioned: .below, relativeTo: closeButton)
        textOverlay = overlay
        window?.makeKey()
    }

    private func endSelectingText() {
        textOverlay?.removeFromSuperview()
        textOverlay = nil
        window?.makeFirstResponder(self)
    }

    /// Copies the selected text, or all text when nothing is selected.
    @objc
    private func copyText() {
        if let textOverlay {
            _ = textOverlay.copyText()
            return
        }
        guard let window, let screen = window.screen else { return }
        QueryWindowManager.shared.background.recognize(
            original, screen: screen, point: CGPoint(x: window.frame.maxX, y: window.frame.minY)
        )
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
        panel.childWindows?.forEach { $0.close() }
        panel.close()
        Self.panels.remove(panel)
        Self.updateMagnifyMonitors()
    }
}

// MARK: - PinnedScreenshotShadowView

/// A shadow reaching 60% as far as the system one, which spans 14 points at the sides.
private final class PinnedScreenshotShadowView: NSView {
    // MARK: Lifecycle

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        shadowLayer.shadowColor = .black
        shadowLayer.shadowOpacity = 0.35
        shadowLayer.shadowRadius = 4.5
        shadowLayer.shadowOffset = CGSize(width: 0, height: -2.4)
        layer?.addSublayer(shadowLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Internal

    override func layout() {
        super.layout()
        shadowLayer.shadowPath = CGPath(rect: bounds.insetBy(dx: Self.margin, dy: Self.margin), transform: nil)
    }

    static func frame(around image: CGRect) -> CGRect {
        image.insetBy(dx: -margin, dy: -margin)
    }

    // MARK: Private

    private static let margin: CGFloat = 20

    /// AppKit resets the shadow of a view's own layer.
    private let shadowLayer = CALayer()
}
