import Foundation

/// Reads a pipe while the process writes to it. A pipe holds about 64 KB: a process whose output nobody reads
/// stops at that point and never exits.
public final class OutputCollector: @unchecked Sendable {
    public let pipe = Pipe()
    private let limit: Int
    private let lock = NSLock()
    private let closed = DispatchSemaphore(value: 0)
    private var data = Data()

    /// Keeps the last `limit` bytes.
    public init(limit: Int = .max) {
        self.limit = limit
        pipe.fileHandleForReading.readabilityHandler = { [self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                closed.signal()
            } else {
                append(chunk)
            }
        }
    }

    /// Call after the process has exited. A child that it left behind can keep the pipe open, so the wait for the
    /// end of the output is short.
    public func finish(timeout: TimeInterval = 1) -> String {
        _ = closed.wait(timeout: .now() + timeout)
        pipe.fileHandleForReading.readabilityHandler = nil
        return lock.withLock { String(decoding: data, as: UTF8.self) }
    }

    private func append(_ chunk: Data) {
        lock.withLock {
            data.append(chunk)
            if data.count > limit { data = Data(data.suffix(limit)) }
        }
    }
}

public enum CommandRunner {
    /// Code -1 means that the command could not be started; `stderr` then has the reason.
    public static func run(
        _ executable: String, arguments: [String], environment: [String: String]
    ) async -> (code: Int32, stdout: String, stderr: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = environment
                let output = OutputCollector()
                let errors = OutputCollector()
                process.standardOutput = output.pipe
                process.standardError = errors.pipe
                do {
                    try process.run()
                } catch {
                    _ = output.finish(timeout: 0)
                    _ = errors.finish(timeout: 0)
                    continuation.resume(returning: (-1, "", error.localizedDescription))
                    return
                }
                process.waitUntilExit()
                continuation.resume(returning: (process.terminationStatus, output.finish(), errors.finish()))
            }
        }
    }
}
