import AVFoundation
import SwiftUI

/// Озвучивает слова и тексты системным голосом. Работает без интернета.
@MainActor
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var isSpeaking = false
    @Published private(set) var paragraph: Int?
    private lazy var synth: AVSpeechSynthesizer = {
        let s = AVSpeechSynthesizer()
        s.delegate = self
        return s
    }()
    private var positions: [ObjectIdentifier: Int] = [:]
    private var lastID: ObjectIdentifier?

    func say(_ text: String, _ settings: Settings, slow: Bool = false) {
        stop()
        AudioSession.playback()
        enqueue(text, settings, position: nil, rate: slow ? settings.speechRate * 0.75 : settings.speechRate)
    }

    func read(_ paragraphs: [String], from start: Int, _ settings: Settings) {
        stop()
        AudioSession.playback()
        for i in start..<paragraphs.count { enqueue(paragraphs[i], settings, position: i, rate: settings.speechRate) }
    }

    func stop() {
        positions.removeAll()
        lastID = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        isSpeaking = false
        paragraph = nil
    }

    private func enqueue(_ text: String, _ settings: Settings, position: Int?, rate: Double) {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.voice(settings.britishVoice ? "en-GB" : "en-US")
        u.rate = Float(rate)
        u.postUtteranceDelay = position == nil ? 0 : 0.25
        let id = ObjectIdentifier(u)
        if let position { positions[id] = position }
        lastID = id
        isSpeaking = true
        synth.speak(u)
    }

    /// Берёт лучший из установленных голосов. Качественный голос можно скачать в Настройках iOS.
    static func voice(_ language: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }
            .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: language)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in if let p = self.positions[id] { self.paragraph = p } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if id == self.lastID { self.isSpeaking = false; self.paragraph = nil }
        }
    }
}

enum AudioSession {
    static func playback() {
        let s = AVAudioSession.sharedInstance()
        if s.category != .playback { try? s.setCategory(.playback, mode: .spokenAudio) }
        try? s.setActive(true)
    }
    static func record() throws {
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try s.setActive(true)
    }
}
