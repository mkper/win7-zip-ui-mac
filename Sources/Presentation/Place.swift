import Foundation

struct Place: Identifiable {
    let title: String
    let icon: String
    let url: URL

    var id: String { url.path }
}
