import SwiftUI

struct DialogView: View {
    @ObservedObject var model: BrowserModel
    let dialog: BrowserDialog

    var body: some View {
        switch dialog {
        case .create(let request): CreateDialog(model: model, request: request)
        case .extract(let request): ExtractDialog(model: model, request: request)
        case .password(let request): PasswordDialog(model: model, request: request)
        case .rename(let request): NameDialog(model: model, request: request)
        case .confirm(let request):
            DialogFrame(title: request.title, subtitle: request.detail, icon: "exclamationmark.triangle") {
                EmptyView()
            } buttons: {
                CancelButton { model.dialog = nil }
                Button(request.button, role: .destructive) {
                    model.dismissDialog(then: request.submit)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
        case .info(let request): InfoDialog(model: model, request: request)
        case .preview(let request): PreviewDialog(model: model, request: request)
        case .transfer(let request): TransferDialog(model: model, request: request)
        case .progress(let request): ArchiveProgressDialog(model: model, request: request)
        case .tools(let request): FileToolDialog(model: model, request: request)
        case .report(let request): ReportDialog(model: model, request: request)
        case .editor(let request): EditorDialog(model: model, request: request)
        }
    }
}

#if DEBUG
#Preview {
    DialogView(model: PreviewFixtures.browser(), dialog: .confirm(
        .init(detail: "Файл Report.txt будет перемещён в Корзину.") {}
    ))
}
#endif
