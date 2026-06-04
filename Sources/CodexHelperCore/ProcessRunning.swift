import Foundation

public struct ProcessResult: Sendable, Equatable {
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String

    public init(exitCode: Int32, standardOutput: String, standardError: String) {
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

public protocol ProcessRunning: Sendable {
    func run(executable: String, arguments: [String], timeoutSeconds: Int?) throws -> ProcessResult
}

public struct LocalProcessRunner: ProcessRunning {
    public init() {}

    public func run(executable: String, arguments: [String], timeoutSeconds: Int? = nil) throws -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        final class OutputBox: @unchecked Sendable {
            private let lock = NSLock()
            private var data = Data()

            func append(_ chunk: Data) {
                guard !chunk.isEmpty else { return }
                lock.lock()
                data.append(chunk)
                lock.unlock()
            }

            func string() -> String {
                lock.lock()
                defer { lock.unlock() }
                return String(data: data, encoding: .utf8) ?? ""
            }
        }

        let stdoutBox = OutputBox()
        let stderrBox = OutputBox()
        stdout.fileHandleForReading.readabilityHandler = { handle in
            stdoutBox.append(handle.availableData)
        }
        stderr.fileHandleForReading.readabilityHandler = { handle in
            stderrBox.append(handle.availableData)
        }

        try process.run()
        if let timeoutSeconds, timeoutSeconds > 0 {
            let finished = DispatchSemaphore(value: 0)
            DispatchQueue.global(qos: .utility).async {
                process.waitUntilExit()
                finished.signal()
            }

            if finished.wait(timeout: .now() + .seconds(timeoutSeconds)) == .timedOut {
                process.terminate()
                process.waitUntilExit()
                stdout.fileHandleForReading.readabilityHandler = nil
                stderr.fileHandleForReading.readabilityHandler = nil
                stdoutBox.append(stdout.fileHandleForReading.readDataToEndOfFile())
                stderrBox.append(stderr.fileHandleForReading.readDataToEndOfFile())

                return ProcessResult(
                    exitCode: 124,
                    standardOutput: stdoutBox.string(),
                    standardError: stderrBox.string() + "Process timed out after \(timeoutSeconds) seconds."
                )
            }
        } else {
            process.waitUntilExit()
        }
        stdout.fileHandleForReading.readabilityHandler = nil
        stderr.fileHandleForReading.readabilityHandler = nil
        stdoutBox.append(stdout.fileHandleForReading.readDataToEndOfFile())
        stderrBox.append(stderr.fileHandleForReading.readDataToEndOfFile())

        return ProcessResult(
            exitCode: process.terminationStatus,
            standardOutput: stdoutBox.string(),
            standardError: stderrBox.string()
        )
    }
}
