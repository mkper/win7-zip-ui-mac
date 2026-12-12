import AppKit
import ImageIO
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct ArchivePreviewView: View {
    private enum Content {
        case empty
        case text(String, String?)
        case image(CGImage)
        case pdf(PDFDocument)
    }

    private let content: Content

    /// Подготавливает содержимое предпросмотра из данных файла и его имени.
    init(preview: ArchivePreview, name: String) {
        content = Self.display(preview, name: name)
    }

    var body: some View {
        switch content {
        case .empty:
            ContentUnavailableView("Файл пуст", systemImage: "doc")
        case .text(let value, let note):
            VStack(spacing: 0) {
                PreviewTextView(text: value)
                if let note {
                    Divider()
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.secondary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .image(let image):
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFit()
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Изображение из архива")
        case .pdf(let document):
            PreviewPDFView(document: document)
        }
    }

    /// Выбирает представление PDF, изображения, текста или шестнадцатеричного фрагмента.
    private static func display(_ preview: ArchivePreview, name: String) -> Content {
        let data = preview.data
        guard !data.isEmpty else { return .empty }
        if !preview.isTruncated {
            if data.starts(with: "%PDF-".utf8), let document = PDFDocument(data: data) {
                return .pdf(document)
            }
            if let source = CGImageSourceCreateWithData(data as CFData, nil),
               let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                   kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceCreateThumbnailWithTransform: true,
                   kCGImageSourceThumbnailMaxPixelSize: 2400
               ] as CFDictionary) {
                return .image(image)
            }
        }
        let sample = Data(data.prefix(256 * 1024))
        let isPartial = sample.count < data.count || preview.isTruncated
        let ext = (name as NSString).pathExtension
        let isText = UTType(filenameExtension: ext)?.conforms(to: .text) == true
        if let text = decodeText(sample, isPartial: isPartial, legacy: isText) {
            return .text(text, isPartial ? "Первые \(size(sample.count)) текста" : nil)
        }
        let bytes = Array(data.prefix(4096))
        let note = bytes.count < data.count || preview.isTruncated
            ? "Шестнадцатеричный вид · первые \(size(bytes.count))" : "Шестнадцатеричный вид"
        return .text(hexDump(bytes), note)
    }

    /// Форматирует количество байтов по тем же правилам, что и таблица файлов.
    private static func size(_ count: Int) -> String { FileRow.formattedSize(Int64(count)) }

    /// Пытается декодировать текстовую запись с учётом обрезанного фрагмента и допустимых кодировок.
    private static func decodeText(_ data: Data, isPartial: Bool, legacy: Bool) -> String? {
        let decoded: String?
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            decoded = String(data: data, encoding: .utf16)
        } else {
            decoded = String(data: data, encoding: .utf8)
                ?? (isPartial ? (1...3).lazy.compactMap { String(data: data.dropLast($0), encoding: .utf8) }.first : nil)
                ?? (legacy ? String(data: data, encoding: .windowsCP1251) : nil)
        }
        guard let decoded, decoded.unicodeScalars.allSatisfy({
            let value = $0.value
            return [9, 10, 12, 13].contains(value) || (value >= 32 && !(127...159).contains(value))
        }) else { return nil }
        return decoded
    }

    /// Формирует строки шестнадцатеричного дампа со смещением и читаемыми символами.
    private static func hexDump(_ bytes: [UInt8]) -> String {
        stride(from: 0, to: bytes.count, by: 16).map { offset in
            let row = bytes[offset..<min(offset + 16, bytes.count)]
            let hex = row.map { String(format: "%02X", Int($0)) }.joined(separator: " ")
            let characters = String(decoding: row.map { (32...126).contains($0) ? $0 : 46 }, as: UTF8.self)
            return String(format: "%08X", offset) + "  "
                + hex.padding(toLength: 47, withPad: " ", startingAt: 0) + "  " + characters
        }.joined(separator: "\n")
    }
}

private struct PreviewTextView: NSViewRepresentable {
    let text: String

    /// Создаёт прокручиваемое поле для текста предпросмотра.
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as? NSTextView
        view?.isEditable = false
        view?.isRichText = false
        view?.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        view?.textContainerInset = NSSize(width: 13, height: 11)
        view?.setAccessibilityLabel("Содержимое файла")
        return scroll
    }

    /// Обновляет отображаемый текст в представлении AppKit.
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if let view = scroll.documentView as? NSTextView, view.string != text { view.string = text }
    }
}

private struct PreviewPDFView: NSViewRepresentable {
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
