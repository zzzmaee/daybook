import AVFoundation
import SwiftUI
import Speech

/// Записывает голос, проигрывает запись и распознаёт английскую речь.
@MainActor
final class Recorder: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isRecording = false
    @Published private(set) var isPlaying = false
    @Published private(set) var isRecognizing = false
    @Published private(set) var lastFile: URL?
    @Published var problem: String?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?

    static var folder: URL {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func saved() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "m4a" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// keep = true сохраняет запись в архив, иначе файл временный.
    func start(keep: Bool, name: String = "") async {
        problem = nil
        stopPlaying()
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = "Нет доступа к микрофону. Разрешите его в Настройках iOS, раздел Daybook."
            return
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH-mm"
        let clean = name.replacingOccurrences(of: "/", with: " ").prefix(60)
        let url = keep ? Self.folder.appendingPathComponent("\(f.string(from: Date())) \(clean).m4a")
                       : FileManager.default.temporaryDirectory.appendingPathComponent("shadow.m4a")
        do {
            try AudioSession.record()
            let r = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ])
            guard r.record() else { throw CocoaError(.fileWriteUnknown) }
            recorder = r
            lastFile = nil
            isRecording = true
        } catch {
            problem = "Не получилось начать запись. Проверьте, что микрофон не занят звонком."
        }
    }

    @discardableResult
    func stop() -> URL? {
        guard let r = recorder else { return nil }
        r.stop()
        recorder = nil
        isRecording = false
        lastFile = r.url
        AudioSession.playback()
        return r.url
    }

    func play(_ url: URL) {
        stopPlaying()
        AudioSession.playback()
        guard let p = try? AVAudioPlayer(contentsOf: url) else { problem = "Запись не открывается."; return }
        p.delegate = self
        p.play()
        player = p
        isPlaying = true
    }

    func stopPlaying() { player?.stop(); player = nil; isPlaying = false }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.isPlaying = false }
    }

    /// Возвращает текст или nil, если распознать не удалось.
    func transcribe(_ url: URL) async -> String? {
        guard await Recognition.authorize() else {
            problem = "Нет доступа к распознаванию речи. Запись можно прослушать и сравнить на слух."
            return nil
        }
        isRecognizing = true
        defer { isRecognizing = false }
        switch await Recognition.run(url) {
        case .text(let t): return t
        case .nothing: return nil
        case .unavailable:
            problem = "Распознавание сейчас недоступно. Проверьте интернет."
            return nil
        }
    }
}

/// Работа с системным распознаванием. Ответы приходят в фоновом потоке, поэтому код не привязан к главному.
private enum Recognition {
    enum Outcome: Sendable { case text(String), nothing, unavailable }

    static func authorize() async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    static func run(_ url: URL) async -> Outcome {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else { return .unavailable }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        return await withCheckedContinuation { (c: CheckedContinuation<Outcome, Never>) in
            let once = Once()
            _ = recognizer.recognitionTask(with: request) { result, error in
                _ = recognizer // распознаватель должен жить до конца работы
                if let result, result.isFinal {
                    if once.claim() { c.resume(returning: .text(result.bestTranscription.formattedString)) }
                } else if error != nil {
                    if once.claim() { c.resume(returning: .nothing) }
                }
            }
        }
    }
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if used { return false }
        used = true
        return true
    }
}
