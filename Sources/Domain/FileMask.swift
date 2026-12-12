import Foundation

package enum FileMask {
    /// Преобразует маску с подстановочными символами в регулярное выражение для имени файла.
    package static func expression(_ mask: String) throws -> NSRegularExpression {
        let pieces = mask.map { character -> String in
            switch character {
            case "*": ".*"
            case "?": "."
            default: NSRegularExpression.escapedPattern(for: String(character))
            }
        }
        return try NSRegularExpression(pattern: "\\A" + pieces.joined() + "\\z",
                                       options: [.caseInsensitive, .dotMatchesLineSeparators])
    }
}
