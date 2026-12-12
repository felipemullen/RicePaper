import AppKit

@MainActor
struct VocabularyTextLayout {
    struct Block {
        var text: NSAttributedString
        var frame: NSRect
        var truncated: Bool
    }
    var safeBounds: NSRect
    var blocks: [Block]

    static func make(entry: VocabularyEntry?, preferences p: TextPreferences, bounds: NSRect) -> VocabularyTextLayout {
        guard bounds.width > 0, bounds.height > 0, let entry = entry else {
            return VocabularyTextLayout(safeBounds: .zero, blocks: [])
        }
        let safe = bounds.insetBy(dx: min(32, bounds.width / 8), dy: min(32, bounds.height / 8))
        let fields: [(String, CGFloat, Int)] = [
            (p.word ? entry.word : "", 64 * p.primaryScale, 2),
            (p.reading ? entry.reading : "", 30 * p.secondaryScale, 2),
            (p.romaji ? entry.romaji : "", 26 * p.secondaryScale, 2),
            (p.definition ? entry.definition : "", 30 * p.secondaryScale, 6),
            (p.japaneseSentence ? entry.japaneseSentence : "", 30 * p.secondaryScale, 3),
            (p.englishSentence ? entry.englishSentence : "", 26 * p.secondaryScale, 3)
        ].filter { !$0.0.isEmpty }
        guard !fields.isEmpty else { return VocabularyTextLayout(safeBounds: safe, blocks: []) }
        let gap = min(10, safe.height / CGFloat(fields.count * 3))
        let minHeight = fields.reduce(CGFloat(0)) { $0 + ceil(NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: $1.1))) }
        let fit = min(1, (safe.height - CGFloat(fields.count - 1) * gap) / max(1, minHeight))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let shadow = NSShadow()
        let darkText = p.appearance == .dark
        shadow.shadowColor = (darkText ? NSColor.white : NSColor.black).withAlphaComponent(0.9)
        shadow.shadowBlurRadius = 5
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        let values = fields.map { text, size, cap -> (NSAttributedString, CGFloat, Int) in
            let font = NSFont.systemFont(ofSize: max(0.1, size * fit))
            return (NSAttributedString(string: text, attributes: [
                .font: font, .foregroundColor: darkText ? NSColor.black : NSColor.white, .paragraphStyle: paragraph, .shadow: shadow
            ]), ceil(NSLayoutManager().defaultLineHeight(for: font)), cap)
        }
        let maximumWidth = max(1, min(560, safe.width))
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let width = min(maximumWidth, max(1, values.map {
            ceil($0.0.boundingRect(with: NSSize(width: maximumWidth, height: .greatestFiniteMagnitude), options: options).width)
        }.max() ?? 1))
        let targetLines = values.map { value, lineHeight, cap in
            min(cap, max(1, Int(ceil(value.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude), options: options).height / lineHeight))))
        }
        var lines = Array(repeating: 1, count: values.count)
        var height = values.reduce(CGFloat(0)) { $0 + $1.1 } + CGFloat(values.count - 1) * gap
        // Give every enabled field a line before allocating additional wrapped lines.
        var added = true
        while added {
            added = false
            for index in values.indices where lines[index] < targetLines[index] {
                if height + values[index].1 <= safe.height {
                    lines[index] += 1
                    height += values[index].1
                    added = true
                }
            }
        }
        let column = p.anchor.rawValue % 3
        let row = p.anchor.rawValue / 3
        let x = safe.minX + max(0, safe.width - width) * CGFloat(column) / 2
        var y = safe.minY + max(0, safe.height - height) * CGFloat(row) / 2
        var blocks: [Block] = []
        for index in values.indices {
            let value = values[index]
            let available = max(0, min(CGFloat(lines[index]) * value.1, safe.maxY - y))
            if available > 0 {
                let full = value.0.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude), options: options).height
                blocks.append(Block(text: value.0, frame: NSRect(x: x, y: y, width: width, height: available), truncated: full > available))
            }
            y += available + gap
        }
        return VocabularyTextLayout(safeBounds: safe, blocks: blocks)
    }
}
