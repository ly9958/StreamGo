import AVFoundation
import AVKit
import MediaPlayer
import Combine

/// Central playback engine supporting AVPlayer (HLS/MP4) with
/// MobileVLCKit fallback for RTMP/RTSP. All features unlocked permanently.
final class PlaybackService: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {

    static let shared = PlaybackService()

    // ── Published State ──────────────────────────────
    @Published var isPlaying: Bool = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var bufferProgress: Float = 0
    @Published var currentItem: MediaItem?
    @Published var currentSpeed: Float = 1.0
    @Published var currentSubtitle: String?
    @Published var availableSubtitles: [String] = []
    @Published var availableAudioTracks: [String] = []
    @Published var selectedAudioTrack: String?
    @Published var errorMessage: String?
    @Published var isBuffering: Bool = false
    @Published var decoderMode: DecoderMode = .auto

    // Playlist
    @Published var playlist: [MediaItem] = []
    @Published var playlistMode: PlaylistMode = .sequential
    @Published var currentIndex: Int = 0

    // ── Internal ─────────────────────────────────────
    private var player: AVPlayer?
    private var playerLayer: AVPlayerLayer?
    private var pipController: AVPictureInPictureController?
    private var pipPossibleObservation: NSKeyValueObservation?
    private var timeObserver: Any?
    private var rateObserver: NSKeyValueObservation?
    private var statusObserver: NSKeyValueObservation?
    private var bufferObserver: NSKeyValueObservation?
    private var itemEndObserver: NSKeyValueObservation?
    private var cancellables = Set<AnyCancellable>()

    private var vlcPlayer: Any?         // VLCMediaPlayer placeholder (use MobileVLCKit)
    private var isVLCFallback: Bool = false

    private override init() {
        super.init()
        setupRemoteCommandCenter()
        setupAudioSession()
        bindSettings()
    }

    deinit {
        cleanupPlayer()
    }

    // MARK: - Settings Binding

    private func bindSettings() {
        PlaybackSettings.shared.$playbackSpeed
            .sink { [weak self] speed in
                self?.setSpeed(speed)
            }
            .store(in: &cancellables)

        PlaybackSettings.shared.$playlistMode
            .sink { [weak self] mode in
                self?.playlistMode = mode
            }
            .store(in: &cancellables)
    }

