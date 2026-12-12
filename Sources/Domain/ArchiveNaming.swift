import Foundation

/// Определяет правила распознавания имён и допустимого ввода.
package enum ArchiveNaming {
    /// Распознаёт пронумерованные тома 7z, ZIP и RAR по окончанию имени.
    package static func isVolume(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().range(of: #"\.(7z|zip|rar)\.\d+$"#, options: .regularExpression) != nil
    }

    /// Распознаёт архив по зарегистрированному расширению.
    package static func isArchive(_ url: URL) -> Bool {
        let extensions: Set<String> = [
            "7z", "zip", "rar", "tar", "gz", "gzip", "bz2", "xz", "zst", "tgz", "tbz", "tbz2",
            "txz", "cab", "iso", "lzma", "lzh", "wim", "swm", "ar", "deb", "rpm", "cpio", "jar",
            "apk", "xar", "dmg", "001", "z", "lz", "vhd", "vhdx", "vmdk", "ntfs",
            "zipx", "arj", "chm", "msi", "nsis", "qcow2", "vdi", "apfs", "hfs", "ext", "squashfs", "udf"
        ]
        return extensions.contains(url.pathExtension.lowercased()) || isVolume(url)
    }

    /// Проверяет длину пароля и пригодность для передачи одной строкой.
    package static func validatePassword(_ password: String) -> Bool {
        password.utf8.count <= 256 && !password.contains(where: { $0.isNewline || $0 == "\0" })
    }

    /// Проверяет длину и набор допустимых символов пароля для ZIP.
    package static func validateZIPPassword(_ password: String) -> Bool {
        password.utf8.count <= 99 && password.utf8.allSatisfy { (32...126).contains($0) }
    }
}
