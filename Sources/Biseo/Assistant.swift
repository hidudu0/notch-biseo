import AVFoundation
import AppKit
import BiseoCore
import Speech

/// 패널 상태와 흐름 (스펙 5.1).
/// 듣기와 일하기는 따로 움직인다. 일하는 중에도 ⌥⌃로 다시 말할 수 있다.
@MainActor
final class Assistant: ObservableObject {
    @Published var visible = false
    @Published var listening = false
    @Published var working = false
    @Published var level: Float = 0
    @Published var heard = ""          // 듣는 중 부분 인식
    @Published var question = ""
    @Published var progress = ""
    @Published var answer = ""
    @Published var error: String?
    @Published var draft = ""
    @Published var focusToken = 0      // 입력칸 포커스 요청

    var onShow: () -> Void = {}
    var onHide: () -> Void = {}

    private var sessionID: String?
    private var runID = 0              // 멈추거나 새로 보낸 뒤 늦게 도착한 이전 실행의 사건을 버린다
    private var screenshotTask: Task<URL?, Never>?
    private var screenshots: [URL] = []
    private let runner = AgentRunner()
    private let listener = Listener()

    init() {
        listener.onLevel = { [weak self] in self?.level = $0 }
        listener.onText = { [weak self] in self?.heard = $0 }
    }

    // MARK: 단축키

    func hotkeyDown() {
        captureScreen()
        show()
        heard = ""
        guard Listener.authorized else {
            error = "마이크·음성 인식 권한이 꺼져 있어요. 메뉴 막대 → 권한 설정 열기. 지금은 타이핑으로 물어보세요."
            return startTyping()
        }
        do {
            try listener.start()
            listening = true
        } catch {
            self.error = "마이크를 열지 못했어요. 타이핑으로 물어보세요."
            startTyping()
        }
    }

    func hotkeyUp(held: TimeInterval) {
        guard listening else { return }
        if pressKind(held: held) == .tap {
            listener.cancel()
            return startTyping()
        }
        listener.stop { [weak self] text in
            guard let self else { return }
            text.isEmpty ? self.startTyping() : self.send(text)
        }
    }

    // MARK: 동작

    func openTyping() {
        captureScreen()
        show()
        startTyping()
    }

    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let unlocked = sessionID != nil && isUnlockPhrase(text)
        listening = false
        working = true
        question = text
        draft = ""
        answer = ""
        error = nil
        progress = "생각 중…"
        runID += 1

        let id = runID
        let shot = screenshotTask
        let resume = sessionID
        Task { [weak self] in
            let url = await shot?.value
            let prompt = url.map { "[지금 화면 캡처: \($0.path)]\n\n\(text)" } ?? text
            self?.runner.run(prompt: prompt, resume: resume, unlocked: unlocked) { [weak self] event in
                guard let self, id == self.runID else { return }
                self.handle(event)
            }
        }
    }

    func stopWork() {
        runner.stop()
        runID += 1
        working = false
        progress = ""
        error = "멈췄어요."
    }

    /// Esc: 일하는 중이면 숨기기만, 아니면 대화 끝.
    func escape() {
        listener.cancel()
        listening = false
        hide()
        if !working { endConversation() }
    }

    // MARK: 내부

    private func handle(_ event: AgentEvent) {
        switch event {
        case .session(let id):
            sessionID = id
        case .text(let t):
            answer = t
        case .tool(let label):
            progress = label
        case .done(let result):
            if !result.isEmpty { answer = result }
            finishWork()
        case .failed(let message):
            error = message
            finishWork()
        }
    }

    private func finishWork() {
        working = false
        progress = ""
        show()
        // 일하는 동안 입력칸이 사라져서 커서도 사라진다. 사용자가 패널에 있으면 되돌린다 (다른 앱에 있으면 뺏지 않는다).
        if NSApp.isActive { focusToken += 1 }
    }

    private func startTyping() {
        listening = false
        focusToken += 1
    }

    private func show() {
        guard !visible else { return }
        onShow()
        visible = true
    }

    private func hide() {
        guard visible else { return }
        visible = false
        onHide()
    }

    private func captureScreen() {
        let point = NSEvent.mouseLocation
        screenshotTask = Task { [weak self] in
            do {
                let url = try await Biseo.captureScreen(under: point)
                self?.screenshots.append(url)
                return url
            } catch {
                if !Permissions.screenRecordingAllowed {
                    self?.error = "화면 기록 권한이 꺼져 있어서 화면 없이 물어볼게요. 메뉴 막대 → 권한 설정 열기."
                }
                return nil
            }
        }
    }

    private func endConversation() {
        runID += 1
        sessionID = nil
        question = ""; answer = ""; progress = ""; error = nil; draft = ""; heard = ""
        screenshots.forEach { try? FileManager.default.removeItem(at: $0) }
        screenshots = []
    }
}

enum Permissions {
    static var screenRecordingAllowed: Bool { CGPreflightScreenCaptureAccess() }

    static func openScreenRecordingSettings() {
        CGRequestScreenCaptureAccess()
        open("Privacy_ScreenCapture")
    }

    static func openMicrophoneSettings() { open("Privacy_Microphone") }
    static func openAccessibilitySettings() { open("Privacy_Accessibility") }

    private static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
