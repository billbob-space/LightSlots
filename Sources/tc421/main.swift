import Darwin
import Foundation
import Synchronization
import TC421CLI
import TC421Kit

func readSecret() -> String? {
    var buffer = [CChar](repeating: 0, count: 256)
    guard readpassphrase("Wi-Fi password: ", &buffer, buffer.count, 0) != nil else { return nil }
    return String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
}

final class Journal: Sendable {
    private let file: Mutex<FileHandle?>

    init(path: String?) throws {
        guard let path else {
            file = Mutex(nil)
            return
        }
        let descriptor = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o600)
        guard descriptor >= 0 else { throw UsageError("cannot open \(path)") }
        file = Mutex(FileHandle(fileDescriptor: descriptor, closeOnDealloc: true))
    }

    func write(_ line: String) {
        let time = Date().ISO8601Format(.init(includingFractionalSeconds: true))
        let data = Data("\(time) \(line)\n".utf8)
        file.withLock { handle in
            // Must not fail once the terminal is closed.
            try? FileHandle.standardError.write(contentsOf: data)
            try? handle?.write(contentsOf: data)
        }
    }
}

/// Any stop request lets a preview send its closing frame; a second Ctrl-C quits.
/// Kept out of top-level code, whose closures are bound to the main actor.
func runUntilInterrupted(_ runner: Runner, _ invocation: Invocation) async -> Int32 {
    let operation = Task { await runner.run(invocation) }
    signal(SIGPIPE, SIG_IGN)
    // Closing a terminal may deliver SIGHUP several times: only Ctrl-C forces the exit.
    let sources = [SIGINT, SIGTERM, SIGHUP].map { number in
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
        source.setEventHandler {
            if number == SIGINT, operation.isCancelled { exit(130) }
            operation.cancel()
        }
        source.activate()
        return source
    }
    defer { sources.forEach { $0.cancel() } }
    return await operation.value
}

do {
    let invocation = try Invocation.parse(Array(CommandLine.arguments.dropFirst()))
    let runner = Runner(
        output: { print($0) },
        readInput: { readLine() },
        readPassword: readSecret,
        makeTransport: { invocation in
            let journal = try Journal(path: invocation.logFile)
            let socket = try UDPTransport(localPort: invocation.fromPort, onBroadcast: { host, failure in
                journal.write("> broadcast to \(host): \(failure.map { "\($0)" } ?? "sent")")
            })
            return JournalingTransport(socket) { journal.write($0) }
        }
    )
    exit(await runUntilInterrupted(runner, invocation))
} catch {
    print("error: \(error.message)\n\n\(Invocation.usage)")
    exit(64)
}
