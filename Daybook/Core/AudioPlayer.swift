import AVFoundation
import SwiftUI
import MediaPlayer

struct Track: Hashable, Identifiable {
    var id: String { url.absoluteString }
    let title: String
    let subtitle: String
    let url: URL
    var page: URL?
}

/// Проигрывает подкасты и аудиокниги из интернета, в том числе с заблокированным экраном.
@MainActor
final class AudioPlayer: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var time = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var failed = false
    @Published var rate: Float = 1 { didSet { if isPlaying { player.rate = rate } } }

    /// Каждую секунду звучания сообщает, сколько времени прошло.
    var onTick: ((Double) -> Void)?
    /// Вызывается, когда запись дослушали до конца.
    var onFinish: ((Track) -> Void)?
    var countsTime = true

    private let player = AVPlayer()
    private var statusTask: NSKeyValueObservation?
    private var clock: Any?
    private var ending: Any?

    init() {
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 10), queue: .main) { [weak self] t in
            MainActor.assumeIsolated { self?.tick(t.seconds) }
        }
        ending = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let t = self.track else { return }
                self.isPlaying = false
                self.onFinish?(t)
            }
        }
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.resume() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.pause() }; return .success }
        c.skipBackwardCommand.preferredIntervals = [10]
        c.skipBackwardCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.skip(-10) }; return .success }
        c.skipForwardCommand.preferredIntervals = [10]
        c.skipForwardCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.skip(10) }; return .success }
    }

    func play(_ t: Track) {
        if track == t, !failed { resume(); return }
        track = t
        time = 0
        duration = 0
        failed = false
        let item = AVPlayerItem(url: t.url)
        item.audioTimePitchAlgorithm = .timeDomain
        statusTask = item.observe(\.status) { [weak self] item, _ in
            let bad = item.status == .failed
            Task { @MainActor [weak self] in if bad { self?.failed = true; self?.isPlaying = false } }
        }
        player.replaceCurrentItem(with: item)
        resume()
    }

    func resume() {
        guard track != nil else { return }
        AudioSession.playback()
        player.playImmediately(atRate: rate)
        isPlaying = true
        publish()
    }

    func pause() { player.pause(); isPlaying = false; publish() }
    func toggle() { isPlaying ? pause() : resume() }
    func skip(_ s: Double) { seek(time + s) }
    func seek(_ s: Double) {
        let target = max(0, duration > 0 ? min(s, duration - 1) : s)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 10))
        time = target
        publish()
    }
    func close() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        track = nil
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func tick(_ t: Double) {
        guard t.isFinite else { return }
        time = t
        if let d = player.currentItem?.duration.seconds, d.isFinite { duration = d }
        if isPlaying, player.timeControlStatus == .playing, countsTime { onTick?(1) }
    }

    private func publish() {
        guard let track else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.subtitle,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0
        ]
    }
}
