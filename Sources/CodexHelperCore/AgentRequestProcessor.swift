import Foundation

public protocol AgentTaskRunning: Sendable {
    func run(taskID: String, configPath: String) -> TaskResult
}

extension TaskRunner: AgentTaskRunning {}

public struct AgentTaskRequest: Decodable, Sendable, Equatable {
    public let id: String
    public let task: String
    public let config: String
    public let createdAt: String?

    public init(id: String, task: String, config: String, createdAt: String? = nil) {
        self.id = id
        self.task = task
        self.config = config
        self.createdAt = createdAt
    }
}

public struct AgentTaskResult: Codable, Sendable, Equatable {
    public let id: String
    public let status: String
    public let exitCode: Int32
    public let errorCode: String?
    public let standardOutput: String
    public let standardError: String
    public let startedAt: String
    public let finishedAt: String

    private enum CodingKeys: String, CodingKey {
        case id
        case status
        case exitCode
        case errorCode
        case standardOutput
        case standardError
        case startedAt
        case finishedAt
    }

    public init(
        id: String,
        status: String,
        exitCode: Int32,
        errorCode: String? = nil,
        standardOutput: String,
        standardError: String,
        startedAt: String,
        finishedAt: String
    ) {
        self.id = id
        self.status = status
        self.exitCode = exitCode
        self.errorCode = errorCode
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.startedAt = startedAt
        self.finishedAt = finishedAt
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(status, forKey: .status)
        try container.encode(exitCode, forKey: .exitCode)
        if let errorCode {
            try container.encode(errorCode, forKey: .errorCode)
        } else {
            try container.encodeNil(forKey: .errorCode)
        }
        try container.encode(standardOutput, forKey: .standardOutput)
        try container.encode(standardError, forKey: .standardError)
        try container.encode(startedAt, forKey: .startedAt)
        try container.encode(finishedAt, forKey: .finishedAt)
    }
}

public struct AgentProcessSummary: Sendable, Equatable {
    public let processed: Int
    public let failed: Int
    public let skipped: Int

    public init(processed: Int = 0, failed: Int = 0, skipped: Int = 0) {
        self.processed = processed
        self.failed = failed
        self.skipped = skipped
    }
}

public struct AgentRequestProcessor {
    private let rootPath: String
    private let queueRootPaths: [String]
    private let taskRunner: any AgentTaskRunning
    private let fileManager: FileManager
    private let dateProvider: @Sendable () -> Date

    public init(
        rootPath: String = AgentPaths.defaultRootPath(),
        queueRootPath: String? = nil,
        queueRootPaths: [String] = [],
        taskRunner: any AgentTaskRunning = TaskRunner(),
        fileManager: FileManager = .default,
        dateProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.rootPath = NSString(string: rootPath).expandingTildeInPath
        let explicitQueueRoots = queueRootPaths.map { NSString(string: $0).expandingTildeInPath }
        if !explicitQueueRoots.isEmpty {
            self.queueRootPaths = explicitQueueRoots
        } else if let queueRootPath {
            self.queueRootPaths = [NSString(string: queueRootPath).expandingTildeInPath]
        } else {
            self.queueRootPaths = []
        }
        self.taskRunner = taskRunner
        self.fileManager = fileManager
        self.dateProvider = dateProvider
    }

    public func processPendingRequests() -> AgentProcessSummary {
        let queueRoots = queueRootPaths.isEmpty ? [nil] : queueRootPaths.map(Optional.some)
        var total = AgentProcessSummary()
        for queueRoot in queueRoots {
            let paths = AgentPaths(rootPath: rootPath, queueRootPath: queueRoot)
            let summary = processPendingRequests(paths: paths)
            total = AgentProcessSummary(
                processed: total.processed + summary.processed,
                failed: total.failed + summary.failed,
                skipped: total.skipped + summary.skipped
            )
        }
        return total
    }

    private func processPendingRequests(paths: AgentPaths) -> AgentProcessSummary {
        do {
            try paths.ensureDirectories(fileManager: fileManager)
            let requestURLs = try fileManager.contentsOfDirectory(
                at: paths.requests,
                includingPropertiesForKeys: nil
            )
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

            var processed = 0
            var failed = 0
            var skipped = 0

            for requestURL in requestURLs {
                let outcome = process(requestURL: requestURL, paths: paths)
                switch outcome {
                case .processed:
                    processed += 1
                case .failed:
                    failed += 1
                case .skipped:
                    skipped += 1
                }
            }

            return AgentProcessSummary(processed: processed, failed: failed, skipped: skipped)
        } catch {
            return AgentProcessSummary(failed: 1)
        }
    }

