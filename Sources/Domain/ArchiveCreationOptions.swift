package struct ArchiveCreationOptions: Sendable {
    package let format: ArchiveFormat
    package let compression: Compression
    package var method: CompressionMethod = .automatic
    package var dictionarySize: Int64?
    package var volumeSize: ArchiveVolumeSize?
    package var additionalVolumes: [ArchiveVolumeSize] = []
    package let hideNames: Bool
    package let solid: Bool
    package var wordSize: Int?
    package var solidSize: ArchiveVolumeSize?
    package var threads: Int?
    package var memoryLimit: ArchiveVolumeSize?
    package var encryption: ArchiveEncryption = .aes256
    package var sharedFiles = false
    package var trashSources = false
    package var flatten = false
    package var storeHardLinks = false
    package var preserveAccessTime = false
    package var preserveCreationTime = false
    package var selfExtracting = false

    package var volumes: [ArchiveVolumeSize] { [volumeSize].compactMap { $0 } + additionalVolumes }
    package var outputExtension: String { selfExtracting ? "command" : format.rawValue }

    /// Формирует полный набор параметров создания архива.
    package init(format: ArchiveFormat, compression: Compression, method: CompressionMethod = .automatic,
                 dictionarySize: Int64? = nil, volumeSize: ArchiveVolumeSize? = nil,
                 additionalVolumes: [ArchiveVolumeSize] = [], hideNames: Bool, solid: Bool,
                 wordSize: Int? = nil, solidSize: ArchiveVolumeSize? = nil, threads: Int? = nil,
                 memoryLimit: ArchiveVolumeSize? = nil, encryption: ArchiveEncryption = .aes256,
                 sharedFiles: Bool = false, trashSources: Bool = false, flatten: Bool = false,
                 storeHardLinks: Bool = false, preserveAccessTime: Bool = false,
                 preserveCreationTime: Bool = false, selfExtracting: Bool = false) {
        self.format = format
        self.compression = compression
        self.method = method
        self.dictionarySize = dictionarySize
        self.volumeSize = volumeSize
        self.additionalVolumes = additionalVolumes
        self.hideNames = hideNames
        self.solid = solid
        self.wordSize = wordSize
        self.solidSize = solidSize
        self.threads = threads
        self.memoryLimit = memoryLimit
        self.encryption = encryption
        self.sharedFiles = sharedFiles
        self.trashSources = trashSources
        self.flatten = flatten
        self.storeHardLinks = storeHardLinks
        self.preserveAccessTime = preserveAccessTime
        self.preserveCreationTime = preserveCreationTime
        self.selfExtracting = selfExtracting
    }
}
