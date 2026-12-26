//
//  ScreenshotCanvasView.swift
//  Easydict
//
//  Created by msanuk on 2026/12/26.
//  Copyright © 2026 izual. All rights reserved.
//

import AppKit
import Carbon

// MARK: - ScreenshotTool

enum ScreenshotTool: Int, CaseIterable {
    case rectangle
    case arrow
    case pen
    case text
}

// MARK: - ScreenshotAnnotation

/// A mark in image points, using a bottom-left origin.
struct ScreenshotAnnotation {
    // MARK: Internal

    enum Shape {
        case rectangle(CGRect)
        case arrow(from: CGPoint, to: CGPoint)
        case pen([CGPoint])
        case text(String, CGRect)
    }

    static let lineWidths: ClosedRange<CGFloat> = 1 ... 12

    let shape: Shape
    let color: NSColor
    /// Also sets the size of text, so both share one control.
    let lineWidth: CGFloat

    static func font(for lineWidth: CGFloat) -> NSFont { .boldSystemFont(ofSize: 10 + 2 * lineWidth) }

    /// Draws into the current graphics context, so the screen and exported image match.
    func draw() {
        color.set()
        switch shape {
        case let .rectangle(rect):
            stroke(NSBezierPath(rect: rect))
        case let .arrow(start, end):
            drawArrow(from: start, to: end)
        case let .pen(points):
            guard let first = points.first else { return }
            let path = NSBezierPath()
            path.move(to: first)
            points.dropFirst().forEach { path.line(to: $0) }
            stroke(path)
        case let .text(string, rect):
            let font = Self.font(for: lineWidth)
            (string as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color])
        }
    }

    // MARK: Private

    private func stroke(_ path: NSBezierPath) {
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private func drawArrow(from start: CGPoint, to end: CGPoint) {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 0 else { return }
        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLength = min(10 + 2 * lineWidth, length)
        func point(_ distance: CGFloat, _ offset: CGFloat) -> CGPoint {
            CGPoint(
                x: end.x - distance * cos(angle) - offset * sin(angle),
                y: end.y - distance * sin(angle) + offset * cos(angle)
            )
        }
        // End the shaft inside the head so its round cap does not blunt the tip.
        let shaft = NSBezierPath()
        shaft.move(to: start)
        shaft.line(to: point(headLength * 0.8, 0))
        stroke(shaft)

        let head = NSBezierPath()
        head.move(to: end)
        head.line(to: point(headLength, headLength * 0.5))
        head.line(to: point(headLength, -headLength * 0.5))
        head.close()
        head.fill()
    }
}

// MARK: - ScreenshotCanvasView

/// Displays a screenshot and collects annotations over it.
final class ScreenshotCanvasView: NSView, NSTextFieldDelegate {
    // MARK: Lifecycle