    private func process(requestURL: URL, paths: AgentPaths) -> ProcessOutcome {
        do {
            let data = try Data(contentsOf: requestURL)
            let request = try JSONDecoder().decode(AgentTaskRequest.self, from: data)

            guard !request.id.isEmpty, !request.task.isEmpty, !request.config.isEmpty else {
                try moveToFailed(requestURL: requestURL, paths: paths, error: "Missing required id, task, or config.")
                return .failed
            }

            let resultURL = paths.results.appendingPathComponent("\(request.id).json")
            if fileManager.fileExists(atPath: resultURL.path) {
                try fileManager.removeItem(at: requestURL)
                return .skipped
            }

            let processingURL = paths.processing.appendingPathComponent("\(request.id).json")
            try replaceItem(at: processingURL, with: requestURL)

            let startedAt = isoString(dateProvider())
            let taskResult = taskRunner.run(taskID: request.task, configPath: request.config)
            let finishedAt = isoString(dateProvider())
            let agentResult = AgentTaskResult(
                id: request.id,
                status: taskResult.status.rawValue,
                exitCode: taskResult.exitCode,
                errorCode: taskResult.errorCode?.rawValue,
                standardOutput: taskResult.standardOutput,
                standardError: taskResult.standardError,
                startedAt: startedAt,
                finishedAt: finishedAt
            )

            let resultData = try JSONEncoder.prettyAgentEncoder.encode(agentResult)
            try resultData.write(to: resultURL, options: .atomic)
            try fileManager.removeItem(at: processingURL)
            return .processed
        } catch {
            try? moveToFailed(requestURL: requestURL, paths: paths, error: String(describing: error))
            return .failed
        }
    }

    private func replaceItem(at destinationURL: URL, with sourceURL: URL) throws {
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.moveItem(at: sourceURL, to: destinationURL)
    }

    private func moveToFailed(requestURL: URL, paths: AgentPaths, error: String) throws {
        let failedURL = paths.failed.appendingPathComponent(requestURL.lastPathComponent)
        let original = (try? String(contentsOf: requestURL, encoding: .utf8)) ?? ""
        let record = AgentFailedRequest(error: error, original: original)
        let data = try JSONEncoder.prettyAgentEncoder.encode(record)
        try data.write(to: failedURL, options: .atomic)
        try? fileManager.removeItem(at: requestURL)
    }

    private func isoString(_ date: Date) -> String {
        ISO8601DateFormatter.agentFormatter.string(from: date)
    }

    private enum ProcessOutcome {
        case processed
        case failed
        case skipped
    }
}

private struct AgentFailedRequest: Codable {
    let error: String
    let original: String
}

public struct AgentPaths: Sendable, Equatable {
    public let root: URL
    public let bin: URL
    public let requests: URL
    public let processing: URL
    public let results: URL
    public let failed: URL
    public let logs: URL
    public let tmp: URL

    public init(rootPath: String, queueRootPath: String? = nil) {
        root = URL(fileURLWithPath: NSString(string: rootPath).expandingTildeInPath)
        let queueRoot = URL(fileURLWithPath: NSString(string: queueRootPath ?? rootPath).expandingTildeInPath)
        bin = root.appendingPathComponent("bin")
        requests = queueRoot.appendingPathComponent("requests")
        processing = queueRoot.appendingPathComponent("processing")
        results = queueRoot.appendingPathComponent("results")
        failed = queueRoot.appendingPathComponent("failed")
        logs = root.appendingPathComponent("logs")
        tmp = root.appendingPathComponent("tmp")
    }

    public static func defaultRootPath() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/Library/Application Support/CodexHelper"
    }

    public func ensureDirectories(fileManager: FileManager = .default) throws {
        for directory in [root, bin, requests, processing, results, failed, logs, tmp] {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }
}

private extension JSONEncoder {
    static var prettyAgentEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension ISO8601DateFormatter {
    static let agentFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}
