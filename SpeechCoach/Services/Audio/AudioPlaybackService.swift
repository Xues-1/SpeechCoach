import AVFoundation
import Foundation
import Observation

/// Manages local `.m4a` playback and Tap-to-Hear 3-second jump-to-moment clips for `ScorecardView`.
@MainActor
@Observable
final class AudioPlaybackService: NSObject, AVAudioPlayerDelegate {
    enum PlaybackError: Error, LocalizedError {
        case fileNotFound(URL)
        case failedToInitialize(String)

        var errorDescription: String? {
            switch self {
            case .fileNotFound(let url):
                return "Recording file not found at \(url.lastPathComponent)."
            case .failedToInitialize(let reason):
                return "Unable to play recording: \(reason)"
            }
        }
    }

    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var activeClipEndTime: TimeInterval?
    private(set) var playbackError: String?

    private var player: AVAudioPlayer?
    private var progressTask: Task<Void, Never>?
    private var clipStopTask: Task<Void, Never>?

    deinit {
        progressTask?.cancel()
        clipStopTask?.cancel()
    }

    // MARK: - Recording File Locations

    nonisolated static func recordingsDirectory() throws -> URL {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw PlaybackError.failedToInitialize("Application Support directory unavailable.")
        }
        let recordingsDir = appSupport.appendingPathComponent("Recordings", isDirectory: true)
        if !FileManager.default.fileExists(atPath: recordingsDir.path) {
            try FileManager.default.createDirectory(at: recordingsDir, withIntermediateDirectories: true)
        }
        return recordingsDir
    }

    nonisolated static func recordingURL(for sessionID: UUID) throws -> URL {
        try recordingsDirectory().appendingPathComponent("\(sessionID.uuidString).m4a")
    }

    // MARK: - Loading & Playback Controls

    func load(sessionID: UUID) throws {
        let url = try Self.recordingURL(for: sessionID)
        try load(url: url)
    }

    func load(url: URL) throws {
        stop()
        playbackError = nil

        guard FileManager.default.fileExists(atPath: url.path) else {
            let error = PlaybackError.fileNotFound(url)
            playbackError = error.localizedDescription
            throw error
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)

            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()

            player = audioPlayer
            duration = audioPlayer.duration
            currentTime = 0
        } catch {
            playbackError = error.localizedDescription
            throw PlaybackError.failedToInitialize(error.localizedDescription)
        }
    }

    func play() {
        guard let player else { return }
        clipStopTask?.cancel()
        clipStopTask = nil
        activeClipEndTime = nil

        if player.play() {
            isPlaying = true
            startProgressLoop()
        }
    }

    func pause() {
        clipStopTask?.cancel()
        clipStopTask = nil
        activeClipEndTime = nil
        progressTask?.cancel()
        progressTask = nil

        player?.pause()
        isPlaying = false
        currentTime = player?.currentTime ?? currentTime
    }

    func stop() {
        clipStopTask?.cancel()
        clipStopTask = nil
        activeClipEndTime = nil
        progressTask?.cancel()
        progressTask = nil

        player?.stop()
        player?.currentTime = 0
        isPlaying = false
        currentTime = 0
    }

    func seek(to time: TimeInterval) {
        guard let player else { return }
        let clamped = min(max(0, time), max(0, player.duration))
        player.currentTime = clamped
        currentTime = clamped
    }

    /// Seeks to `max(0, timestamp - 0.5)` and plays a focused clip (default 3.0s) so the user hears the exact moment.
    func playMoment(around timestamp: TimeInterval, clipDuration: TimeInterval = 3.0) {
        guard let player else { return }

        clipStopTask?.cancel()
        let start = max(0, timestamp - 0.5)
        let end = min(player.duration, start + clipDuration)

        player.currentTime = start
        currentTime = start
        activeClipEndTime = end

        if player.play() {
            isPlaying = true
            startProgressLoop()

            let nanoseconds = UInt64(max(0.2, end - start) * 1_000_000_000)
            clipStopTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled, let self else { return }
                self.pause()
            }
        }
    }

    // MARK: - Progress Tracking & Delegate

    private func startProgressLoop() {
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let player = self.player else { break }
                self.currentTime = player.currentTime
                if !player.isPlaying {
                    self.isPlaying = false
                    break
                }
                try? await Task.sleep(nanoseconds: 66_000_000) // ~15 Hz
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.progressTask?.cancel()
            self.progressTask = nil
            self.clipStopTask?.cancel()
            self.clipStopTask = nil
            self.activeClipEndTime = nil
            self.isPlaying = false
            self.currentTime = flag ? self.duration : (self.player?.currentTime ?? 0)
        }
    }
}
