import AppKit
import SwiftUI

// The settings preview and desktop windows share measurement and drawing.
@MainActor
struct VocabularyRenderer {
    static func draw(entry: VocabularyEntry?, preferences: TextPreferences, in bounds: NSRect) {
        guard let entry = entry, let context = NSGraphicsContext.current?.cgContext else { return }
        let layout = VocabularyTextLayout.make(entry: entry, preferences: preferences, bounds: bounds)
        context.saveGState()
        context.clip(to: bounds)
        if preferences.appearance == .backed, let first = layout.blocks.first {
            let blockBounds = layout.blocks.dropFirst().reduce(first.frame) { $0.union($1.frame) }
            NSColor.black.withAlphaComponent(0.76).setFill()
            NSBezierPath(roundedRect: blockBounds.insetBy(dx: -12, dy: -10), xRadius: 12, yRadius: 12).fill()
        }
        context.clip(to: layout.safeBounds)
        for block in layout.blocks {
            block.text.draw(with: block.frame,
                options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine])
        }
        context.restoreGState()
    }
}

final class OverlayContentView: NSView {
    var entry: VocabularyEntry?
    var preferences = TextPreferences()
    var safeBounds: NSRect?
    var isPreview = false
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        if isPreview {
            NSColor(calibratedWhite: 0.16, alpha: 1).setFill()
            bounds.fill()
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            context.saveGState()
            context.scaleBy(x: bounds.width / 800, y: bounds.height / 500)
            VocabularyRenderer.draw(entry: entry, preferences: preferences,
                                     in: NSRect(x: 0, y: 0, width: 800, height: 500))
            context.restoreGState()
        } else {
            VocabularyRenderer.draw(entry: entry, preferences: preferences, in: safeBounds ?? bounds)
        }
    }
}

struct VocabularyPreview: NSViewRepresentable {
    var entry: VocabularyEntry?
    var preferences: TextPreferences
    func makeNSView(context: Context) -> OverlayContentView {
        let view = OverlayContentView()
        view.isPreview = true
        return view
    }
    func updateNSView(_ view: OverlayContentView, context: Context) {
        view.entry = entry
        view.preferences = preferences
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel("Desktop text preview")
        let layout = VocabularyTextLayout.make(entry: entry, preferences: preferences,
            bounds: NSRect(x: 0, y: 0, width: 800, height: 500))
        view.setAccessibilityValue(layout.blocks.map { $0.text.string }.joined(separator: "\n"))
        view.needsDisplay = true
    }
}
