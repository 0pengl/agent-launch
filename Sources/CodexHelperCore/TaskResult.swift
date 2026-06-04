import Foundation

public enum TaskStatus: String, Codable, Sendable, Equatable {
    case success
    case failure
}

public enum TaskErrorCode: String, Codable, Sendable, Equatable {
    case configLoadFailed
    case invalidConfig
    case processFailed
    case destinationExists
    case sourceNotFound
    case destinationNotFound
    case unsupportedSchemaVersion
    case unsupportedTaskKind
    case unknownTask
    case unexpectedError
}

public struct TaskResult: Codable, Sendable, Equatable {
    public let status: TaskStatus
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String
    public let errorCode: TaskErrorCode?

    private enum CodingKeys: String, CodingKey {
        case status
        case exitCode
        case standardOutput
        case standardError
        case errorCode
    }

    public init(
        exitCode: Int32,
        standardOutput: String,
        standardError: String = "",
        errorCode: TaskErrorCode? = nil
    ) {
        status = exitCode == 0 ? .success : .failure
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.errorCode = errorCode
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(status, forKey: .status)
        try container.encode(exitCode, forKey: .exitCode)
        try container.encode(standardOutput, forKey: .standardOutput)
        try container.encode(standardError, forKey: .standardError)
        if let errorCode {
            try container.encode(errorCode, forKey: .errorCode)
        } else {
            try container.encodeNil(forKey: .errorCode)
        }
    }
}
