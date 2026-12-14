import AVFoundation
import MediaPlayer

/// Ambient bed + chime (bundled), Jellyfin music on top, lock-screen info.
/// The bed keeps looping (silent under music), so it takes over if the server goes away and keeps the app alive in background.
final class Audio {
    private let bed = Audio.player("ambient", "caf"), bell = Audio.player("chime", "m4a")
    private var remote: [(MPRemoteCommand, Any)] = []
    private var level: Float = 0, bedGoal: Float = 0, paused = false
    private var music: AVQueuePlayer?, source: Source?, load: Task<Void, Never>?
    private var labels: [ObjectIdentifier: String] = [:]
    private static let musicLevel: Float = 0.7

    init(mixing: Bool = false) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: mixing ? .mixWithOthers : [])
        bed?.numberOfLoops = -1
        bed?.volume = 0
    }

    private static func player(_ name: String, _ ext: String) -> AVAudioPlayer? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { try? AVAudioPlayer(contentsOf: $0) }
    }

    func start(toggle: @escaping () -> Void) {
        try? AVAudioSession.sharedInstance().setActive(true)
        bed?.play()
        let c = MPRemoteCommandCenter.shared()
        remote = [c.togglePlayPauseCommand, c.playCommand, c.pauseCommand].map { cmd in
            (cmd, cmd.addTarget { _ in toggle(); return .success })
        }
    }

    /// Switch to what the user chose for this mode.
    func enter(_ mode: Mode) {
        level = mode == .meditate ? 0.6 : mode == .stretch ? 0.35 : 0   // no ambient while lifting
        let next = Jellyfin.source(mode)
        guard next != source else { return }
        dropMusic()
        source = next
        guard let next else { return }
        load = Task { @MainActor [weak self] in
            // ponytail: one try per block, ambient if it fails; retry if flaky networks turn out to matter
            guard let tracks = try? await Jellyfin.tracks(next), !Task.isCancelled, let self, !tracks.isEmpty else { return }
            let items = tracks.map { AVPlayerItem(url: $0.url) }
            self.labels = Dictionary(uniqueKeysWithValues: zip(items.map { ObjectIdentifier($0) }, tracks.map(\.label)))
            let q = AVQueuePlayer(items: items)
            q.volume = 0
            self.music = q
            if !self.paused { q.play() }
        }
    }

    /// Called every tick (0.25 s) while running: ends softly when `quiet`, else fades music in over the bed.
    /// `duck` lowers the music during a rest.
    func update(quiet: Bool, duck: Bool = false) {
        if music?.currentItem?.status == .failed { music?.advanceToNextItem() }
        let over = quiet ? 10.0 : 4.0
        let goal = quiet || track != nil ? 0 : level
        if goal != bedGoal { bedGoal = goal; bed?.setVolume(goal, fadeDuration: over) }
        if let m = music {
            let step = Self.musicLevel * Float(0.25 / over)
            m.volume += min(max((quiet ? 0 : duck ? 0.2 : Self.musicLevel) - m.volume, -step), step)
        }
    }

    /// Label of the song that is really playing.
    var track: String? {
        guard let m = music, m.timeControlStatus == .playing, let i = m.currentItem else { return nil }
        return labels[ObjectIdentifier(i)]
    }

    private func dropMusic() { load?.cancel(); music?.pause(); music = nil; labels = [:]; source = nil }

    /// Music only: the silent bed keeps running, so a rest timer survives in background.
    func toggleMusic() { if music?.timeControlStatus == .paused { music?.play() } else { music?.pause() } }

    func pause() { paused = true; bed?.pause(); music?.pause() }
    func resume() { paused = false; bed?.play(); music?.play() }
    func chime() { bell?.currentTime = 0; bell?.play() }

    func nowPlaying(title: String, routine: String, length: Double, at: Double, playing: Bool) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title, MPMediaItemPropertyArtist: routine,
            MPMediaItemPropertyPlaybackDuration: length, MPNowPlayingInfoPropertyElapsedPlaybackTime: at,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
    }

    func stop() {
        for (cmd, token) in remote { cmd.removeTarget(token) }
        remote = []
        dropMusic()
        bed?.stop()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
