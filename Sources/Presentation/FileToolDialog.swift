import Arc7zDomain
import Arc7zLocalization
import SwiftUI

struct FileToolDialog: View {
    let model: BrowserModel
    let request: ToolRequest
    @State private var folder: URL
    @State private var input: String
    @State private var method = HashMethod.sha256

    /// Устанавливает папку и начальное значение формы файлового инструмента.
    init(model: BrowserModel, request: ToolRequest) {
        self.model = model
        self.request = request
        _folder = State(initialValue: request.initial)
        _input = State(initialValue: request.tool == .makeChecksum ? "checksums.sha256" : request.initialValue)
    }

    private var cleaned: String { request.tool == .comment ? input : input.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool {
        switch request.tool {
        case .split: ArchiveVolumeSize(cleaned) != nil
        case .makeChecksum, .symbolicLink, .hardLink: validName(cleaned)
        default: true
        }
    }

    var body: some View {
        DialogFrame(title: request.tool.title,
                    subtitle: request.items.count == 1 ? request.items[0].lastPathComponent : L10n.text("dialog.files", request.items.count),
                    icon: "wrench.and.screwdriver") {
            VStack(alignment: .leading, spacing: 12) {
                switch request.tool {
                case .split:
                    FolderField(title: L10n.text("dialog.folderForParts"), model: model, folder: $folder)
                    TextField(L10n.text("dialog.partSizeForExampleM"), text: $input).textFieldStyle(.roundedBorder)
                case .join:
                    FolderField(title: L10n.text("dialog.folderForFile"), model: model, folder: $folder)
                case .hash:
                    Picker(L10n.text("dialog.algorithm"), selection: $method) {
                        ForEach(HashMethod.allCases) { Text($0.rawValue).tag($0) }
                    }
                case .makeChecksum:
                    TextField(L10n.text("dialog.checksumFileName"), text: $input).textFieldStyle(.roundedBorder)
                case .comment:
                    TextField(L10n.text("browser.comment"), text: $input, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(3...5)
                case .symbolicLink, .hardLink:
                    FolderField(title: L10n.text("dialog.folderForLink"), model: model, folder: $folder)
                    TextField(L10n.text("dialog.linkName"), text: $input).textFieldStyle(.roundedBorder)
                case .compare, .verifyChecksum:
                    EmptyView()
                }
            }
        } buttons: {
            CancelButton { model.dialog = nil }
            MainButton(title: L10n.text("dialog.run"), enabled: valid) {
                model.dismissDialog { model.executeTool(request, folder: folder, input: cleaned, method: method) }
            }
        }
    }
}

#if DEBUG
#Preview {
    FileToolDialog(model: PreviewFixtures.browser(), request: .init(tool: .split, items: [PreviewFixtures.file],
                                                                   initial: PreviewFixtures.destination))
}
#endif
