import Foundation

public struct TaskFile: Decodable, Sendable, Equatable {
    public let schemaVersion: Int
    public let tasks: [TaskDefinition]

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case tasks
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        tasks = try container.decode([TaskDefinition].self, forKey: .tasks)
    }
}

public struct TaskDefinition: Decodable, Sendable, Equatable {
    public let id: String
    public let kind: String
    public let payload: TaskPayload

    fileprivate enum CodingKeys: String, CodingKey {
        case id
        case kind
        case config
        case sourceDirectory
        case destinationDirectory
        case logFilePath
        case lockDirectoryPath
        case rsyncPath
        case rsyncArguments
        case timeoutSeconds
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        kind = try container.decode(String.self, forKey: .kind)

        switch kind {
        case "rsync_sync":
            let config = try RsyncSyncTaskConfiguration(from: container)
            payload = .rsyncSync(config)
        case "shell_command":
            let config = try ShellCommandTaskConfiguration(from: container)
            payload = .shellCommand(config)
        case "copy_file":
            let config = try CopyFileTaskConfiguration(from: container)
            payload = .copyFile(config)
        case "write_file":
            let config = try WriteFileTaskConfiguration(from: container)
            payload = .writeFile(config)
        default:
            payload = .unsupported
        }
    }
}

public enum TaskPayload: Sendable, Equatable {
    case rsyncSync(RsyncSyncTaskConfiguration)
    case shellCommand(ShellCommandTaskConfiguration)
    case copyFile(CopyFileTaskConfiguration)
    case writeFile(WriteFileTaskConfiguration)
    case unsupported
}

public struct RsyncSyncTaskConfiguration: Sendable, Equatable {
    public let sourceDirectory: String?
    public let destinationDirectory: String?
    public let logFilePath: String?
    public let lockDirectoryPath: String?
    public let rsyncPath: String?
    public let rsyncArguments: [String]?
    public let timeoutSeconds: Int?

    private enum CodingKeys: String, CodingKey {
        case config
        case sourceDirectory
        case destinationDirectory
        case logFilePath
        case lockDirectoryPath
        case rsyncPath
        case rsyncArguments
        case timeoutSeconds
    }

    private enum ConfigCodingKeys: String, CodingKey {
        case sourceDirectory
        case destinationDirectory
        case logFilePath
        case lockDirectoryPath
        case rsyncPath
        case rsyncArguments
        case timeoutSeconds
    }

    fileprivate init(from container: KeyedDecodingContainer<TaskDefinition.CodingKeys>) throws {
        if container.contains(.config) {
            let nested = try container.nestedContainer(keyedBy: ConfigCodingKeys.self, forKey: .config)
            sourceDirectory = try nested.decodeIfPresent(String.self, forKey: .sourceDirectory)
            destinationDirectory = try nested.decodeIfPresent(String.self, forKey: .destinationDirectory)
            logFilePath = try nested.decodeIfPresent(String.self, forKey: .logFilePath)
            lockDirectoryPath = try nested.decodeIfPresent(String.self, forKey: .lockDirectoryPath)
            rsyncPath = try nested.decodeIfPresent(String.self, forKey: .rsyncPath)
            rsyncArguments = try nested.decodeIfPresent([String].self, forKey: .rsyncArguments)
            timeoutSeconds = try nested.decodeIfPresent(Int.self, forKey: .timeoutSeconds)
        } else {
            sourceDirectory = try container.decodeIfPresent(String.self, forKey: .sourceDirectory)
            destinationDirectory = try container.decodeIfPresent(String.self, forKey: .destinationDirectory)
            logFilePath = try container.decodeIfPresent(String.self, forKey: .logFilePath)
            lockDirectoryPath = try container.decodeIfPresent(String.self, forKey: .lockDirectoryPath)
            rsyncPath = try container.decodeIfPresent(String.self, forKey: .rsyncPath)
            rsyncArguments = try container.decodeIfPresent([String].self, forKey: .rsyncArguments)
            timeoutSeconds = try container.decodeIfPresent(Int.self, forKey: .timeoutSeconds)
        }
    }

    public func makeRuntimeConfig(defaultArguments: [String]) -> RsyncSyncConfig? {
        guard
            let sourceDirectory,
            let destinationDirectory,
            let logFilePath,
            let lockDirectoryPath
        else {
            return nil
        }

        return RsyncSyncConfig(
            sourceDirectory: sourceDirectory,
            destinationDirectory: destinationDirectory,
            logFilePath: NSString(string: logFilePath).expandingTildeInPath,
            lockDirectoryPath: lockDirectoryPath,
            rsyncPath: rsyncPath ?? "/usr/bin/rsync",
            rsyncArguments: rsyncArguments ?? defaultArguments,
            timeoutSeconds: timeoutSeconds
        )
    }
}

