import AVFoundation
import Foundation

/// Handles recording of streaming content while playback continues.
/// Background recording is permanently enabled (no IAP lock).
final class RecordingService: NSObject, ObservableObject {

    static let shared = RecordingService()

    @Published var isRecording: Bool = false
    @Published var recordedDuration: TimeInterval = 0
    @Published var outputFileURL: URL?

    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var startTime: CMTime = .zero
    private var displayLink: CADisplayLink?
    private var sampleBuffer: CMSampleBuffer?

    private let recordingQueue = DispatchQueue(label: "com.streamgo.recording", qos: .userInitiated)
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    // ── Feature permanently unlocked ──
    var isFeatureAvailable: Bool { true }

    private override init() {
        super.init()
    }

    // MARK: - Start Recording

    func startRecording(from sourceURL: URL? = nil) -> Bool {
        guard !isRecording else { return false }

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let recordingsDir = documents.appendingPathComponent("StreamGo_Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: recordingsDir, withIntermediateDirectories: true)

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyyMMdd_HHmmss"
        let filename = "StreamGo_\(dateFormatter.string(from: Date())).mp4"
        let outputURL = recordingsDir.appendingPathComponent(filename)
        outputFileURL = outputURL

        // Remove existing file
        try? FileManager.default.removeItem(at: outputURL)

        do {
            assetWriter = try AVAssetWriter(url: outputURL, fileType: .mp4)
        } catch {
            print("[StreamGo] AssetWriter init failed: \(error)")
            return false
        }

        // Video settings
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 1920,
            AVVideoHeightKey: 1080,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 4_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput?.expectsMediaDataInRealTime = true

        // Audio settings
        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128_000
        ]
        audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioInput?.expectsMediaDataInRealTime = true

        if let videoInput = videoInput, assetWriter?.canAdd(videoInput) == true {
            assetWriter?.add(videoInput)
        }
        if let audioInput = audioInput, assetWriter?.canAdd(audioInput) == true {
            assetWriter?.add(audioInput)
        }

        // Begin background task to keep recording alive
        backgroundTaskID = UIApplication.shared.beginBackgroundTask {
            self.finalizeRecording()
        }

        isRecording = true
        recordedDuration = 0
        startTime = .invalid

        return true
    }

    // MARK: - Append Sample Buffer

    func appendVideoSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording, let videoInput = videoInput, videoInput.isReadyForMoreMediaData else { return }
        guard let writer = assetWriter else { return }

        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        if writer.status == .unknown {
            writer.startWriting()
            writer.startSession(atSourceTime: timestamp)
            startTime = timestamp
        }

        if writer.status == .failed {
            print("[StreamGo] Writer failed: \(writer.error?.localizedDescription ?? "unknown")")
            stopRecording()
            return
        }

        videoInput.append(sampleBuffer)
        recordedDuration = (timestamp - startTime).seconds
    }

    func appendAudioSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording, let audioInput = audioInput, audioInput.isReadyForMoreMediaData else { return }
        guard let writer = assetWriter, writer.status == .writing else { return }
        audioInput.append(sampleBuffer)
    }

    // MARK: - Stop Recording

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        finalizeRecording()
    }

    private func finalizeRecording() {
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()

        assetWriter?.finishWriting { [weak self] in
            DispatchQueue.main.async {
                let url = self?.outputFileURL
                print("[StreamGo] Recording saved: \(url?.path ?? "nil")")
                self?.assetWriter = nil
                self?.videoInput = nil
                self?.audioInput = nil

                // End background task
                if let taskID = self?.backgroundTaskID, taskID != .invalid {
                    UIApplication.shared.endBackgroundTask(taskID)
                    self?.backgroundTaskID = .invalid
                }

                // Save to Photos if complete
                if let url = url {
                    UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
                }
            }
        }
    }
}
