import AVFoundation
import Speech

/// 키를 누르는 동안 한국어를 받아 적는다.
final class Listener {
    var onLevel: (Float) -> Void = { _ in }
    var onText: (String) -> Void = { _ in }

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var text = ""
    private var finish: ((String) -> Void)?

    static var authorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            && SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    static func requestPermissions(_ done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { mic in
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async { done(mic && status == .authorized) }
            }
        }
    }

    func start() throws {
        cancel()
        text = ""
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer?.supportsOnDeviceRecognition == true { req.requiresOnDeviceRecognition = true }
        request = req

        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { [weak self] buffer, _ in
            req.append(buffer)
            guard let ch = buffer.floatChannelData?[0] else { return }
            let n = Int(buffer.frameLength)
            var sum: Float = 0
            for i in 0..<n { sum += ch[i] * ch[i] }
            let rms = (sum / Float(max(n, 1))).squareRoot()
            DispatchQueue.main.async { self?.onLevel(min(1, rms * 20)) }
        }
        engine.prepare()
        try engine.start()

        task = recognizer?.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let result {
                    self.text = result.bestTranscription.formattedString
                    self.onText(self.text)
                }
                if result?.isFinal == true || error != nil { self.complete() }
            }
        }
    }

    /// 녹음을 끝내고 마지막 인식 결과를 넘긴다 (최대 1.5초 기다림).
    func stop(_ done: @escaping (String) -> Void) {
        guard request != nil else { return done(text) }
        finish = done
        stopAudio()
        request?.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.complete() }
    }

    func cancel() {
        finish = nil
        stopAudio()
        task?.cancel()
        task = nil
        request = nil
    }

    private func complete() {
        guard let done = finish else { return }
        finish = nil
        task?.cancel()
        task = nil
        request = nil
        done(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func stopAudio() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
    }
}
