import Foundation
import Combine
import Speech
import AVFoundation

/// 语音输入：系统听写引擎，按住麦克风说话转文字
final class SpeechInputService: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false

    private let audioEngine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    init() {}

    func toggle() {
        if isRecording {
            stop()
        } else {
            start()
        }
    }

    private func start() {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            guard let self, status == .authorized else { return }
            DispatchQueue.main.async { self.requestMic() }
        }
    }

    private func requestMic() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            guard let self, granted else { return }
            DispatchQueue.main.async { self.launch() }
        }
    }

    private func launch() {
        let rec = SFSpeechRecognizer(locale: Locale(identifier: "zh_CN"))
        recognizer = rec
        guard let rec, rec.isAvailable else { return }

        let req = SFSpeechAudioBufferRecognitionRequest()
        request = req

        let node = audioEngine.inputNode
        let format = node.outputFormat(forBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            req.append(buffer)
        }

        try? AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement)
        try? AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            node.removeTap(onBus: 0)
            return
        }

        transcript = ""
        isRecording = true

        task = rec.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let text = result.bestTranscription.formattedString
                DispatchQueue.main.async { self.transcript = text }
            }
            if error != nil || (result?.isFinal ?? false) {
                DispatchQueue.main.async { self.stop() }
            }
        }
    }

    func stop() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
