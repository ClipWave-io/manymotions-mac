import AVFoundation

/// Records the default input to an AAC file. Core Audio setup and control stay off the main actor.
actor MicrophoneRecorder {
    enum RecorderError: LocalizedError {
        case couldNotStart
        case notRecording

        var errorDescription: String? {
            switch self {
            case .couldNotStart: "The microphone could not start recording."
            case .notRecording: "No recording is in progress."
            }
        }
    }

    struct Take: Sendable {
        let url: URL
        let durationSeconds: Double
    }

    private var recorder: AVAudioRecorder?

    private static var settings: [String: Any] {
        [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 192_000,
        ]
    }

    func start() throws {
        guard recorder == nil else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recording-\(UUID().uuidString).m4a")
        let recorder = try AVAudioRecorder(url: url, settings: Self.settings)
        recorder.isMeteringEnabled = true
        guard recorder.prepareToRecord(), recorder.record() else {
            try? FileManager.default.removeItem(at: url)
            throw RecorderError.couldNotStart
        }
        self.recorder = recorder
    }

    /// Normalized 0…1 input level for the meter.
    func level() -> Float {
        guard let recorder, recorder.isRecording else { return 0 }
        recorder.updateMeters()
        let decibels = recorder.averagePower(forChannel: 0)
        return max(0, min(1, (decibels + 60) / 60))
    }

    func stop() throws -> Take {
        guard let recorder else { throw RecorderError.notRecording }
        let duration = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        return Take(url: recorder.url, durationSeconds: duration)
    }

    func cancel() {
        guard let recorder else { return }
        recorder.stop()
        recorder.deleteRecording()
        self.recorder = nil
    }
}

enum MicrophonePermission {
    case granted, denied, undetermined

    static var current: MicrophonePermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .granted
        case .notDetermined: .undetermined
        default: .denied
        }
    }

    static func request() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }
}
