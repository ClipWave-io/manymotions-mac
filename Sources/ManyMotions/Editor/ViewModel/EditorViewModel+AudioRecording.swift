import AppKit

/// Microphone recording onto the timeline: records from the playhead and lands as one audio clip there.
extension EditorViewModel {

    var isRecordingAudio: Bool { audioRecording != nil }

    func toggleAudioRecording() {
        if isRecordingAudio {
            stopAudioRecording()
        } else {
            startAudioRecording()
        }
    }

    func startAudioRecording() {
        guard audioRecording == nil, !audioRecordingStarting else { return }
        audioRecordingStarting = true
        let startFrame = currentFrame
        Task { [weak self] in
            guard let self else { return }
            defer { self.audioRecordingStarting = false }
            switch MicrophonePermission.current {
            case .granted:
                break
            case .undetermined:
                guard await MicrophonePermission.request() else {
                    self.reportRecordingProblem(L10n.string("Microphone access is off. Turn it on in System Settings › Privacy & Security › Microphone."))
                    return
                }
            case .denied:
                self.reportRecordingProblem(L10n.string("Microphone access is off. Turn it on in System Settings › Privacy & Security › Microphone."))
                return
            }
            do {
                try await self.microphoneRecorder.start()
            } catch {
                Log.editor.error("audio recording failed to start: \(Log.detail(error))")
                self.reportRecordingProblem(L10n.string("Recording couldn't start: \(error.localizedDescription)"))
                return
            }
            self.audioRecording = AudioRecordingSession(startFrame: startFrame, startedAt: Date())
            self.seekToFrame(startFrame)
            self.play()
        }
    }

    func stopAudioRecording() {
        guard let session = audioRecording else { return }
        audioRecording = nil
        pause()
        Task { [weak self] in
            guard let self else { return }
            do {
                let take = try await self.microphoneRecorder.stop()
                try await self.placeRecordedTake(take, at: session.startFrame, recordedAt: session.startedAt)
            } catch {
                Log.editor.error("audio recording failed to land: \(Log.detail(error))")
                self.reportRecordingProblem(L10n.string("The recording couldn't be added: \(error.localizedDescription)"))
            }
        }
    }

    func cancelAudioRecording() {
        guard audioRecording != nil else { return }
        audioRecording = nil
        pause()
        Task { await microphoneRecorder.cancel() }
    }

    private func reportRecordingProblem(_ message: String) {
        mediaPanelToast = MediaPanelToast(message: message)
        NSSound.beep()
    }

    func audioRecordingLevel() async -> Float {
        await microphoneRecorder.level()
    }

    /// Imports the take into the project's media and places it on a free audio track at the start frame.
    func placeRecordedTake(_ take: MicrophoneRecorder.Take, at startFrame: Int, recordedAt: Date) async throws {
        let durationFrames = max(1, secondsToFrame(seconds: take.durationSeconds, fps: timeline.fps))
        let stamp = recordedAt.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute().second())
        let name = "Recording \(stamp.replacingOccurrences(of: ":", with: "."))"
        let destination = try await commitStagedProjectMedia(take.url, filename: "\(name).m4a")
        guard let asset = addMediaAsset(from: destination) else { return }
        asset.duration = take.durationSeconds
        asset.hasAudio = true
        var placed: [String] = []
        undo.perform("Record Audio") {
            withTimelineSwap(actionName: "Record Audio") {
                let trackIndex = resolveOrCreateAudioTrack(startFrame: startFrame, duration: durationFrames)
                placed = placeClip(
                    asset: asset,
                    trackIndex: trackIndex,
                    startFrame: startFrame,
                    durationFrames: durationFrames,
                    addLinkedAudio: false
                )
            }
        }
        selectedClipIds = Set(placed)
    }
}

struct AudioRecordingSession: Equatable {
    let startFrame: Int
    let startedAt: Date
}
