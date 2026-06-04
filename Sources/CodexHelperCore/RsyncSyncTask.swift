import Foundation

public struct RsyncSyncConfig: Sendable, Equatable {
    public let sourceDirectory: String
    public let destinationDirectory: String
    public let logFilePath: String
    public let lockDirectoryPath: String
    public let rsyncPath: String
    public let rsyncArguments: [String]
    public let timeoutSeconds: Int?

    public init(
        sourceDirectory: String,
        destinationDirectory: String,
        logFilePath: String,
        lockDirectoryPath: String,
        rsyncPath: String = "/usr/bin/rsync",
        rsyncArguments: [String],
        timeoutSeconds: Int? = nil
    ) {
        self.sourceDirectory = sourceDirectory
        self.destinationDirectory = destinationDirectory
        self.logFilePath = logFilePath
        self.lockDirectoryPath = lockDirectoryPath
        self.rsyncPath = rsyncPath
        self.rsyncArguments = rsyncArguments
        self.timeoutSeconds = timeoutSeconds
    }
}

public struct RsyncSyncTask: Sendable {
    private let config: RsyncSyncConfig
    private let fileSystem: any FileSystem
    private let processRunner: any ProcessRunning
    private let timestamp: @Sendable () -> String

    public init(
        config: RsyncSyncConfig,
        fileSystem: any FileSystem = LocalFileSystem(),
        processRunner: any ProcessRunning = LocalProcessRunner(),
        timestamp: @escaping @Sendable () -> String = {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return formatter.string(from: Date())
        }
    ) {
        self.config = config
        self.fileSystem = fileSystem
        self.processRunner = processRunner
        self.timestamp = timestamp
    }

    public func run() -> TaskResult {
        do {
            try ensureLogDirectory()

            guard directoryExists(config.sourceDirectory) else {
                let message = "Source directory not found: \(config.sourceDirectory)"
                try log(message)
                return TaskResult(exitCode: 1, standardOutput: message, errorCode: .sourceNotFound)
            }

            guard directoryExists(config.destinationDirectory) else {
                let message = "Destination directory not found: \(config.destinationDirectory)"
                try log(message)
                return TaskResult(exitCode: 1, standardOutput: message, errorCode: .destinationNotFound)
            }

            do {
                try fileSystem.createLockDirectory(atPath: config.lockDirectoryPath)
            } catch {
                let message = "Previous sync is still running; exiting."
                try log(message)
                return TaskResult(exitCode: 0, standardOutput: message)
            }

            defer { try? fileSystem.removeItem(atPath: config.lockDirectoryPath) }

            try log("Starting task \(config.sourceDirectory) -> \(config.destinationDirectory)")
            let result = try processRunner.run(
                executable: config.rsyncPath,
                arguments: config.rsyncArguments + [config.sourceDirectory, config.destinationDirectory],
                timeoutSeconds: config.timeoutSeconds
            )

            let combinedOutput = [result.standardOutput, result.standardError]
                .filter { !$0.isEmpty }
                .joined()
            if !combinedOutput.isEmpty {
                try fileSystem.append(text: combinedOutput, toFile: config.logFilePath)
            }

            if result.exitCode == 0 {
                try log("Sync complete")
                return TaskResult(exitCode: 0, standardOutput: "Task completed.\n\(try tailLog(lines: 20))")
            } else {
                return TaskResult(
                    exitCode: result.exitCode,
                    standardOutput: "Task failed with exit code \(result.exitCode).\n\(try tailLog(lines: 40))",
                    standardError: result.standardError,
                    errorCode: .processFailed
                )
            }
        } catch {
            return TaskResult(
                exitCode: 1,
                standardOutput: "Task failed with unexpected error.",
                standardError: String(describing: error),
                errorCode: .unexpectedError
            )
        }
    }

    private func ensureLogDirectory() throws {
        let directory = NSString(string: config.logFilePath).deletingLastPathComponent
        try fileSystem.createDirectory(atPath: directory, withIntermediateDirectories: true)
    }

    private func directoryExists(_ path: String) -> Bool {
        var isDirectory = ObjCBool(false)
        return fileSystem.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private func log(_ message: String) throws {
        try fileSystem.append(text: "[\(timestamp())] \(message)\n", toFile: config.logFilePath)
    }

    private func tailLog(lines: Int) throws -> String {
        let content = try fileSystem.readFile(atPath: config.logFilePath)
        return content
            .split(separator: "\n", omittingEmptySubsequences: false)
            .suffix(lines)
            .joined(separator: "\n")
    }
}
