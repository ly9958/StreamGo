import SwiftUI
import AVFoundation
import MediaPlayer

/// Minimalist full-screen player with gesture controls:
/// — Left edge vertical drag: brightness
/// — Right edge vertical drag: volume
/// — Horizontal drag: seek
/// — Tap center: toggle play/pause
/// — Long press: speed picker
///
/// All premium features (PiP, recording, background) permanently unlocked.
struct PlayerView: View {

    @StateObject private var playback = PlaybackService.shared
    @StateObject private var settings = PlaybackSettings.shared
    @StateObject private var recording = RecordingService.shared
    @StateObject private var jsEngine = JSEngineService.shared

    @State private var showControls: Bool = true
    @State private var controlsAutoHideTask: Task<Void, Never>?
    @State private var showSpeedPicker: Bool = false
    @State private var showTrackPicker: Bool = false
    @State private var showSubtitlePicker: Bool = false
    @State private var showResolutionPicker: Bool = false
    @State private var showPlaylistSheet: Bool = false
    @State private var showJSSheet: Bool = false

    @State private var volumeBeforeDrag: Float = 0
    @State private var brightnessBeforeDrag: CGFloat = 0

    // Gesture state
    @State private var dragActive: Bool = false
    @State private var dragType: DragType = .none
    @State private var dragAccumulator: CGFloat = 0

    enum DragType { case none, seek, volume, brightness }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Video layer
                StreamVideoView()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .ignoresSafeArea()

