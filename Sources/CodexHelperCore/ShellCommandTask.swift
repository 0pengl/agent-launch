import Foundation

public struct ShellCommandConfig: Sendable, Equatable {
    public let command: String
    public let shellPath: String
    public let logFilePath: String?
    public let lockDirectoryPath: String?
    public let timeoutSeconds: Int?

    public init(
        command: String,
        shellPath: String = "/bin/zsh",
        logFilePath: String? = nil,
        lockDirectoryPath: String? = nil,
        timeoutSeconds: Int? = nil
    ) {
        self.command = command
        self.shellPath = shellPath
        self.logFilePath = logFilePath
        self.lockDirectoryPath = lockDirectoryPath
        self.timeoutSeconds = timeoutSeconds
    }
}

public struct ShellCommandTask: Sendable {
    private let config: ShellCommandConfig
    private let fileSystem: any FileSystem
    private let processRunner: any ProcessRunning
    private let timestamp: @Sendable () -> String

    public init(
        config: ShellCommandConfig,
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
            if let logFilePath = config.logFilePath {
                try ensureLogDirectory(for: logFilePath)
            }

            if let lockDirectoryPath = config.lockDirectoryPath {
                do {
                    try fileSystem.createLockDirectory(atPath: lockDirectoryPath)
                } catch {
                    let message = "Previous task is still running; exiting."
                    try log(message)
                    return TaskResult(exitCode: 0, standardOutput: message)
                }
            }

            defer {
                if let lockDirectoryPath = config.lockDirectoryPath {
                    try? fileSystem.removeItem(atPath: lockDirectoryPath)
                }
            }

            try log("Starting shell command")
            let result = try processRunner.run(
                executable: config.shellPath,
                arguments: ["-lc", config.command],
                timeoutSeconds: config.timeoutSeconds
            )

            let combinedOutput = [result.standardOutput, result.standardError]
                .filter { !$0.isEmpty }
                .joined()
            if !combinedOutput.isEmpty {
                try logRaw(combinedOutput)
            }

            if config.logFilePath == nil {
                return TaskResult(
                    exitCode: result.exitCode,
                    standardOutput: result.standardOutput,
                    standardError: result.standardError,
                    errorCode: result.exitCode == 0 ? nil : .processFailed
                )
            }

            if result.exitCode == 0 {
                try log("Shell command complete")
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

    private func ensureLogDirectory(for logFilePath: String) throws {
        let directory = NSString(string: logFilePath).deletingLastPathComponent
        try fileSystem.createDirectory(atPath: directory, withIntermediateDirectories: true)
    }

    private func log(_ message: String) throws {
        try logRaw("[\(timestamp())] \(message)\n")
    }

    private func logRaw(_ text: String) throws {
        guard let logFilePath = config.logFilePath else { return }
        try fileSystem.append(text: text, toFile: logFilePath)
    }

    private func tailLog(lines: Int) throws -> String {
        guard let logFilePath = config.logFilePath else { return "" }
        let content = try fileSystem.readFile(atPath: logFilePath)
        return content
            .split(separator: "\n", omittingEmptySubsequences: false)
            .suffix(lines)
            .joined(separator: "\n")
    }
}
