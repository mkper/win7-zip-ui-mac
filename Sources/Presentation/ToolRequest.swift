import Foundation

struct ToolRequest: Identifiable {
    let id = UUID()
    let tool: FileTool
    let items: [URL]
    let initial: URL
    var initialValue = ""
}
