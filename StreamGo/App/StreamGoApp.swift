import SwiftUI
import AVFoundation
import MediaPlayer
import BackgroundTasks

/// StreamGo — 本地全能流媒体播放器
/// All premium features permanently unlocked for TrollStore deployment.

@main
struct StreamGoApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var settings = PlaybackSettings.shared

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(settings)
                .onOpenURL { url in
                    // Handle custom URL scheme: streamgo://play?url=...
                    handleIncomingURL(url)
                }
        }
    }

    private func handleIncomingURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        if url.host == "play",
           let streamURLString = components.queryItems?.first(where: { $0.name == "url" })?.value,
           let streamURL = URL(string: streamURLString) {
            PlaybackService.shared.load(url: streamURL)
        }
    }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        configureAudioSession()
        configureRemoteCommands()
        registerBackgroundTasks()
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Background playback is permanently enabled
        // Keep audio session active
        let session = AVAudioSession.sharedInstance()
        if PlaybackService.shared.isPlaying {
            do {
                try session.setActive(true)
            } catch {
                print("[StreamGo] Failed to keep audio session active: \(error)")
            }
        }
    }

    func applicationWillTerminate(_ application: UIApplication) {
        PlaybackSettings.shared.save()
        PlaybackService.shared.pause()
    }

    // MARK: - Audio

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playback,
                mode: .moviePlayback,
                options: [.allowAirPlay, .allowBluetooth, .allowBluetoothA2DP]
            )
            try session.setActive(true)
        } catch {
            print("[StreamGo] Audio session error: \(error)")
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true
        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [15]
    }

    // MARK: - Background Tasks

    private func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.streamgo.backgroundRecording",
            using: nil
        ) { task in
            self.handleBackgroundRecording(task: task as! BGProcessingTask)
        }

        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.streamgo.backgroundRefresh",
            using: nil
        ) { task in
            self.handleBackgroundRefresh(task: task as! BGAppRefreshTask)
        }
    }

    private func handleBackgroundRecording(task: BGProcessingTask) {
        task.expirationHandler = {
            RecordingService.shared.stopRecording()
        }
        // Recording continues via the RecordingService
        // Background task keeps the app alive for the duration
    }

    private func handleBackgroundRefresh(task: BGAppRefreshTask) {
        task.expirationHandler = { task.setTaskCompleted(success: false) }
        // Periodic refresh — sync files, update metadata
        FileTransferService.shared.refreshLocalFiles()
        task.setTaskCompleted(success: true)
    }

    // MARK: - Multi-Window Support (Unlocked)

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(
            name: "Player Window",
            sessionRole: connectingSceneSession.role
        )
        config.delegateClass = SceneDelegate.self
        return config
    }
}

// MARK: - Scene Delegate

final class SceneDelegate: UIResponder, UIWindowSceneDelegate, ObservableObject {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)

        let rootView = MainTabView()
            .environmentObject(PlaybackSettings.shared)

        window.rootViewController = UIHostingController(rootView: rootView)
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Scene disconnected — cleanup if needed
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Ensure audio session is active
        try? AVAudioSession.sharedInstance().setActive(true)
    }
}

// MARK: - Background Task Scheduling Helper

extension AppDelegate {
    static func scheduleBackgroundRecording() {
        let request = BGProcessingTaskRequest(identifier: "com.streamgo.backgroundRecording")
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("[StreamGo] Failed to schedule background recording: \(error)")
        }
    }

    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.streamgo.backgroundRefresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("[StreamGo] Failed to schedule background refresh: \(error)")
        }
    }
}
