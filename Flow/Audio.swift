import AVFoundation
import MediaPlayer

/// Bundled ambient bed + chime, lock-screen info. Jellyfin music comes later in Stage 3.
final class Audio {
    private let bed = Audio.player("ambient", "caf"), bell = Audio.player("chime", "m4a")
    private var remote: [(MPRemoteCommand, Any)] = []
    let level: Float

    init(level: Float) {
        self.level = level
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        bed?.numberOfLoops = -1
        bed?.volume = 0
    }

    private static func player(_ name: String, _ ext: String) -> AVAudioPlayer? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { try? AVAudioPlayer(contentsOf: $0) }
    }

    func start(toggle: @escaping () -> Void) {
        try? AVAudioSession.sharedInstance().setActive(true)
        bed?.play()
        bed?.setVolume(level, fadeDuration: 4)
        let c = MPRemoteCommandCenter.shared()
        remote = [c.togglePlayPauseCommand, c.playCommand, c.pauseCommand].map { cmd in
            (cmd, cmd.addTarget { _ in toggle(); return .success })
        }
    }

    func pause() { bed?.pause() }
    func resume() { bed?.play() }
    func fade(out: Bool, over s: Double) { bed?.setVolume(out ? 0 : level, fadeDuration: s) }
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
        bed?.stop()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
