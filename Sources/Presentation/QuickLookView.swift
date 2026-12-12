import Quartz
import SwiftUI

struct QuickLookView: NSViewRepresentable {
    let url: URL

    /// Создаёт представление Quick Look для локального файла.
    func makeNSView(context: Context) -> QLPreviewView {
        let preview = QLPreviewView(frame: .zero, style: .normal)!
        preview.previewItem = url as NSURL
        preview.shouldCloseWithWindow = false
        return preview
    }

    /// Обновляет путь предпросмотра Quick Look при смене выбранного файла.
    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL) != url as NSURL { view.previewItem = url as NSURL }
    }
}

#if DEBUG
#Preview {
    QuickLookView(url: URL(fileURLWithPath: #filePath))
        .frame(width: 580, height: 340)
}
#endif
