import Foundation

struct InfoRequest: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let fields: [(String, String)]
}
