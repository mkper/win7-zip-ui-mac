import AppKit
import PDFKit
import SwiftUI

struct PreviewPDFView: NSViewRepresentable {
    let document: PDFDocument

    /// Создаёт представление PDFKit с настройками просмотра документа.
    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        return view
    }

    /// Подставляет документ в существующее представление PDFKit.
    func updateNSView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

#if DEBUG
#Preview {
    PreviewPDFView(document: previewDocument())
        .frame(width: 480, height: 520)
}

/// Рисует небольшую страницу PDF в памяти для холста Xcode.
private func previewDocument() -> PDFDocument {
    let document = PDFDocument()
    let image = NSImage(size: NSSize(width: 360, height: 480), flipped: true) { rect in
        NSColor.white.setFill()
        NSBezierPath(rect: rect).fill()
        NSAttributedString(string: "Отчёт проекта", attributes: [
            .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
            .foregroundColor: NSColor.black
        ]).draw(at: NSPoint(x: 24, y: 24))
        return true
    }
    if let page = PDFPage(image: image) { document.insert(page, at: 0) }
    return document
}
#endif
