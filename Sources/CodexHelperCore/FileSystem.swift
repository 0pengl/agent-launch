import Foundation

public protocol FileSystem: Sendable {
    func fileExists(atPath path: String, isDirectory: UnsafeMutablePointer<ObjCBool>?) -> Bool
    func createDirectory(atPath path: String, withIntermediateDirectories createIntermediates: Bool) throws
    func createLockDirectory(atPath path: String) throws
    func removeItem(atPath path: String) throws
    func copyItem(atPath sourcePath: String, toPath destinationPath: String) throws
    func append(text: String, toFile path: String) throws
    func write(text: String, toFile path: String) throws
    func readFile(atPath path: String) throws -> String
    func readData(atPath path: String) throws -> Data
}

public struct LocalFileSystem: FileSystem {
    public init() {}

    public func fileExists(atPath path: String, isDirectory: UnsafeMutablePointer<ObjCBool>? = nil) -> Bool {
        FileManager.default.fileExists(atPath: path, isDirectory: isDirectory)
    }

    public func createDirectory(atPath path: String, withIntermediateDirectories createIntermediates: Bool) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: createIntermediates)
    }

    public func createLockDirectory(atPath path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
    }

    public func removeItem(atPath path: String) throws {
        guard FileManager.default.fileExists(atPath: path) else { return }
        try FileManager.default.removeItem(atPath: path)
    }

    public func copyItem(atPath sourcePath: String, toPath destinationPath: String) throws {
        try FileManager.default.copyItem(atPath: sourcePath, toPath: destinationPath)
    }

    public func append(text: String, toFile path: String) throws {
        let data = Data(text.utf8)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: data)
            return
        }

        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    public func write(text: String, toFile path: String) throws {
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    public func readFile(atPath path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8)
    }

    public func readData(atPath path: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: path))
    }
}
