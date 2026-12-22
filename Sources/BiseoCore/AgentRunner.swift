import Foundation

/// `claude -p`를 돌리고 stream-json 사건을 메인 스레드로 넘긴다. 한 번에 하나만 돈다.
/// 멈춘 실행에서 늦게 온 사건은 호출하는 쪽(Assistant.runID)이 버린다.
public final class AgentRunner {
    private var process: Process?

    public init() {}

    public func run(prompt: String, resume: String?, unlocked: Bool, onEvent: @escaping (AgentEvent) -> Void) {
        stop()
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "\(home)/.local/bin/claude")
        p.arguments = agentArguments(prompt: prompt, resume: resume, unlocked: unlocked)
        p.currentDirectoryURL = URL(fileURLWithPath: "\(home)/Desktop")

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let token = try? String(contentsOfFile: "\(home)/.biseo/token", encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            env["CLAUDE_CODE_OAUTH_TOKEN"] = token
        }
        p.environment = env

        let out = Pipe()
        let errURL = FileManager.default.temporaryDirectory.appendingPathComponent("biseo-err-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: errURL.path, contents: nil)
        p.standardOutput = out
        p.standardError = try? FileHandle(forWritingTo: errURL)
        p.standardInput = FileHandle.nullDevice

        let emit: (AgentEvent) -> Void = { e in DispatchQueue.main.async { onEvent(e) } }
        do {
            try p.run()
        } catch {
            emit(.failed("claude를 실행하지 못했어요: \(error.localizedDescription)"))
            return
        }
        process = p

        Thread.detachNewThread {
            var finished = false
            var buffer = Data()
            let handle = out.fileHandleForReading
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let nl = buffer.firstIndex(of: 0x0A) {
                    let line = String(decoding: buffer[buffer.startIndex..<nl], as: UTF8.self)
                    buffer.removeSubrange(buffer.startIndex...nl)
                    for e in parseStreamLine(line) {
                        if case .done = e { finished = true }
                        if case .failed = e { finished = true }
                        emit(e)
                    }
                }
            }
            p.waitUntilExit()
            let err = (try? String(contentsOf: errURL, encoding: .utf8)) ?? ""
            try? FileManager.default.removeItem(at: errURL)
            if !finished {
                let first = err.split(separator: "\n").first { !$0.hasPrefix("Warning") }
                emit(.failed(first.map(String.init) ?? "비서가 중간에 멈췄어요 (코드 \(p.terminationStatus))"))
            }
        }
    }

    public func stop() {
        guard let p = process, p.isRunning else { return }
        p.terminate()
    }
}