                // Gesture overlay
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { value in handleDragChanged(value, size: geo.size) }
                            .onEnded { value in handleDragEnded(value, size: geo.size) }
                    )
                    .onTapGesture(count: 2) {
                        playback.togglePlayPause()
                    }
                    .onLongPressGesture(minimumDuration: 0.5) {
                        showSpeedPicker = true
                    }

                // Overlay controls
                if showControls {
                    controlsOverlay(size: geo.size)
                }

                // Speed picker popup
                if showSpeedPicker {
                    speedPickerPopup
                }

                // Buffering indicator
                if playback.isBuffering {
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                }

                // Error banner
                if let error = playback.errorMessage {
                    VStack {
                        Text(error)
                            .font(.caption)
                            .padding(12)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .padding(.top, 60)
                        Spacer()
                    }
                }
            }
        }
        .sheet(isPresented: $showPlaylistSheet) {
            playlistSheet
        }
        .sheet(isPresented: $showJSSheet) {
            jsScriptSheet
        }
        .onAppear { resetControlsTimer() }
        .onDisappear { controlsAutoHideTask?.cancel() }
        .statusBarHidden()
        .preferredColorScheme(.dark)
    }

    // MARK: - Controls Overlay

    private func controlsOverlay(size: CGSize) -> some View {
        VStack(spacing: 0) {
            // Top bar
            topControlBar

            Spacer()

            // Center play/pause
            centerControls

            Spacer()

            // Bottom bar
            bottomControlBar(size: size)
        }
        .transition(.opacity)
    }

    // MARK: - Top Bar

    private var topControlBar: some View {
        HStack {
            // Title
            VStack(alignment: .leading, spacing: 2) {
                Text(playback.currentItem?.title ?? "StreamGo")
                    .font(.headline)
                    .fontWeight(.bold)
                    .lineLimit(1)
                if let protocolName = playback.currentItem?.streamProtocol.rawValue,
                   playback.currentItem?.streamProtocol != .mp4 {
                    Text(protocolName)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.8))
                        .clipShape(Capsule())
                }
            }
            .foregroundColor(.white)

            Spacer()

            // PiP button — always available
            Button {
                startPictureInPicture()
            } label: {
                Image(systemName: "pip.enter")
                    .font(.title3)
            }

            // Multi window — always available
            Button {
                openMultiWindow()
            } label: {
                Image(systemName: "square.on.square")
                    .font(.title3)
            }

            // Playlist
            Button {
                showPlaylistSheet = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
            }

            // JS console
            Button {
                showJSSheet = true
            } label: {
                Image(systemName: "curlybraces")
                    .font(.title3)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 48)
        .padding(.bottom, 12)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [Color.black.opacity(0.7), Color.clear]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    // MARK: - Center Controls

    private var centerControls: some View {
        HStack(spacing: 40) {
            // Skip back 15s
            Button {
                playback.seek(by: -15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.title)
                    .foregroundColor(.white)
            }

            // Play / Pause
            Button {
                playback.togglePlayPause()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.white)
            }

            // Skip forward 15s
            Button {
                playback.seek(by: 15)
            } label: {
                Image(systemName: "goforward.15")
                    .font(.title)
                    .foregroundColor(.white)
            }
        }
    }

    // MARK: - Bottom Bar

    private func bottomControlBar(size: CGSize) -> some View {
        VStack(spacing: 8) {
            // Progress slider
            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { playback.currentTime },
                        set: { playback.seek(to: $0) }
                    ),
                    in: 0...max(playback.duration, 1)
                )
                .tint(.purple)

                HStack {
                    Text(formatTime(playback.currentTime))
                    Spacer()
                    Text(formatTime(playback.duration))
                }
                .font(.caption2)
                .foregroundColor(.white.opacity(0.7))
            }

            // Action buttons
            HStack(spacing: 24) {
                Spacer()

                // Decoder toggle
                Button {
                    cycleDecoder()
                } label: {
                    Image(systemName: settings.preferredDecoder == .hardware ? "cpu" : "memorychip")
                        .font(.callout)
                    Text(settings.preferredDecoder.rawValue)
                        .font(.caption2)
                }

                Spacer()

                // Speed indicator
                Button {
                    showSpeedPicker.toggle()
                } label: {
                    Text("\(String(format: "%.1f", playback.currentSpeed))x")
                        .font(.caption)
                        .fontWeight(.bold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }

                Spacer()

                // Subtitles
                if !playback.availableSubtitles.isEmpty {
                    Button {
                        showSubtitlePicker.toggle()
                    } label: {
                        Image(systemName: "captions.bubble")
                            .font(.callout)
                    }
                }

                Spacer()

                // Audio tracks
                if !playback.availableAudioTracks.isEmpty {
                    Button {
                        showTrackPicker.toggle()
                    } label: {
                        Image(systemName: "waveform")
                            .font(.callout)
                    }
                }

                Spacer()

                // Record button — always enabled
                Button {
                    recording.isRecording ? recording.stopRecording() : _ = recording.startRecording()
                } label: {
                    Image(systemName: recording.isRecording ? "stop.circle.fill" : "record.circle")
                        .font(.callout)
                        .foregroundColor(recording.isRecording ? .red : .white)
                }

                Spacer()
            }
            .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 40)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.7)]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    // MARK: - Speed Picker

    private var speedPickerPopup: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 8) {
                Text("播放速度")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack(spacing: 12) {
                    ForEach(settings.availableSpeeds, id: \.self) { speed in
                        Button {
                            playback.setSpeed(speed)
                            settings.playbackSpeed = speed
                            showSpeedPicker = false
                        } label: {
                            Text("\(String(format: "%.2f", speed))x")
                                .font(.caption)
                                .fontWeight(playback.currentSpeed == speed ? .bold : .regular)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    playback.currentSpeed == speed
                                        ? Color.purple
                                        : Color.clear
                                )
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .padding(16)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .padding(.bottom, 120)
            .padding(.horizontal, 16)
        }
        .onTapGesture { showSpeedPicker = false }
    }

    // MARK: - Playlist Sheet

    private var playlistSheet: some View {
        NavigationStack {
            List {
                ForEach(Array(playback.playlist.enumerated()), id: \.offset) { index, item in
                    Button {
                        playback.currentIndex = index
                        playback.load(item: item)
                        showPlaylistSheet = false
                    } label: {
                        HStack {
                            if index == playback.currentIndex {
                                Image(systemName: "play.fill")
                                    .foregroundColor(.purple)
                            } else {
                                Text("\(index + 1)")
                                    .foregroundColor(.secondary)
                                    .frame(width: 24)
                            }

                            VStack(alignment: .leading) {
                                Text(item.title)
                                    .fontWeight(index == playback.currentIndex ? .bold : .regular)
                                Text(item.streamProtocol.rawValue)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("播放列表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { showPlaylistSheet = false }
                }
            }
        }
    }

    // MARK: - JS Script Sheet

    private var jsScriptSheet: some View {
        NavigationStack {
            VStack {
                ScrollView {
                    Text(jsEngine.consoleOutput.isEmpty ? "JS 控制台就绪\n输入脚本并点击执行" : jsEngine.consoleOutput)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .background(Color.black.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding()

                HStack {
                    TextField("输入 JavaScript 代码...", text: $jsInputText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.caption, design: .monospaced))
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    Button("执行") {
                        jsEngine.executeRaw(jsInputText)
                        jsInputText = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle("JS 脚本引擎")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { showJSSheet = false }
                }
            }
        }
    }

    @State private var jsInputText: String = ""

    // MARK: - Gesture Handling

    private func handleDragChanged(_ value: DragGesture.Value, size: CGSize) {
        let startX = value.startLocation.x
        let startY = value.startLocation.y
        let translation = value.translation

        if !dragActive {
            // Determine drag type based on start position
            if abs(translation.width) > abs(translation.height) {
                dragType = .seek
            } else if startX < size.width * 0.3 {
                dragType = .brightness
            } else if startX > size.width * 0.7 {
                dragType = .volume
            } else {
                dragType = .seek
            }
            dragActive = true

            switch dragType {
            case .volume:
                volumeBeforeDrag = AVAudioSession.sharedInstance().outputVolume
            case .brightness:
                brightnessBeforeDrag = UIScreen.main.brightness
            default: break
            }
        }

        switch dragType {
        case .seek:
            let seekSeconds = Double(translation.width / size.width) * playback.duration * 0.3
            playback.seek(to: max(0, min(playback.duration, playback.currentTime + seekSeconds)))

        case .volume:
            let delta = Float(-translation.height / size.height) * 2.0
            let mpVolumeView = MPVolumeView()
            if let slider = mpVolumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
                slider.value = min(1, max(0, volumeBeforeDrag + delta))
            }

        case .brightness:
            let delta = -translation.height / size.height * 2.0
            UIScreen.main.brightness = min(1, max(0, brightnessBeforeDrag + delta))

        case .none: break
        }
    }

    private func handleDragEnded(_ value: DragGesture.Value, size: CGSize) {
        dragActive = false
        dragType = .none
    }

    // MARK: - Actions

    private func startPictureInPicture() {
        playback.startPictureInPicture()
    }

    private func openMultiWindow() {
        // iOS multiple window support via UIApplication requestSceneSessionActivation
        // Permanently unlocked
        let activity = NSUserActivity(activityType: "com.streamgo.player")
        activity.title = "新播放窗口"
        UIApplication.shared.requestSceneSessionActivation(
            nil,
            userActivity: activity,
            options: nil
        )
    }

    private func cycleDecoder() {
        switch settings.preferredDecoder {
        case .auto:     settings.preferredDecoder = .hardware
        case .hardware: settings.preferredDecoder = .software
        case .software: settings.preferredDecoder = .auto
        }
    }

    // MARK: - Helpers

    private func resetControlsTimer() {
        controlsAutoHideTask?.cancel()
        showControls = true
        controlsAutoHideTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                showControls = false
            }
        }
    }

    private func formatTime(_ t: TimeInterval) -> String {
        guard t.isFinite else { return "0:00" }
        let h = Int(t) / 3600
        let m = (Int(t) % 3600) / 60
        let s = Int(t) % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }
}

// MARK: - Video Rendering View (UIViewRepresentable)

struct StreamVideoView: UIViewRepresentable {
    @StateObject private var playback = PlaybackService.shared

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        if let layer = playback.makePlayerLayer(frame: view.bounds) as? AVPlayerLayer {
            view.layer.addSublayer(layer)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let sublayer = uiView.layer.sublayers?.first as? AVPlayerLayer {
            sublayer.frame = uiView.bounds
        }
    }
}
