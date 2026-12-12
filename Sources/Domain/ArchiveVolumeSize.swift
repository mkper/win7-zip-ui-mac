import Foundation

package struct ArchiveVolumeSize: Sendable {
    package let bytes: Int64

    /// Разбирает целое число байтов с необязательной единицей и отклоняет дробное число байтов или переполнение.
    package init?(_ text: String) {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let numeric = input.prefix { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        let number = numeric.replacingOccurrences(of: ",", with: ".")
        guard number.range(of: #"^[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: number, locale: Locale(identifier: "en_US_POSIX")) else { return nil }

        let unit = input.dropFirst(numeric.count).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exponent: Int
        switch unit {
        case "", "b", "bytes", "б", "байт": exponent = 0
        case "k", "kb", "kib", "кб": exponent = 10
        case "m", "mb", "mib", "мб": exponent = 20
        case "g", "gb", "gib", "гб": exponent = 30
        case "t", "tb", "tib", "тб": exponent = 40
        default: return nil
        }
        var total = value * Decimal(Int64(1) << exponent)
        var wholeBytes = Decimal.zero
        NSDecimalRound(&wholeBytes, &total, 0, .down)
        guard wholeBytes == total, total >= 1, total <= Decimal(Int64.max) else { return nil }
        bytes = NSDecimalNumber(decimal: wholeBytes).int64Value
    }

    /// Разбирает последовательность размеров томов, сохраняя порядок и десятичные разделители.
    package static func series(_ text: String) -> [Self]? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if input.isEmpty { return [] }
        let pattern = #"[0-9]+(?:[.,][0-9]+)?(?:\h*[A-Za-zА-Яа-я]+)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        var end = input.startIndex
        var result: [Self] = []
        for match in regex.matches(in: input, range: NSRange(input.startIndex..., in: input)) {
            guard let range = Range(match.range, in: input),
                  input[end..<range.lowerBound].allSatisfy(\.isWhitespace),
                  let size = Self(String(input[range])) else { return nil }
            result.append(size)
            end = range.upperBound
            if end != input.endIndex, !input[end].isWhitespace { return nil }
        }
        return end == input.endIndex ? result : nil
    }
}
