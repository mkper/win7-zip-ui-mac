import AppKit
import SwiftUI

enum Palette {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.34, green: 0.81, blue: 0.65, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.42, blue: 0.34, alpha: 1)
    })
    static let button = Color(red: 0.05, green: 0.41, blue: 0.32)
    static let amber = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.98, green: 0.75, blue: 0.38, alpha: 1)
            : NSColor(srgbRed: 0.77, green: 0.48, blue: 0.15, alpha: 1)
    })
    static let window = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.11, green: 0.13, blue: 0.13, alpha: 1)
            : NSColor(srgbRed: 0.98, green: 0.99, blue: 0.98, alpha: 1)
    })
    static let sidebar = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark ? NSColor(srgbRed: 0.13, green: 0.16, blue: 0.15, alpha: 1)
            : NSColor(srgbRed: 0.94, green: 0.96, blue: 0.95, alpha: 1)
    })
    static let canvas = Color(nsColor: .textBackgroundColor)
    static let divider = Color(nsColor: .separatorColor).opacity(0.65)
    static let text = Color(nsColor: .labelColor)
    static let secondary = Color(nsColor: .secondaryLabelColor)
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}
