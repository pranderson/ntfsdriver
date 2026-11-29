import Foundation

struct ShellResult {
    let status: Int32
    let stdout: String
    let stderr: String

    var ok: Bool { status == 0 }

    /// The most useful single line of output for showing to a person.
    var message: String {
        let text = stderr.isEmpty ? stdout : stderr
        return text
            .split(separator: "\n")
            .map { $0.replacingOccurrences(of: "error: ", with: "") }
            .last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? ""
    }
}

enum Shell {
    /// Runs an executable without a shell, so arguments are never interpreted.
    static func run(_ executable: String, _ arguments: [String]) async -> ShellResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                // UTF-8 so messages containing non-ASCII characters (curly
                // quotes, localized text) are decoded correctly.
                process.environment = [
                    "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
                    "LANG": "en_US.UTF-8",
                    "LC_ALL": "en_US.UTF-8",
                ]
                process.standardInput = FileHandle.nullDevice

                let out = Pipe()
                let err = Pipe()
                process.standardOutput = out
                process.standardError = err

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: ShellResult(status: -1, stdout: "", stderr: error.localizedDescription))
                    return
                }

                // Drain both pipes concurrently so a chatty process can never
                // block on a full pipe buffer.
                var outData = Data()
                var errData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async {
                    outData = out.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                errData = err.fileHandleForReading.readDataToEndOfFile()
                group.wait()
                process.waitUntilExit()

                let result = ShellResult(
                    status: process.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self)
                )
                let output = (result.stdout + result.stderr)
                    .replacingOccurrences(of: "\n", with: " ⏎ ")
                    .prefix(400)
                AppLog.write("run \(([executable] + arguments).joined(separator: " ")) → \(result.status) \(output)")
                continuation.resume(returning: result)
            }
        }
    }
}
