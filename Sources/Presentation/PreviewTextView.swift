import AppKit
import Arc7zLocalization
import SwiftUI

struct PreviewTextView: NSViewRepresentable {
    let text: String

    /// Создаёт прокручиваемое поле для текста предпросмотра.
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as? NSTextView
        view?.isEditable = false
        view?.isRichText = false
        view?.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        view?.textContainerInset = NSSize(width: 13, height: 11)
        view?.setAccessibilityLabel(L10n.text("preview.fileContents"))
        return scroll
    }

    /// Обновляет отображаемый текст в представлении AppKit.
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if let view = scroll.documentView as? NSTextView, view.string != text { view.string = text }
    }
}

#if DEBUG
#Preview {
    PreviewTextView(text: PreviewFixtures.text)
        .frame(width: 520, height: 280)
}
#endif
