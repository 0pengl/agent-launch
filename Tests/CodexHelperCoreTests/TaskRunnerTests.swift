import CodexHelperCore
import Foundation
import Testing

struct TaskRunnerTests {
    @Test
    func returnsFailureForUnknownTask() throws {
        let sandbox = try TestSandbox()
        try sandbox.writeConfig(
            """
            {
              "tasks": []
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "missing", configPath: sandbox.configPath)

        #expect(result.exitCode == 2)
        #expect(result.status == .failure)
        #expect(result.errorCode == .unknownTask)
        #expect(result.standardOutput.contains("Unknown task id"))
    }

    @Test
    func rejectsUnsupportedSchemaVersion() throws {
        let sandbox = try TestSandbox()
        try sandbox.writeConfig(
            """
            {
              "schemaVersion": 99,
              "tasks": []
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "anything", configPath: sandbox.configPath)

        #expect(result.exitCode == 2)
        #expect(result.status == .failure)
        #expect(result.errorCode == .unsupportedSchemaVersion)
        #expect(result.standardOutput.contains("Unsupported config schemaVersion"))
    }

    @Test
    func runsRsyncTaskFromConfig() throws {
        let sandbox = try TestSandbox()
        try FileManager.default.createDirectory(atPath: sandbox.sourceDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: sandbox.destDir, withIntermediateDirectories: true)
        try sandbox.writeConfig(
            """
            {
              "tasks": [
                {
                  "id": "sync",
                  "kind": "rsync_sync",
                  "sourceDirectory": "\(sandbox.sourceDir)",
                  "destinationDirectory": "\(sandbox.destDir)",
                  "logFilePath": "\(sandbox.logFile)",
                  "lockDirectoryPath": "\(sandbox.lockDir)",
                  "rsyncPath": "/usr/bin/rsync",
                  "rsyncArguments": ["-a", "--itemize-changes"]
                }
              ]
            }
            """
        )

        let runner = FakeProcessRunner()
        runner.result = ProcessResult(exitCode: 0, standardOutput: ".d..t.... ./\n", standardError: "")

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: runner
        ).run(taskID: "sync", configPath: sandbox.configPath)

        #expect(result.exitCode == 0)
        #expect(result.status == .success)
        #expect(runner.commands.count == 1)
        #expect(runner.commands[0].arguments == ["-a", "--itemize-changes", sandbox.sourceDir, sandbox.destDir])
    }

    @Test
    func runsRsyncTaskFromNestedConfig() throws {
        let sandbox = try TestSandbox()
        try FileManager.default.createDirectory(atPath: sandbox.sourceDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: sandbox.destDir, withIntermediateDirectories: true)
        try sandbox.writeConfig(
            """
            {
              "tasks": [
                {
                  "id": "sync",
                  "kind": "rsync_sync",
                  "config": {
                    "sourceDirectory": "\(sandbox.sourceDir)",
                    "destinationDirectory": "\(sandbox.destDir)",
                    "logFilePath": "\(sandbox.logFile)",
                    "lockDirectoryPath": "\(sandbox.lockDir)",
                    "rsyncPath": "/custom/rsync",
                    "rsyncArguments": ["-a", "--dry-run"]
                  }
                }
              ]
            }
            """
        )

        let runner = FakeProcessRunner()
        runner.result = ProcessResult(exitCode: 0, standardOutput: ".d..t.... ./\n", standardError: "")

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: runner
        ).run(taskID: "sync", configPath: sandbox.configPath)

