import Foundation

/// Finds and runs the command-line tools the themes rely on.
public enum Shell {
    public struct Result: Sendable {
        public let status: Int32
        public let output: String
        public var succeeded: Bool { status == 0 }
    }

    /// Apps launched from Finder get a minimal PATH; these are the usual tool locations
    /// (Homebrew on both architectures, cargo, nix, ~/.local).
    public static var searchPath: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let inherited = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")
            .split(separator: ":").map(String.init)
        let extra = [
            "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.cargo/bin", "\(home)/.local/bin",
            "\(home)/.nix-profile/bin", "/etc/profiles/per-user/\(NSUserName())/bin",
            "/run/current-system/sw/bin",
        ]
        var seen: Set<String> = []
        return (extra + inherited).filter { seen.insert($0).inserted }
    }

    public static func find(_ tool: String) -> URL? {
        searchPath.lazy
            .map { URL(fileURLWithPath: $0).appendingPathComponent(tool) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// Runs a command and waits for it, at most `timeout` seconds.
    @discardableResult
    public static func run(
        _ executable: URL, _ arguments: [String] = [], environment: [String: String] = [:],
        timeout: TimeInterval = 30
    ) throws -> Result {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = searchPath.joined(separator: ":")
        env.merge(environment) { _, new in new }
        process.environment = env

        // A file rather than a pipe: a child that outlives the command cannot block the read.
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("theme-manager-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: log) }
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        process.standardOutput = handle
        process.standardError = handle
        process.standardInput = FileHandle.nullDevice

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = finished.wait(timeout: .now() + 2)
            throw ThemeError.commandFailed("\(executable.lastPathComponent) : délai de \(Int(timeout)) s dépassé")
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return Result(status: process.terminationStatus, output: output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // `-a` includes the ancestors, which pgrep and pkill skip by default: from the command line,
    // the terminal to reload is one of them.

    /// Whether a process with exactly this name is running.
    public static func isRunning(_ processName: String) -> Bool {
        (try? run(URL(fileURLWithPath: "/usr/bin/pgrep"), ["-a", "-x", processName]).succeeded) ?? false
    }

    /// Sends a signal to every process with exactly this name.
    public static func signal(_ signal: String, to processName: String) {
        _ = try? run(URL(fileURLWithPath: "/usr/bin/pkill"), ["-\(signal)", "-a", "-x", processName])
    }
}
