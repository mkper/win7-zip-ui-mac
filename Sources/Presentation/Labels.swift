import Arc7zDomain
import Arc7zApplication
import Arc7zLocalization

extension Compression {
    var title: String {
        switch self {
        case .store: L10n.text("creation.noCompression")
        case .fastest: L10n.text("engine.fastest")
        case .fast: L10n.text("engine.fast")
        case .normal: L10n.text("engine.normal")
        case .maximum: L10n.text("engine.maximum")
        case .ultra: L10n.text("engine.ultra")
        }
    }
}

extension ConflictPolicy {
    var title: String {
        switch self {
        case .skip: L10n.text("engine.skip")
        case .rename: L10n.text("engine.keepBothVersions")
        case .replace: L10n.text("engine.replace")
        case .ask: L10n.text("engine.ask")
        case .renameExisting: L10n.text("engine.renameExistingItem")
        }
    }
}

extension CompressionMethod {
    var title: String {
        switch self {
        case .automatic: L10n.text("creation.automatic")
        case .copy: L10n.text("creation.noCompression")
        default: rawValue
        }
    }
}

extension ArchiveUpdateMode {
    var title: String {
        switch self {
        case .add: L10n.text("creation.addAndReplace")
        case .update: L10n.text("creation.addAndUpdate")
        case .freshen: L10n.text("creation.updateExistingFiles")
        case .synchronize: L10n.text("creation.synchronizeArchive")
        }
    }
}

extension SevenZipCommand {
    var title: String {
        switch self {
        case .add: L10n.text("commands.createAndAdd")
        case .list: L10n.text("commands.listContents")
        case .extract: L10n.text("commands.extraction")
        case .preview: L10n.text("commands.filePreview")
        case .test: L10n.text("commands.integrityCheck")
        case .rename: L10n.text("commands.rename")
        case .delete: L10n.text("commands.delete")
        case .hash: L10n.text("commands.checksums")
        case .benchmark: L10n.text("commands.benchmark")
        }
    }
}

extension BrowserViewMode {
    var title: String {
        switch self {
        case .details: L10n.text("viewMode.details")
        case .list: L10n.text("viewMode.list")
        case .smallIcons: L10n.text("viewMode.smallIcons")
        case .largeIcons: L10n.text("viewMode.largeIcons")
        }
    }
}

extension ArchivePathMode {
    var title: String {
        switch self {
        case .full: L10n.text("fileTools.includeSubfolders")
        case .flat: L10n.text("fileTools.withoutSubfolders")
        }
    }
}

extension ArchiveProgress.Phase {
    var title: String {
        switch self {
        case .preparing: L10n.text("progress.preparingFiles")
        case .compressing: L10n.text("progress.compressing")
        case .extracting: L10n.text("progress.extracting")
        case .savingArchive: L10n.text("progress.savingArchive")
        case .savingFiles: L10n.text("progress.movingFilesToTheDestination")
        case .cancelling: L10n.text("progress.canceling")
        case .complete: L10n.text("progress.complete")
        }
    }
}
