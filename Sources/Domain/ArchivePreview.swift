import Foundation

package struct ArchivePreview: Sendable {
    package let data: Data
    package let isTruncated: Bool

    /// Сохраняет прочитанные байты для предпросмотра и признак обрезки.
    package init(data: Data, isTruncated: Bool) {
        self.data = data
        self.isTruncated = isTruncated
    }
}
