import Foundation

enum BrowserDialog: Identifiable {
    case create(CreateRequest)
    case extract(ExtractRequest)
    case password(PasswordRequest)
    case rename(NameRequest)
    case confirm(ConfirmRequest)
    case info(InfoRequest)
    case preview(PreviewRequest)
    case transfer(TransferRequest)
    case progress(ArchiveProgressRequest)
    case tools(ToolRequest)
    case report(ReportRequest)
    case editor(EditorRequest)

    var id: UUID {
        switch self {
        case .create(let value): value.id
        case .extract(let value): value.id
        case .password(let value): value.id
        case .rename(let value): value.id
        case .confirm(let value): value.id
        case .info(let value): value.id
        case .preview(let value): value.id
        case .transfer(let value): value.id
        case .progress(let value): value.id
        case .tools(let value): value.id
        case .report(let value): value.id
        case .editor(let value): value.id
        }
    }
}