    init(image: CGImage, size: CGSize) {
        self.image = image
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.controlAccentColor.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    // MARK: Internal

    enum Command {
        case copy
        /// Starts selecting text, then copies it.
        case copyText
        case pin
        case save
        case translate
        case close
        case select(ScreenshotTool)
        case resize(by: CGFloat)
    }

    override var acceptsFirstResponder: Bool { true }

    var onCommand: ((Command) -> ())?
    var onAnnotationsChange: (() -> ())?
    var onTextSelectionModeChange: (() -> ())?

    var tool = ScreenshotTool.rectangle {
        didSet {
            commitText()
            endSelectingText()
        }
    }

    var color = NSColor.systemRed { didSet { textField?.textColor = color } }
    var lineWidth: CGFloat = 3 {
        didSet {
            guard let textField else { return }
            textField.font = ScreenshotAnnotation.font(for: lineWidth)
            fit(textField)
        }
    }

    /// Present while text in the image can be selected instead of annotating.
    private(set) var textOverlay: ScreenshotTextOverlay? {
        didSet {
            window?.invalidateCursorRects(for: self)
            onTextSelectionModeChange?()
        }
    }

    private(set) var annotations: [ScreenshotAnnotation] = [] {
        didSet {
            needsDisplay = true
            onAnnotationsChange?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.draw(image, in: bounds)
        annotations.forEach { $0.draw() }
        draft?.draw()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        let cursor: NSCursor = tool == .text ? .iBeam : .crosshair
        addCursorRect(bounds, cursor: textOverlay == nil ? cursor : .arrow)
    }

    override func mouseDown(with event: NSEvent) {
        if let textOverlay {
            textOverlay.clearSelection()
            return
        }
        let point = location(of: event)
        if textField != nil {
            commitText()
            return
        }
        if tool == .text {
            beginText(at: point)
        } else {
            dragPoints = [point]
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragPoints.first else { return }
        let point = location(of: event)
        dragPoints.append(point)
        let shape: ScreenshotAnnotation.Shape
        switch tool {
        case .rectangle:
            shape = .rectangle(CGRect(
                x: min(start.x, point.x), y: min(start.y, point.y),
                width: abs(point.x - start.x), height: abs(point.y - start.y)
            ))
        case .arrow:
            shape = .arrow(from: start, to: point)
        case .pen:
            shape = .pen(dragPoints)
        case .text:
            return
        }
        // Ignore the jitter of a plain click.
        guard draft != nil || hypot(point.x - start.x, point.y - start.y) > 3 else { return }
        draft = ScreenshotAnnotation(shape: shape, color: color, lineWidth: lineWidth)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        dragPoints = []
        guard let finished = draft else { return }
        draft = nil
        annotations.append(finished)
    }

    override func rightMouseDown(with event: NSEvent) {
        guard textOverlay?.hasSelection == true else {
            onCommand?(.close)
            return
        }
        let menu = NSMenu()
        menu.addItem(
            withTitle: NSLocalizedString("screenshot.editor.copy_text", comment: ""),
            action: #selector(copyText), keyEquivalent: "c"
        ).target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape where textOverlay != nil:
            endSelectingText()
        case kVK_Escape:
            onCommand?(.close)
        case kVK_ANSI_KeypadEnter, kVK_Return:
            onCommand?(.copy)
        default:
            guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return }
            switch Int(event.keyCode) {
            case kVK_ANSI_1: onCommand?(.select(.rectangle))
            case kVK_ANSI_2: onCommand?(.select(.arrow))
            case kVK_ANSI_3: onCommand?(.select(.pen))
            case kVK_ANSI_4: onCommand?(.select(.text))
            default:
                switch event.shortcutCharacter {
                case "c": onCommand?(.copyText)
                case "p": onCommand?(.pin)
                case "s": onCommand?(.save)
                case "t": onCommand?(.translate)
                case "-": onCommand?(.resize(by: -1))
                case "+", "=": onCommand?(.resize(by: 1))
                default: break
                }
            }
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // While typing, standard editing shortcuts belong to the text field.
        guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
              textField == nil || event.shortcutCharacter == "s"
        else { return super.performKeyEquivalent(with: event) }
        switch event.shortcutCharacter {
        case "s": onCommand?(.save)
        case "c": onCommand?(textOverlay == nil ? .copy : .copyText)
        case "z": undo()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    /// The screenshot with its annotations at the original pixel size and color space.
    func renderedImage() -> CGImage? {
        commitText()
        guard !annotations.isEmpty else { return image }
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: CGFloat(image.width) / bounds.width, y: CGFloat(image.height) / bounds.height)
        context.draw(image, in: bounds)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        annotations.forEach { $0.draw() }
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    func beginSelectingText() {
        commitText()
        guard textOverlay == nil else { return }
        let overlay = ScreenshotTextOverlay(image: image, frame: bounds) { [weak self] in self?.endSelectingText() }
        addSubview(overlay)
        textOverlay = overlay
    }

    func endSelectingText() {
        guard let overlay = textOverlay else { return }
        overlay.removeFromSuperview()
        textOverlay = nil
        window?.makeFirstResponder(self)
    }

    func undo() {
        if textField != nil {
            endText()
        } else if !annotations.isEmpty {
            annotations.removeLast()
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        if let textField { fit(textField) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            commitText()
        case #selector(NSResponder.cancelOperation(_:)):
            endText()
        default:
            return false
        }
        return true
    }

    // MARK: Private

    private let image: CGImage
    private var draft: ScreenshotAnnotation?
    private var dragPoints: [CGPoint] = []
    private var textField: NSTextField?

    @objc
    private func copyText() {
        onCommand?(.copyText)
    }

    private func location(of event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(max(point.x, 0), bounds.width), y: min(max(point.y, 0), bounds.height))
    }

    private func beginText(at point: CGPoint) {
        let field = NSTextField(string: "")
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = ScreenshotAnnotation.font(for: lineWidth)
        field.textColor = color
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = self
        field.wantsLayer = true
        field.layer?.borderWidth = 1
        field.layer?.borderColor = NSColor.controlAccentColor.cgColor
        field.sizeToFit()
        field.setFrameOrigin(CGPoint(x: point.x, y: point.y - field.frame.height / 2))
        fit(field)
        addSubview(field)
        textField = field
        window?.makeFirstResponder(field)
    }

    /// Grows with its content, moving back inside the image near an edge.
    private func fit(_ field: NSTextField) {
        let font = ScreenshotAnnotation.font(for: lineWidth)
        let textWidth = (field.stringValue as NSString).size(withAttributes: [.font: font]).width
        var frame = field.frame
        let height = field.intrinsicContentSize.height
        frame.origin.y -= (height - frame.height) / 2
        frame.size.height = height
        frame.size.width = min(max(ceil(textWidth) + 8, 48), bounds.width)
        frame.origin.x = max(0, min(frame.minX, bounds.width - frame.width))
        frame.origin.y = max(0, min(frame.minY, bounds.height - frame.height))
        field.frame = frame
    }

    private func commitText() {
        guard let field = textField else { return }
        // Commits any marked text left by an input method.
        field.validateEditing()
        let string = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        // A borderless text cell insets its content by two points.
        var rect = field.frame.insetBy(dx: 2, dy: 0)
        // Text wider than the image wraps downwards instead of being cut.
        let height = ceil((string as NSString).boundingRect(
            with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin, attributes: [.font: ScreenshotAnnotation.font(for: lineWidth)]
        ).height)
        if height > rect.height {
            rect.origin.y = max(0, rect.maxY - height)
            rect.size.height = height
        }
        endText()
        if !string.isEmpty {
            annotations.append(ScreenshotAnnotation(shape: .text(string, rect), color: color, lineWidth: lineWidth))
        }
    }

    private func endText() {
        guard let field = textField else { return }
        // Clear first: resigning the field editor can re-enter through the delegate.
        textField = nil
        field.removeFromSuperview()
        window?.makeFirstResponder(self)
    }
}

extension NSEvent {
    /// The key's character as used by menu shortcuts, which stays Latin on layouts such as Russian.
    var shortcutCharacter: String? { characters(byApplyingModifiers: .command)?.lowercased() }
}