public struct ShellCommandTaskConfiguration: Sendable, Equatable {
    public let command: String?
    public let shellPath: String?
    public let logFilePath: String?
    public let lockDirectoryPath: String?
    public let timeoutSeconds: Int?

    private enum ConfigCodingKeys: String, CodingKey {
        case command
        case shellPath
        case logFilePath
        case lockDirectoryPath
        case timeoutSeconds
    }

    fileprivate init(from container: KeyedDecodingContainer<TaskDefinition.CodingKeys>) throws {
        let nested = try container.nestedContainer(keyedBy: ConfigCodingKeys.self, forKey: .config)
        command = try nested.decodeIfPresent(String.self, forKey: .command)
        shellPath = try nested.decodeIfPresent(String.self, forKey: .shellPath)
        logFilePath = try nested.decodeIfPresent(String.self, forKey: .logFilePath)
        lockDirectoryPath = try nested.decodeIfPresent(String.self, forKey: .lockDirectoryPath)
        timeoutSeconds = try nested.decodeIfPresent(Int.self, forKey: .timeoutSeconds)
    }

    public func makeRuntimeConfig() -> ShellCommandConfig? {
        guard let command, !command.isEmpty else {
            return nil
        }

        return ShellCommandConfig(
            command: command,
            shellPath: shellPath ?? "/bin/zsh",
            logFilePath: logFilePath.map { NSString(string: $0).expandingTildeInPath },
            lockDirectoryPath: lockDirectoryPath,
            timeoutSeconds: timeoutSeconds
        )
    }
}

public struct CopyFileTaskConfiguration: Sendable, Equatable {
    public let sourceFile: String?
    public let destinationFile: String?
    public let overwrite: Bool?
    public let createParentDirectories: Bool?

    private enum ConfigCodingKeys: String, CodingKey {
        case sourceFile
        case destinationFile
        case overwrite
        case createParentDirectories
    }

    fileprivate init(from container: KeyedDecodingContainer<TaskDefinition.CodingKeys>) throws {
        let nested = try container.nestedContainer(keyedBy: ConfigCodingKeys.self, forKey: .config)
        sourceFile = try nested.decodeIfPresent(String.self, forKey: .sourceFile)
        destinationFile = try nested.decodeIfPresent(String.self, forKey: .destinationFile)
        overwrite = try nested.decodeIfPresent(Bool.self, forKey: .overwrite)
        createParentDirectories = try nested.decodeIfPresent(Bool.self, forKey: .createParentDirectories)
    }

    public func makeRuntimeConfig() -> CopyFileConfig? {
        guard let sourceFile, let destinationFile else {
            return nil
        }

        return CopyFileConfig(
            sourceFile: NSString(string: sourceFile).expandingTildeInPath,
            destinationFile: NSString(string: destinationFile).expandingTildeInPath,
            overwrite: overwrite ?? false,
            createParentDirectories: createParentDirectories ?? true
        )
    }
}

public struct WriteFileTaskConfiguration: Sendable, Equatable {
    public let destinationFile: String?
    public let content: String?
    public let append: Bool?
    public let createParentDirectories: Bool?

    private enum ConfigCodingKeys: String, CodingKey {
        case destinationFile
        case content
        case append
        case createParentDirectories
    }

    fileprivate init(from container: KeyedDecodingContainer<TaskDefinition.CodingKeys>) throws {
        let nested = try container.nestedContainer(keyedBy: ConfigCodingKeys.self, forKey: .config)
        destinationFile = try nested.decodeIfPresent(String.self, forKey: .destinationFile)
        content = try nested.decodeIfPresent(String.self, forKey: .content)
        append = try nested.decodeIfPresent(Bool.self, forKey: .append)
        createParentDirectories = try nested.decodeIfPresent(Bool.self, forKey: .createParentDirectories)
    }

    public func makeRuntimeConfig() -> WriteFileConfig? {
        guard let destinationFile, let content else {
            return nil
        }

        return WriteFileConfig(
            destinationFile: NSString(string: destinationFile).expandingTildeInPath,
            content: content,
            append: append ?? false,
            createParentDirectories: createParentDirectories ?? true
        )
    }
}

public enum TaskConfigLoader {
    public static func load(from path: String, fileSystem: any FileSystem = LocalFileSystem()) throws -> TaskFile {
        let data = try fileSystem.readData(atPath: path)
        return try JSONDecoder().decode(TaskFile.self, from: data)
    }
}
