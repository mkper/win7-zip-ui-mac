import Foundation
import Arc7zApplication
import Arc7zDomain
import Arc7zLocalization

package struct SevenZipConfiguration: CommandConfiguration {
    package init() {}

    package func profile(for command: SevenZipCommand) -> CommandProfile {
        CommandProfile(verb: command.verb, fixedOptions: command.fixedOptions, allowedOptions: command.allowedOptions)
    }

    package func options(for command: SevenZipCommand, settings: ArchiveSettings) throws -> [String] {
        try settings.options(for: command)
    }
}

extension ArchiveFormat {
    var engineName: String {
        switch self {
        case .gzip: "gzip"
        case .bzip2: "bzip2"
        default: rawValue
        }
    }
}

extension CompressionMethod {
    func argument(for format: ArchiveFormat, dictionary: Int64?, word: Int?) -> String {
        let flag = format == .zip ? "-mm=" : "-m0="
        var properties = [rawValue]
        if let dictionary {
            properties.append("\(self == .ppmd ? "mem" : "d")=\(dictionary / 1024)k")
        }
        if let word { properties.append("\(self == .ppmd ? "o" : "fb")=\(word)") }
        return flag + properties.joined(separator: ":")
    }
}

extension ArchiveUpdateMode {
    var arguments: [String] {
        switch self {
        case .add: []
        case .update: ["-up1q1r2x1y2z1w2"]
        case .freshen: ["-up1q1r0x1y2z1w2"]
        case .synchronize: ["-up1q0r2x1y2z1w2"]
        }
    }
}

extension ArchiveCreationOptions {
    func arguments(hasPassword: Bool) throws -> [String] {
        if selfExtracting && (format != .sevenZip || !volumes.isEmpty) {
            throw ArchiveError(L10n.text("creation.selfExtractorRequiresSingleVolume7z"))
        }
        let effective = method.effective(for: format, level: compression)
        guard compression == .store || CompressionMethod.available(for: format).contains(method) else {
            throw ArchiveError(L10n.text("creation.thisCompressionMethodIsUnavailableFor", format.rawValue))
        }
        if let dictionarySize, !effective.dictionarySizes(for: format).contains(dictionarySize) {
            let title: String
            switch effective {
            case .automatic: title = L10n.text("creation.automatic")
            case .copy: title = L10n.text("creation.noCompression")
            default: title = effective.rawValue
            }
            throw ArchiveError(L10n.text("creation.thisDictionarySizeIsUnavailableFor", title))
        }
        if let wordSize, effective.wordSizes?.contains(wordSize) != true {
            throw ArchiveError(L10n.text("creation.unsupportedWordSize"))
        }

        var flags = ["-y", "-sse", "-t\(format.engineName)"]
        if !format.singleFile { flags.append("-snl") }
        if format != .tar && format != .wim {
            flags.append("-mx\(format.singleFile ? max(1, compression.rawValue) : compression.rawValue)")
        }
        if compression != .store && (method != .automatic || dictionarySize != nil || wordSize != nil) {
            if format == .gzip || format == .bzip2 {
                if let dictionarySize { flags.append("-md=\(dictionarySize / 1024)k") }
                if let wordSize { flags.append("-mfb=\(wordSize)") }
            } else {
                flags.append(effective.argument(for: format, dictionary: dictionarySize, word: wordSize))
            }
        }
        flags += volumes.map { "-v\($0.bytes)b" }
        if let threads {
            guard (1...256).contains(threads) else { throw ArchiveError(L10n.text("creation.enterAThreadCountFromTo")) }
            flags.append("-mmt\(threads)")
        }
        if let memoryLimit { flags.append("-mmemuse=\(memoryLimit.bytes)b") }
        if sharedFiles { flags.append("-ssw") }
        if storeHardLinks && [.sevenZip, .tar, .wim].contains(format) { flags.append("-snh") }
        if preserveAccessTime && format.supportsEncryption { flags.append("-mta=on") }
        if preserveCreationTime && format.supportsEncryption { flags.append("-mtc=on") }
        if format == .sevenZip {
            let block = solidSize.map { "\($0.bytes)b" } ?? "on"
            flags.append(solid ? "-ms=\(block)" : "-ms=off")
            if hideNames && hasPassword { flags.append("-mhe=on") }
        } else if hasPassword {
            flags.append("-mem=\(encryption.rawValue)")
        }
        if hasPassword { flags.append("-p") }
        return flags
    }
}

extension SevenZipCommand {
    var verb: String { self == .preview ? "x" : rawValue }
}

extension SevenZipCommand {
    var fixedOptions: [String] {
        switch self {
        case .list: ["-slt"]
        case .preview: ["-so", "-bso2", "-bse2", "-bsp0"]
        default: []
        }
    }
}

extension SevenZipCommand {
    var supportsThreads: Bool { self != .list }
}

extension SevenZipCommand {
    var allowedOptions: [String] {
        var options = ["-bb0…3", "-bt"]
        if supportsThreads { options.append("-mmt1…256") }
        if self == .add { options += ["-ssp", "-ssw"] }
        if self == .add || self == .rename || self == .delete { options.append("-stl") }
        return options
    }
}

extension SevenZipCommand {
    func optionGroup(_ argument: String) -> String? {
        if ["-bb0", "-bb1", "-bb2", "-bb3"].contains(argument) { return "-bb" }
        if argument == "-bt" { return argument }
        if supportsThreads && argument.hasPrefix("-mmt"),
           let count = Int(argument.dropFirst(4)), (1...256).contains(count), argument == "-mmt\(count)" {
            return "-mmt"
        }
        if self == .add && ["-ssp", "-ssw"].contains(argument) { return argument }
        if argument == "-stl" && (self == .add || self == .rename || self == .delete) { return argument }
        return nil
    }
}

extension ArchiveSettings {
    var customExecutable: String {
        (executablePath.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
    }
}

extension ArchiveSettings {
    func options(for command: SevenZipCommand) throws -> [String] {
        let arguments = (commandOptions[command.rawValue] ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
        var groups = Set<String>()
        for argument in arguments {
            guard let group = command.optionGroup(argument) else {
                throw ArchiveError(L10n.text("commands.optionIsUnavailableForCommand", argument, command.verb))
            }
            guard groups.insert(group).inserted else {
                throw ArchiveError(L10n.text("commands.commandHasMoreThanOneOption", command.verb, group))
            }
        }
        if command.supportsThreads, (1...256).contains(threadCount), !groups.contains("-mmt") {
            return ["-mmt\(threadCount)"] + arguments
        }
        return arguments
    }
}
