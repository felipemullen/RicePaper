import AppKit

@main
struct RenderFixtures {
    @MainActor static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/ricepaper-render-fixtures")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let normal = VocabularyEntry(word: "言葉", reading: "ことば", romaji: "kotoba",
            definition: "word; language; speech", japaneseSentence: "新しい言葉を覚えます。",
            englishSentence: "I learn a new word.")
        var long = normal
        long.word = "日本語と英語が混在する長い見出し Mixed writing"
        long.definition = String(repeating: "A long English definition with several senses; ", count: 150)
        long.japaneseSentence = String(repeating: "新しい言葉を覚えて、毎日の会話で使います。", count: 30)
        long.englishSentence = String(repeating: "We learn words and use them in daily conversation. ", count: 30)
        for anchor in TextAnchor.allCases {
            var preferences = TextPreferences()
            preferences.anchor = anchor
            try render(normal, preferences, name: "anchor-\(anchor.rawValue)", directory: directory)
        }
        for scale in [1, 2] {
            for textScale in [0.5, 1.0] {
                var preferences = TextPreferences()
                preferences.primaryScale = textScale
                preferences.secondaryScale = textScale
                preferences.anchor = .bottomRight
                try render(long, preferences, name: "long-\(textScale)-\(scale)x", backingScale: scale, directory: directory)
            }
        }
        var hidden = TextPreferences()
        hidden.word = false; hidden.reading = false; hidden.romaji = false
        hidden.definition = false; hidden.japaneseSentence = false; hidden.englishSentence = false
        try render(normal, hidden, name: "all-hidden", directory: directory)
        try contactSheet(normal, directory: directory)
        print("Rendered 15 PNG fixtures to \(directory.path)")
    }

    @MainActor private static func contactSheet(_ entry: VocabularyEntry, directory: URL) throws {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1920, pixelsHigh: 1200,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        let context = graphics.cgContext
        context.translateBy(x: 0, y: 1200); context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        for anchor in TextAnchor.allCases {
            context.saveGState()
            context.translateBy(x: CGFloat(anchor.rawValue % 3) * 640, y: CGFloat(anchor.rawValue / 3) * 400)
            NSColor(calibratedWhite: anchor.rawValue % 2 == 0 ? 0.15 : 0.22, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 640, height: 400).fill()
            NSAttributedString(string: anchor.name, attributes: [.font: NSFont.systemFont(ofSize: 14),
                .foregroundColor: NSColor.lightGray]).draw(at: NSPoint(x: 8, y: 4))
            context.translateBy(x: 0, y: 20); context.scaleBy(x: 0.5, y: 0.5)
            var preferences = TextPreferences(); preferences.anchor = anchor
            VocabularyRenderer.draw(entry: entry, preferences: preferences,
                in: NSRect(x: 0, y: 0, width: 1280, height: 760))
            context.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("anchors-contact-sheet.png"))
    }

    @MainActor private static func render(_ entry: VocabularyEntry, _ preferences: TextPreferences,
        name: String, backingScale: Int = 1, directory: URL) throws {
        let width = 1280, height = 800
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * backingScale,
            pixelsHigh: height * backingScale, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let context = graphics.cgContext
        context.scaleBy(x: CGFloat(backingScale), y: CGFloat(backingScale))
        NSColor(calibratedWhite: 0.18, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        VocabularyRenderer.draw(entry: entry, preferences: preferences,
            in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name + ".png"))
    }
}