    // MARK: - Audio Session

    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay, .allowBluetooth])
            try session.setActive(true)
        } catch {
            print("[StreamGo] Audio session error: \(error)")
        }
    }

    // MARK: - Remote Command Center

    private func setupRemoteCommandCenter() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            self?.play()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.playNext()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.playPrevious()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: event.positionTime)
            return .success
        }
    }

    // MARK: - Player Layer

    func makePlayerLayer(frame: CGRect) -> AVPlayerLayer {
        let layer = AVPlayerLayer(player: player)
        layer.frame = frame
        layer.videoGravity = .resizeAspect
        self.playerLayer = layer
        setupPiP(with: layer)
        return layer
    }

    // MARK: - Picture in Picture (Permanently Unlocked)

    private func setupPiP(with sourceLayer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        pipController = AVPictureInPictureController(playerLayer: sourceLayer)
        pipController?.canStartPictureInPictureAutomaticallyFromInline = true
        pipController?.delegate = self
    }

    func startPictureInPicture() {
        guard let pip = pipController else {
            print("[StreamGo] PiP not supported on this device.")
            return
        }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else if pip.isPictureInPicturePossible {
            pip.startPictureInPicture()
        }
    }

    func stopPictureInPicture() {
        pipController?.stopPictureInPicture()
    }

    var isPictureInPictureActive: Bool {
        pipController?.isPictureInPictureActive ?? false
    }

    var isPictureInPicturePossible: Bool {
        pipController?.isPictureInPicturePossible ?? false
    }

    // MARK: - PiP Delegate

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        print("[StreamGo] PiP started")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        print("[StreamGo] PiP stopped")
    }

    // MARK: - Load & Play

    func load(item: MediaItem) {
        currentItem = item
        errorMessage = nil
        isVLCFallback = false

        // Determine whether to use VLC for special protocols
        switch item.streamProtocol {
        case .rtmp, .rtsp:
            loadWithVLC(url: item.url)
            return
        default:
            loadWithAVPlayer(url: item.url)
        }
    }

    func load(url: URL) {
        let item = MediaItem(title: url.lastPathComponent, url: url)
        load(item: item)
    }

    private func loadWithAVPlayer(url: URL) {
        cleanupPlayer()
        isVLCFallback = false

        let asset = AVURLAsset(url: url, options: [
            AVURLAssetPreferPreciseDurationAndTimingKey: true
        ])
        let playerItem = AVPlayerItem(asset: asset)
        player = AVPlayer(playerItem: playerItem)
        player?.allowsExternalPlayback = true

        // Prefer hardware decoder unless user forces software
        if PlaybackSettings.shared.preferredDecoder == .software {
            playerItem.preferredMaximumResolution = .init(width: 3840, height: 2160)
        }

        observePlayerItem(playerItem)
        setupPlayerObservers()
        play()
    }

    private func loadWithVLC(url: URL) {
        // ── MobileVLCKit integration ──
        // When MobileVLCKit is linked, uncomment:
        //
        // let media = VLCMedia(url: url)
        // let vlc = VLCMediaPlayer()
        // vlc.media = media
        // vlc.drawable = /* your UIView */
        // vlc.play()
        // self.vlcPlayer = vlc

        // Fallback: attempt AVPlayer anyway for common formats
        print("[StreamGo] VLC requested for \(url.absoluteString) — load MobileVLCKit for full RTMP/RTSP support.")
        loadWithAVPlayer(url: url)
    }

    // MARK: - Playback Control

    func play() {
        if isVLCFallback {
            // (vlcPlayer as? VLCMediaPlayer)?.play()
        } else {
            player?.play()
        }
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        if isVLCFallback {
            // (vlcPlayer as? VLCMediaPlayer)?.pause()
        } else {
            player?.pause()
        }
        isPlaying = false
        updateNowPlaying()
    }

    func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    func seek(to time: TimeInterval) {
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        player?.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = time
        updateNowPlaying()
    }

    func seek(by seconds: TimeInterval) {
        let target = max(0, min(duration, currentTime + seconds))
        seek(to: target)
    }

    func setSpeed(_ speed: Float) {
        currentSpeed = speed
        player?.rate = speed
    }

    func setVolume(_ volume: Float) {
        player?.volume = min(1, max(0, volume))
    }

    // MARK: - Track Selection

    func selectSubtitle(_ language: String?) {
        guard let playerItem = player?.currentItem else { return }
        guard let group = playerItem.asset.mediaSelectionGroup(forMediaCharacteristic: .legible) else { return }

        if let language = language, language != "off" {
            let options = AVMediaSelectionGroup.mediaSelectionOptions(from: group.options, with: Locale(identifier: language))
            if let option = options.first ?? group.options.first(where: { $0.displayName == language }) {
                playerItem.select(option, in: group)
                currentSubtitle = language
            }
        } else {
            playerItem.select(nil, in: group)
            currentSubtitle = nil
        }
    }

    func selectAudioTrack(_ name: String) {
        guard let playerItem = player?.currentItem else { return }
        guard let group = playerItem.asset.mediaSelectionGroup(forMediaCharacteristic: .audible) else { return }

        if let option = group.options.first(where: { $0.displayName == name }) {
            playerItem.select(option, in: group)
            selectedAudioTrack = name
        }
    }

    // MARK: - Playlist Navigation

    func playNext() {
        guard !playlist.isEmpty else { return }
        let nextIndex: Int
        switch playlistMode {
        case .sequential:
            nextIndex = (currentIndex + 1) % playlist.count
        case .shuffle:
            nextIndex = Int.random(in: 0..<playlist.count)
        case .loopSingle:
            seek(to: 0)
            play()
            return
        case .loopAll:
            nextIndex = (currentIndex + 1) % playlist.count
        }
        currentIndex = nextIndex
        load(item: playlist[nextIndex])
    }

    func playPrevious() {
        guard !playlist.isEmpty else { return }
        let prevIndex = currentIndex - 1
        currentIndex = prevIndex < 0 ? playlist.count - 1 : prevIndex
        load(item: playlist[currentIndex])
    }

    // MARK: - Player Observations

    private func setupPlayerObservers() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player?.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            self?.currentTime = time.seconds
        }
    }

    private func observePlayerItem(_ item: AVPlayerItem) {
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                switch item.status {
                case .readyToPlay:
                    self?.duration = item.duration.seconds.isNaN ? 0 : item.duration.seconds
                    self?.isBuffering = false
                    self?.populateTrackInfo(item)
                case .failed:
                    self?.errorMessage = item.error?.localizedDescription ?? "Playback failed"
                    self?.isBuffering = false
                case .unknown:
                    self?.isBuffering = true
                @unknown default: break
                }
            }
        }

        bufferObserver = item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] item, _ in
            guard let range = item.loadedTimeRanges.first?.timeRangeValue else { return }
            let buffered = CMTimeGetSeconds(range.start) + CMTimeGetSeconds(range.duration)
            let total = item.duration.seconds
            DispatchQueue.main.async {
                self?.bufferProgress = total > 0 ? Float(buffered / total) : 0
            }
        }

        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.handlePlaybackEnd()
        }
    }

    private func populateTrackInfo(_ item: AVPlayerItem) {
        // Subtitles
        if let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .legible) {
            availableSubtitles = group.options.map { $0.displayName }
        }
        // Audio tracks
        if let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .audible) {
            availableAudioTracks = group.options.map { $0.displayName }
        }
    }

    private func handlePlaybackEnd() {
        if playlistMode == .loopSingle {
            seek(to: 0)
            play()
        } else {
            playNext()
        }
    }

    // MARK: - Now Playing Info (Lock Screen / Control Center)

    private func updateNowPlaying() {
        var info: [String: Any] = [:]
        info[MPMediaItemPropertyTitle] = currentItem?.title ?? "StreamGo"
        info[MPMediaItemPropertyArtist] = "StreamGo"
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? currentSpeed : 0
        info[MPNowPlayingInfoPropertyDefaultPlaybackRate] = 1.0

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - Cleanup

    private func cleanupPlayer() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        statusObserver?.invalidate()
        bufferObserver?.invalidate()
        rateObserver?.invalidate()
        if let obs = itemEndObserver {
            NotificationCenter.default.removeObserver(obs)
            itemEndObserver = nil
        }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        playerLayer?.player = nil
        playerLayer = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }
}