        #expect(result.exitCode == 0)
        #expect(runner.commands == [
            .init(executable: "/custom/rsync", arguments: ["-a", "--dry-run", sandbox.sourceDir, sandbox.destDir], timeoutSeconds: nil)
        ])
    }

    @Test
    func returnsFailureForInvalidNestedRsyncConfig() throws {
        let sandbox = try TestSandbox()
        try sandbox.writeConfig(
            """
            {
              "tasks": [
                {
                  "id": "sync",
                  "kind": "rsync_sync",
                  "config": {
                    "sourceDirectory": "\(sandbox.sourceDir)"
                  }
                }
              ]
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "sync", configPath: sandbox.configPath)

        #expect(result.exitCode == 2)
        #expect(result.errorCode == .invalidConfig)
        #expect(result.standardOutput.contains("Invalid rsync_sync config"))
    }

    @Test
    func runsShellCommandTaskFromConfig() throws {
        let sandbox = try TestSandbox()
        try sandbox.writeConfig(
            """
            {
              "tasks": [
                {
                  "id": "say-hello",
                  "kind": "shell_command",
                  "config": {
                    "command": "printf hello",
                    "shellPath": "/bin/zsh"
                  }
                }
              ]
            }
            """
        )

        let runner = FakeProcessRunner()
        runner.result = ProcessResult(exitCode: 0, standardOutput: "hello", standardError: "")

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: runner
        ).run(taskID: "say-hello", configPath: sandbox.configPath)

        #expect(result.exitCode == 0)
        #expect(result.standardOutput == "hello")
        #expect(runner.commands == [
            .init(executable: "/bin/zsh", arguments: ["-lc", "printf hello"], timeoutSeconds: nil)
        ])
    }

    @Test
    func passesTimeoutToShellCommandProcess() throws {
        let sandbox = try TestSandbox()
        try sandbox.writeConfig(
            """
            {
              "schemaVersion": 1,
              "tasks": [
                {
                  "id": "slow",
                  "kind": "shell_command",
                  "config": {
                    "command": "sleep 10",
                    "timeoutSeconds": 5
                  }
                }
              ]
            }
            """
        )

        let runner = FakeProcessRunner()
        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: runner
        ).run(taskID: "slow", configPath: sandbox.configPath)

        #expect(result.exitCode == 0)
        #expect(runner.commands == [
            .init(executable: "/bin/zsh", arguments: ["-lc", "sleep 10"], timeoutSeconds: 5)
        ])
    }

    @Test
    func returnsFailureForInvalidShellCommandConfig() throws {
        let sandbox = try TestSandbox()
        try sandbox.writeConfig(
            """
            {
              "tasks": [
                {
                  "id": "say-hello",
                  "kind": "shell_command",
                  "config": {}
                }
              ]
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "say-hello", configPath: sandbox.configPath)

        #expect(result.exitCode == 2)
        #expect(result.errorCode == .invalidConfig)
        #expect(result.standardOutput.contains("Invalid shell_command config"))
    }

    @Test
    func copiesFileTaskFromConfig() throws {
        let sandbox = try TestSandbox()
        let source = sandbox.root.appendingPathComponent("source.txt")
        let destination = sandbox.root.appendingPathComponent("nested/destination.txt")
        try "copied".write(to: source, atomically: true, encoding: .utf8)
        try sandbox.writeConfig(
            """
            {
              "schemaVersion": 1,
              "tasks": [
                {
                  "id": "copy",
                  "kind": "copy_file",
                  "config": {
                    "sourceFile": "\(source.path)",
                    "destinationFile": "\(destination.path)"
                  }
                }
              ]
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "copy", configPath: sandbox.configPath)

        #expect(result.status == .success)
        #expect(result.exitCode == 0)
        #expect(try String(contentsOf: destination, encoding: .utf8) == "copied")
    }

    @Test
    func copyFileTaskRefusesExistingDestinationWithoutOverwrite() throws {
        let sandbox = try TestSandbox()
        let source = sandbox.root.appendingPathComponent("source.txt")
        let destination = sandbox.root.appendingPathComponent("destination.txt")
        try "source".write(to: source, atomically: true, encoding: .utf8)
        try "existing".write(to: destination, atomically: true, encoding: .utf8)
        try sandbox.writeConfig(
            """
            {
              "schemaVersion": 1,
              "tasks": [
                {
                  "id": "copy",
                  "kind": "copy_file",
                  "config": {
                    "sourceFile": "\(source.path)",
                    "destinationFile": "\(destination.path)"
                  }
                }
              ]
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "copy", configPath: sandbox.configPath)

        #expect(result.status == .failure)
        #expect(result.exitCode == 1)
        #expect(result.errorCode == .destinationExists)
        #expect(try String(contentsOf: destination, encoding: .utf8) == "existing")
    }

    @Test
    func writesFileTaskFromConfig() throws {
        let sandbox = try TestSandbox()
        let destination = sandbox.root.appendingPathComponent("nested/output.txt")
        try sandbox.writeConfig(
            """
            {
              "schemaVersion": 1,
              "tasks": [
                {
                  "id": "write",
                  "kind": "write_file",
                  "config": {
                    "destinationFile": "\(destination.path)",
                    "content": "hello product runtime"
                  }
                }
              ]
            }
            """
        )

        let result = TaskRunner(
            fileSystem: LocalFileSystem(),
            processRunner: FakeProcessRunner()
        ).run(taskID: "write", configPath: sandbox.configPath)

        #expect(result.status == .success)
        #expect(result.exitCode == 0)
        #expect(try String(contentsOf: destination, encoding: .utf8) == "hello product runtime")
    }
}

private final class FakeProcessRunner: ProcessRunning, @unchecked Sendable {
    struct Command: Equatable {
        let executable: String
        let arguments: [String]
        let timeoutSeconds: Int?
    }

    var result = ProcessResult(exitCode: 0, standardOutput: "", standardError: "")
    var commands: [Command] = []

    func run(executable: String, arguments: [String], timeoutSeconds: Int?) throws -> ProcessResult {
        commands.append(Command(executable: executable, arguments: arguments, timeoutSeconds: timeoutSeconds))
        return result
    }
}

private struct TestSandbox {
    let root: URL
    let configPath: String
    let sourceDir: String
    let destDir: String
    let logFile: String
    let lockDir: String

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        configPath = root.appendingPathComponent("tasks.json").path
        sourceDir = root.appendingPathComponent("source").path
        destDir = root.appendingPathComponent("dest").path
        logFile = root.appendingPathComponent("task.log").path
        lockDir = root.appendingPathComponent("task.lock").path
    }

    func writeConfig(_ content: String) throws {
        try content.write(toFile: configPath, atomically: true, encoding: .utf8)
    }
}
