import SwiftUI

extension AttributedString {
    /// `text` with every number in it set in `font`, SF Mono, and the words around them left in
    /// the text's own font: "3 × 10 reps", "2m 30s", "142.5 lb". Given a `color`, the numbers take
    /// it too.
    public static func monoNumbers(
        _ text: String,
        font: Font,
        color: ColorToken? = nil,
    ) -> AttributedString {
        var attributed = AttributedString(text)
        for match in text.matches(of: /\d+(?:[.,:]\d+)*/) {
            guard let range = Range(match.range, in: attributed) else { continue }
            attributed[range].font = font
            if let color {
                attributed[range].foregroundColor = .pp(color)
            }
        }
        return attributed
    }
}
