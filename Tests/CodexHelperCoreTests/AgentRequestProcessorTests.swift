import CodexHelperCore
import Foundation
import Testing

struct AgentRequestProcessorTests {
    @Test
    func processesValidRequestAndWritesSuccessResult() throws {
        let sandbox = try AgentSandbox()
        try sandbox.writeRequest(
            id: "sync-1",
            task: "sync",
            config: sandbox.taskConfigPath
        )

        let runner = FakeAgentTaskRunner()
        runner.result = TaskResult(exitCode: 0, standardOutput: "done", standardError: "")

        let processed = AgentRequestProcessor(rootPath: sandbox.root.path, taskRunner: runner).processPendingRequests()

        #expect(processed.processed == 1)
        #expect(runner.requests == [
            .init(taskID: "sync", configPath: sandbox.taskConfigPath)
        ])
        #expect(!FileManager.default.fileExists(atPath: sandbox.requestPath("sync-1")))
        #expect(!FileManager.default.fileExists(atPath: sandbox.processingPath("sync-1")))

        let result = try sandbox.readResult(id: "sync-1")
        #expect(result.id == "sync-1")
        #expect(result.status == "success")
        #expect(result.exitCode == 0)
        #expect(result.standardOutput == "done")
        #expect(result.standardError == "")
        #expect(result.startedAt <= result.finishedAt)
        let resultText = try String(contentsOf: sandbox.results.appendingPathComponent("sync-1.json"), encoding: .utf8)
        #expect(resultText.contains("\"errorCode\""))
    }

    @Test
    func writesFailureResultForNonZeroTaskExit() throws {
        let sandbox = try AgentSandbox()
        try sandbox.writeRequest(
            id: "sync-2",
            task: "sync",
            config: sandbox.taskConfigPath
        )

        let runner = FakeAgentTaskRunner()
        runner.result = TaskResult(
            exitCode: 7,
            standardOutput: "partial",
            standardError: "network down",
            errorCode: .processFailed
        )

        let processed = AgentRequestProcessor(rootPath: sandbox.root.path, taskRunner: runner).processPendingRequests()

        #expect(processed.processed == 1)
        let result = try sandbox.readResult(id: "sync-2")
        #expect(result.status == "failure")
        #expect(result.exitCode == 7)
        #expect(result.errorCode == "processFailed")
        #expect(result.standardOutput == "partial")
        #expect(result.standardError == "network down")
    }

    @Test
    func movesInvalidRequestJsonToFailed() throws {
        let sandbox = try AgentSandbox()
        try "{ bad json".write(to: sandbox.requests.appendingPathComponent("broken.json"), atomically: true, encoding: .utf8)

        let runner = FakeAgentTaskRunner()
        let processed = AgentRequestProcessor(rootPath: sandbox.root.path, taskRunner: runner).processPendingRequests()

        #expect(processed.processed == 0)
        #expect(processed.failed == 1)
        #expect(runner.requests.isEmpty)

        let failedPath = sandbox.failed.appendingPathComponent("broken.json").path
        #expect(FileManager.default.fileExists(atPath: failedPath))
        let failedText = try String(contentsOfFile: failedPath, encoding: .utf8)
        #expect(failedText.contains("error"))
    }

    @Test
    func movesRequestMissingRequiredFieldsToFailed() throws {
        let sandbox = try AgentSandbox()
        try """
        {
          "id": "missing-task",
          "config": "\(sandbox.taskConfigPath)"
        }
        """.write(to: sandbox.requests.appendingPathComponent("missing-task.json"), atomically: true, encoding: .utf8)

        let runner = FakeAgentTaskRunner()
        let processed = AgentRequestProcessor(rootPath: sandbox.root.path, taskRunner: runner).processPendingRequests()

        #expect(processed.processed == 0)
        #expect(processed.failed == 1)
        #expect(runner.requests.isEmpty)
        #expect(FileManager.default.fileExists(atPath: sandbox.failed.appendingPathComponent("missing-task.json").path))
    }

    @Test
    func skipsRequestWhenResultAlreadyExists() throws {
        let sandbox = try AgentSandbox()
        try sandbox.writeRequest(
            id: "sync-3",
            task: "sync",
            config: sandbox.taskConfigPath
        )
        try """
        {
          "id": "sync-3",
          "status": "success",
          "exitCode": 0,
          "standardOutput": "existing",
          "standardError": "",
          "startedAt": "2026-06-03T12:00:00Z",
          "finishedAt": "2026-06-03T12:00:01Z"
        }
        """.write(to: sandbox.results.appendingPathComponent("sync-3.json"), atomically: true, encoding: .utf8)

        let runner = FakeAgentTaskRunner()
        let processed = AgentRequestProcessor(rootPath: sandbox.root.path, taskRunner: runner).processPendingRequests()

        #expect(processed.skipped == 1)
        #expect(runner.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: sandbox.requestPath("sync-3")))
    }

    @Test
    func canUseSeparateQueueRootFromInstallRoot() throws {
        let installRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let queueSandbox = try AgentSandbox()
        try queueSandbox.writeRequest(
            id: "sync-queue",
            task: "sync",
            config: queueSandbox.taskConfigPath
        )

        let runner = FakeAgentTaskRunner()
        runner.result = TaskResult(exitCode: 0, standardOutput: "queued", standardError: "")

        let processed = AgentRequestProcessor(
            rootPath: installRoot.path,
            queueRootPath: queueSandbox.root.path,
            taskRunner: runner
        ).processPendingRequests()

        #expect(processed.processed == 1)
        #expect(FileManager.default.fileExists(atPath: queueSandbox.results.appendingPathComponent("sync-queue.json").path))
        #expect(!FileManager.default.fileExists(atPath: installRoot.appendingPathComponent("results/sync-queue.json").path))
    }

    @Test
    func canProcessMultipleQueueRoots() throws {
        let installRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let ideasQueue = try AgentSandbox()
        let harnessQueue = try AgentSandbox()
        try ideasQueue.writeRequest(id: "ideas-sync", task: "sync", config: ideasQueue.taskConfigPath)
        try harnessQueue.writeRequest(id: "harness-sync", task: "sync", config: harnessQueue.taskConfigPath)

        let runner = FakeAgentTaskRunner()
        runner.result = TaskResult(exitCode: 0, standardOutput: "ok", standardError: "")

        let processed = AgentRequestProcessor(
            rootPath: installRoot.path,
            queueRootPaths: [ideasQueue.root.path, harnessQueue.root.path],
            taskRunner: runner
        ).processPendingRequests()

        #expect(processed.processed == 2)
        #expect(FileManager.default.fileExists(atPath: ideasQueue.results.appendingPathComponent("ideas-sync.json").path))
        #expect(FileManager.default.fileExists(atPath: harnessQueue.results.appendingPathComponent("harness-sync.json").path))
        #expect(runner.requests == [
            .init(taskID: "sync", configPath: ideasQueue.taskConfigPath),
            .init(taskID: "sync", configPath: harnessQueue.taskConfigPath),
        ])
    }
}

