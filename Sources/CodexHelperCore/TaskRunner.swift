import Foundation

public struct TaskRunner: Sendable {
    private let fileSystem: any FileSystem
    private let processRunner: any ProcessRunning

    public init(
        fileSystem: any FileSystem = LocalFileSystem(),
        processRunner: any ProcessRunning = LocalProcessRunner()
    ) {
        self.fileSystem = fileSystem
        self.processRunner = processRunner
    }

    public func run(taskID: String, configPath: String) -> TaskResult {
        do {
            let taskFile = try TaskConfigLoader.load(from: configPath, fileSystem: fileSystem)
            guard taskFile.schemaVersion == 1 else {
                return TaskResult(
                    exitCode: 2,
                    standardOutput: "Unsupported config schemaVersion: \(taskFile.schemaVersion)",
                    errorCode: .unsupportedSchemaVersion
                )
            }

            guard let definition = taskFile.tasks.first(where: { $0.id == taskID }) else {
                return TaskResult(
                    exitCode: 2,
                    standardOutput: "Unknown task id in config: \(taskID)",
                    errorCode: .unknownTask
                )
            }

            switch definition.payload {
            case .rsyncSync(let taskConfig):
                let defaultArguments = [
                    "-a",
                    "--no-whole-file",
                    "--delete",
                    "--delete-excluded",
                    "--exclude=.git/",
                    "--exclude=.DS_Store",
                    "--itemize-changes",
                ]

                guard let config = taskConfig.makeRuntimeConfig(defaultArguments: defaultArguments) else {
                    return TaskResult(
                        exitCode: 2,
                        standardOutput: "Invalid rsync_sync config for task: \(taskID)",
                        errorCode: .invalidConfig
                    )
                }

                return RsyncSyncTask(
                    config: config,
                    fileSystem: fileSystem,
                    processRunner: processRunner
                ).run()
            case .shellCommand(let taskConfig):
                guard let config = taskConfig.makeRuntimeConfig() else {
                    return TaskResult(
                        exitCode: 2,
                        standardOutput: "Invalid shell_command config for task: \(taskID)",
                        errorCode: .invalidConfig
                    )
                }

                return ShellCommandTask(
                    config: config,
                    fileSystem: fileSystem,
                    processRunner: processRunner
                ).run()
            case .copyFile(let taskConfig):
                guard let config = taskConfig.makeRuntimeConfig() else {
                    return TaskResult(
                        exitCode: 2,
                        standardOutput: "Invalid copy_file config for task: \(taskID)",
                        errorCode: .invalidConfig
                    )
                }

                return CopyFileTask(config: config, fileSystem: fileSystem).run()
            case .writeFile(let taskConfig):
                guard let config = taskConfig.makeRuntimeConfig() else {
                    return TaskResult(
                        exitCode: 2,
                        standardOutput: "Invalid write_file config for task: \(taskID)",
                        errorCode: .invalidConfig
                    )
                }

                return WriteFileTask(config: config, fileSystem: fileSystem).run()
            case .unsupported:
                return TaskResult(
                    exitCode: 2,
                    standardOutput: "Unsupported task kind: \(definition.kind)",
                    errorCode: .unsupportedTaskKind
                )
            }
        } catch {
            return TaskResult(
                exitCode: 1,
                standardOutput: "Failed to load config.",
                standardError: String(describing: error),
                errorCode: .configLoadFailed
            )
        }
    }
}
