import CodexHelperCore
import Foundation

func parseArguments(_ arguments: [String]) -> (rootPath: String, queueRootPaths: [String])? {
    guard !arguments.isEmpty else {
        return (AgentPaths.defaultRootPath(), [])
    }

    var rootPath = AgentPaths.defaultRootPath()
    var queueRootPaths: [String] = []
    var index = 0

    while index < arguments.count {
        switch arguments[index] {
        case "--root":
            guard index + 1 < arguments.count else { return nil }
            rootPath = arguments[index + 1]
            index += 2
        case "--queue-root":
            guard index + 1 < arguments.count else { return nil }
            queueRootPaths.append(arguments[index + 1])
            index += 2
        default:
            return nil
        }
    }

    return (rootPath, queueRootPaths)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let options = parseArguments(arguments) else {
    FileHandle.standardOutput.write(Data("usage: CodexHelperAgent [--root <root-path>] [--queue-root <queue-root-path>]\n".utf8))
    fflush(stdout)
    exit(2)
}

let summary = AgentRequestProcessor(
    rootPath: options.rootPath,
    queueRootPaths: options.queueRootPaths
).processPendingRequests()
let output = "processed=\(summary.processed) failed=\(summary.failed) skipped=\(summary.skipped)\n"
FileHandle.standardOutput.write(Data(output.utf8))
fflush(stdout)
exit(summary.failed > 0 ? 1 : 0)
