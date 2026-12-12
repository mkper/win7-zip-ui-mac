import Foundation

struct ReportRequest: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}
