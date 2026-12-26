//
//  ScreenshotTextOverlay.swift
//  Easydict
//
//  Created by msanuk on 2026/12/26.
//  Copyright © 2026 izual. All rights reserved.
//

import AppKit
import VisionKit

/// Highlights the text of a screenshot so that any part of it can be selected.
///
/// Drags that start outside the text, scrolling and unused keys reach the superview.
final class ScreenshotTextOverlay: NSView {
    // MARK: Lifecycle

    /// - Parameter onFailure: Called when there is no text to select.
    init(image: CGImage, frame: CGRect, onFailure: @escaping () -> ()) {
        self.onFailure = onFailure
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
        textView.frame = bounds
        textView.autoresizingMask = [.width, .height]
        textView.preferredInteractionTypes = .textSelection
        textView.isSupplementaryInterfaceHidden = true
        addSubview(textView)
        addSpinner()
        recognize(image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    deinit { task?.cancel() }

    // MARK: Internal

    static var isSupported: Bool { ImageAnalyzer.isSupported }

    var hasSelection: Bool { textView.hasActiveTextSelection }

    /// Takes the mouse only on or right next to text. Right clicks also stay with the superview and its menu.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard NSApp.currentEvent?.type != .rightMouseDown else { return nil }
        var location = textView.convert(point, from: superview)
        // `hasText(at:)` measures from the top, although the view is not flipped.
        location.y = textView.bounds.height - location.y
        let reach: CGFloat = 8
        let isNearText = [(0, 0), (-reach, 0), (reach, 0), (0, -reach), (0, reach)].contains { x, y in
            textView.hasText(at: CGPoint(x: location.x + x, y: location.y + y))
        }
        return isNearText ? super.hitTest(point) : nil
    }

    /// Copies the selection, or all text when nothing is selected.
    /// - Returns: `false` while the text is still being recognized.
    func copyText() -> Bool {
        guard let analysis = textView.analysis else { return false }
        if !hasSelection {
            analysis.transcript.copyToPasteboard()
        } else if #available(macOS 14.0, *) {
            textView.selectedText.copyToPasteboard()
        } else {
            window?.firstResponder?.tryToPerform(#selector(NSText.copy(_:)), with: nil)
        }
        AppToast.showCopied()
        return true
    }

    func clearSelection() {
        textView.resetSelection()
    }

    // MARK: Private

    /// Reused because loading its models can be slow.
    private static let analyzer = ImageAnalyzer()

    private let onFailure: () -> ()
    private let textView = ImageAnalysisOverlayView()
    private let spinner = NSVisualEffectView()
    private var task: Task<(), Never>?

    private func addSpinner() {
        let indicator = NSProgressIndicator()
        indicator.style = .spinning
        indicator.controlSize = .small
        indicator.startAnimation(nil)
        indicator.translatesAutoresizingMaskIntoConstraints = false
        spinner.material = .menu
        spinner.state = .active
        spinner.wantsLayer = true
        spinner.layer?.cornerRadius = 8
        spinner.layer?.masksToBounds = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.addSubview(indicator)
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.widthAnchor.constraint(equalToConstant: 32),
            spinner.heightAnchor.constraint(equalToConstant: 32),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
            indicator.centerXAnchor.constraint(equalTo: spinner.centerXAnchor),
            indicator.centerYAnchor.constraint(equalTo: spinner.centerYAnchor),
        ])
    }

    private func recognize(_ image: CGImage) {
        task = Task { [weak self] in
            let result: Result<ImageAnalysis, Error>
            do {
                result = try await .success(
                    Self.analyzer.analyze(image, orientation: .up, configuration: .init(.text))
                )
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled else { return }
            self?.finish(result)
        }
    }

    private func finish(_ result: Result<ImageAnalysis, Error>) {
        spinner.removeFromSuperview()
        switch result {
        case let .success(analysis) where analysis.hasResults(for: .text):
            textView.analysis = analysis
            textView.selectableItemsHighlighted = true
        case .success:
            fail(NSLocalizedString("ocr.empty_result", comment: ""))
        case let .failure(error):
            fail(error.localizedDescription)
        }
    }

    private func fail(_ message: String) {
        AppToast.banner(message, kind: .error, on: window?.screen)
        onFailure()
    }
}