private final class FakeAgentTaskRunner: AgentTaskRunning, @unchecked Sendable {
    struct Request: Equatable {
        let taskID: String
        let configPath: String
    }

    var result = TaskResult(exitCode: 0, standardOutput: "")
    var requests: [Request] = []

    func run(taskID: String, configPath: String) -> TaskResult {
        requests.append(Request(taskID: taskID, configPath: configPath))
        return result
    }
}

private struct AgentSandbox {
    let root: URL
    let requests: URL
    let processing: URL
    let results: URL
    let failed: URL
    let taskConfigPath: String

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        requests = root.appendingPathComponent("requests")
        processing = root.appendingPathComponent("processing")
        results = root.appendingPathComponent("results")
        failed = root.appendingPathComponent("failed")
        taskConfigPath = root.appendingPathComponent("tasks.json").path
        for directory in [requests, processing, results, failed] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    func writeRequest(id: String, task: String, config: String) throws {
        try """
        {
          "id": "\(id)",
          "task": "\(task)",
          "config": "\(config)",
          "createdAt": "2026-06-03T12:00:00+08:00"
        }
        """.write(to: requests.appendingPathComponent("\(id).json"), atomically: true, encoding: .utf8)
    }

    func requestPath(_ id: String) -> String {
        requests.appendingPathComponent("\(id).json").path
    }

    func processingPath(_ id: String) -> String {
        processing.appendingPathComponent("\(id).json").path
    }

    func readResult(id: String) throws -> AgentTaskResult {
        let data = try Data(contentsOf: results.appendingPathComponent("\(id).json"))
        return try JSONDecoder().decode(AgentTaskResult.self, from: data)
    }
}
