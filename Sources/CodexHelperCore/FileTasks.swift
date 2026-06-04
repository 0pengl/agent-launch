import Foundation

public struct CopyFileConfig: Sendable, Equatable {
    public let sourceFile: String
    public let destinationFile: String
    public let overwrite: Bool
    public let createParentDirectories: Bool

    public init(
        sourceFile: String,
        destinationFile: String,
        overwrite: Bool = false,
        createParentDirectories: Bool = true
    ) {
        self.sourceFile = sourceFile
        self.destinationFile = destinationFile
        self.overwrite = overwrite
        self.createParentDirectories = createParentDirectories
    }
}

public struct CopyFileTask: Sendable {
    private let config: CopyFileConfig
    private let fileSystem: any FileSystem

    public init(config: CopyFileConfig, fileSystem: any FileSystem = LocalFileSystem()) {
        self.config = config
        self.fileSystem = fileSystem
    }

    public func run() -> TaskResult {
        do {
            guard fileSystem.fileExists(atPath: config.sourceFile, isDirectory: nil) else {
                return TaskResult(
                    exitCode: 1,
                    standardOutput: "Source file not found: \(config.sourceFile)",
                    errorCode: .sourceNotFound
                )
            }

            if config.createParentDirectories {
                try createParentDirectory(for: config.destinationFile)
            }

            if fileSystem.fileExists(atPath: config.destinationFile, isDirectory: nil) {
                guard config.overwrite else {
                    return TaskResult(
                        exitCode: 1,
                        standardOutput: "Destination file already exists: \(config.destinationFile)",
                        errorCode: .destinationExists
                    )
                }
                try fileSystem.removeItem(atPath: config.destinationFile)
            }

            try fileSystem.copyItem(atPath: config.sourceFile, toPath: config.destinationFile)
            return TaskResult(exitCode: 0, standardOutput: "File copied: \(config.destinationFile)")
        } catch {
            return TaskResult(
                exitCode: 1,
                standardOutput: "Copy file task failed.",
                standardError: String(describing: error),
                errorCode: .unexpectedError
            )
        }
    }

    private func createParentDirectory(for filePath: String) throws {
        let directory = NSString(string: filePath).deletingLastPathComponent
        guard !directory.isEmpty, directory != filePath else { return }
        try fileSystem.createDirectory(atPath: directory, withIntermediateDirectories: true)
    }
}

public struct WriteFileConfig: Sendable, Equatable {
    public let destinationFile: String
    public let content: String
    public let append: Bool
    public let createParentDirectories: Bool

    public init(
        destinationFile: String,
        content: String,
        append: Bool = false,
        createParentDirectories: Bool = true
    ) {
        self.destinationFile = destinationFile
        self.content = content
        self.append = append
        self.createParentDirectories = createParentDirectories
    }
}

public struct WriteFileTask: Sendable {
    private let config: WriteFileConfig
    private let fileSystem: any FileSystem

    public init(config: WriteFileConfig, fileSystem: any FileSystem = LocalFileSystem()) {
        self.config = config
        self.fileSystem = fileSystem
    }

    public func run() -> TaskResult {
        do {
            if config.createParentDirectories {
                try createParentDirectory(for: config.destinationFile)
            }

            if config.append {
                try fileSystem.append(text: config.content, toFile: config.destinationFile)
            } else {
                try fileSystem.write(text: config.content, toFile: config.destinationFile)
            }

            return TaskResult(exitCode: 0, standardOutput: "File written: \(config.destinationFile)")
        } catch {
            return TaskResult(
                exitCode: 1,
                standardOutput: "Write file task failed.",
                standardError: String(describing: error),
                errorCode: .unexpectedError
            )
        }
    }

    private func createParentDirectory(for filePath: String) throws {
        let directory = NSString(string: filePath).deletingLastPathComponent
        guard !directory.isEmpty, directory != filePath else { return }
        try fileSystem.createDirectory(atPath: directory, withIntermediateDirectories: true)
    }
}
