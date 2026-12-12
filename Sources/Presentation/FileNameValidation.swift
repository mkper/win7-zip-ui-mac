import Foundation

/// Проверяет допустимость имени одного файлового объекта.
func validName(_ name: String) -> Bool {
    !name.isEmpty && name != "." && name != ".."
        && !name.contains(where: { $0 == "/" || $0 == "\\" || $0 == ":" || $0 == "\0" || $0.isNewline })
}
