import Accelerate
import AVFoundation
import Foundation
import os
import Speech

// MARK: - Supporting Types

/// Combined microphone and speech recognition authorization status.
struct AudioPermissionStatus: Sendable {
    let microphoneGranted: Bool
    let speechRecognitionGranted: Bool

    var isFullyAuthorized: Bool {
        microphoneGranted && speechRecognitionGranted
    }
}

/// Errors thrown by `AudioPipelineActor` during session setup or capture.
enum AudioPipelineError: Error, LocalizedError, Sendable {
    case permissionsDenied
    case invalidInputFormat
    case recognizerUnavailable
    case alreadyRunning
    case notRunning
    case audioSessionFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionsDenied:
            return "Microphone and Speech Recognition permissions are required for practice."
        case .invalidInputFormat:
            return "Audio input hardware reported an invalid sample rate or channel count."
        case .recognizerUnavailable:
            return "On-device speech recognition is currently unavailable."
        case .alreadyRunning:
            return "An audio recording session is already active."
        case .notRunning:
            return "No active audio recording session."
        case .audioSessionFailed(let reason):
            return "Audio session error: \(reason)"
        }
    }
}

/// Configuration passed into `AudioPipelineActor.startSession(configuration:)`.
struct AudioSessionConfiguration: Sendable {
    let sessionID: UUID
    let activeMetrics: [MetricType]
    let customFillerWords: [String]
    let recordAudio: Bool
    let localeIdentifier: String

    init(
        sessionID: UUID = UUID(),
        activeMetrics: [MetricType] = MetricType.allCases,
        customFillerWords: [String] = [],
        recordAudio: Bool = true,
        localeIdentifier: String = "en-US"
    ) {
        self.sessionID = sessionID
        self.activeMetrics = activeMetrics
        self.customFillerWords = customFillerWords
        self.recordAudio = recordAudio
        self.localeIdentifier = localeIdentifier
    }
}

// MARK: - Internal Sendable Transfer Types

private struct AudioFramePacket: Sendable {
    let samples: [Float]
    let sampleRate: Double
    let rmsDB: Float
    let frameDuration: TimeInterval
}

private struct RawTranscriptSegment: Sendable {
    let substring: String
    let timestamp: TimeInterval
    let duration: TimeInterval
    let confidence: Float
    let alternativeSubstrings: [String]
}

private struct RecognitionUpdate: Sendable {
    let chunkIndex: Int
    let segments: [RawTranscriptSegment]
    let formattedString: String
    let isFinal: Bool
    let errorDescription: String?
}

private struct UncheckedBufferBox: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
}

private struct UncheckedRequestBox: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
}

// MARK: - Lock-Guarded Real-Time Audio Tap Bridge

/// Bridges the real-time `AVAudioEngine` render thread to `SFSpeechRecognizer`,
/// a serial `AVAudioFile` writer queue, and `AudioPipelineActor` without data races.
private final class AudioTapBridge: @unchecked Sendable {
    private struct State: Sendable {
        var isActive: Bool = false
        var recognitionRequestBox: UncheckedRequestBox?
        var frameContinuation: AsyncStream<AudioFramePacket>.Continuation?
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())
    private let fileWriterQueue = DispatchQueue(label: "com.speechcoach.audio.filewriter", qos: .utility)
    private var audioFile: AVAudioFile?

    func configure(
        audioFile: AVAudioFile?,
        recognitionRequest: SFSpeechAudioBufferRecognitionRequest?,
        frameContinuation: AsyncStream<AudioFramePacket>.Continuation
    ) {
        let box = recognitionRequest.map { UncheckedRequestBox(request: $0) }
        fileWriterQueue.sync {
            self.audioFile = audioFile
        }
        lock.withLock { state in
            state.isActive = true
            state.recognitionRequestBox = box
            state.frameContinuation = frameContinuation
        }
    }

    func swapRecognitionRequest(_ newRequest: SFSpeechAudioBufferRecognitionRequest?) {
        let box = newRequest.map { UncheckedRequestBox(request: $0) }
        lock.withLock { state in
            state.recognitionRequestBox = box
        }
    }

    /// Processes a single render-thread `AVAudioPCMBuffer`.
    /// Never performs disk I/O directly on the audio render thread.
    func handleTapBuffer(_ buffer: AVAudioPCMBuffer) {
        let (isActive, requestBox, continuation) = lock.withLock { state in
            (state.isActive, state.recognitionRequestBox, state.frameContinuation)
        }
        guard isActive, buffer.frameLength > 0 else { return }

        // 1. Feed live speech recognition request.
        requestBox?.request.append(buffer)

        // 2. Copy PCM buffer and dispatch `.m4a` write onto the serial writer queue.
        if let bufferCopy = Self.copyPCMBuffer(buffer) {
            let box = UncheckedBufferBox(buffer: bufferCopy)
            fileWriterQueue.async { [weak self] in
                guard let self, let file = self.audioFile else { return }
                try? file.write(from: box.buffer)
            }
        }

        // 3. Extract channel-0 samples & RMS energy for DSP / UI telemetry.
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frameCount = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData, count: frameCount))

        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(frameCount))
        let rmsDB = 20.0 * log10f(max(rms, 1e-7))
        let sampleRate = buffer.format.sampleRate
        let duration = sampleRate > 0 ? Double(frameCount) / sampleRate : 0

        continuation?.yield(
            AudioFramePacket(
                samples: samples,
                sampleRate: sampleRate,
                rmsDB: rmsDB,
                frameDuration: duration
            )
        )
    }

    func closeFileAndStop() {
        let continuation = lock.withLock { state -> AsyncStream<AudioFramePacket>.Continuation? in
            state.isActive = false
            state.recognitionRequestBox = nil
            let cont = state.frameContinuation
            state.frameContinuation = nil
            return cont
        }
        continuation?.finish()

        // Drain pending disk writes before returning so the `.m4a` file is complete for playback.
        fileWriterQueue.sync {
            self.audioFile = nil
        }
    }

    private static func copyPCMBuffer(_ source: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: source.format, frameCapacity: source.frameLength) else {
            return nil
        }
        copy.frameLength = source.frameLength

        let channelCount = Int(source.format.channelCount)
        let frameLength = Int(source.frameLength)
        guard let srcData = source.floatChannelData, let dstData = copy.floatChannelData else {
            return nil
        }

        let byteCount = frameLength * MemoryLayout<Float>.size
        for channel in 0..<channelCount {
            memcpy(dstData[channel], srcData[channel], byteCount)
        }
        return copy
    }
}

// MARK: - AudioPipelineActor

/// Strict Swift 6 actor managing `AVAudioEngine`, adaptive noise-floor calibration,
/// 55-second seamless `SFSpeechRecognizer` chunking, pitch tracking, and 12 Hz HUD telemetry.
actor AudioPipelineActor {
    private var isRunning = false
    private var isInterrupted = false
    private var configuration = AudioSessionConfiguration()

    private var audioEngine: AVAudioEngine?
    private let tapBridge = AudioTapBridge()
    private var frameStreamTask: Task<Void, Never>?
    private var metricsContinuation: AsyncStream<LiveAudioMetrics>.Continuation?

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var interruptionObserver: (any NSObjectProtocol)?

    // Session timing & calibration
    private var elapsedSeconds: TimeInterval = 0
    private var activeSpeakingSeconds: TimeInterval = 0
    private var isCalibrating = true
    private var calibrationSamplesDB: [Float] = []
    private var silenceThresholdDB: Float = -45.0
    private var lastMetricsEmitTime: TimeInterval = -1

    // Pause tracking
    private var inSilence = false
    private var currentSilenceStart: TimeInterval = 0
    private var currentSilenceDuration: TimeInterval = 0
    private var pauseEvents: [PauseEvent] = []
    private var powerPauseCount = 0
    private var hesitationFreezeCount = 0

    // Pitch & waveform tracking
    private let pitchAnalyzer = PitchAnalyzer()
    private var pitchTracker = PitchTracker()
    private var pitchSampleAccumulator: [Float] = []
    private var currentPitchHz: Double?
    private var latestWaveform: [Float] = Array(repeating: 0, count: 24)

    // 55s STT chunking & transcript state
    private var chunkIndex = 0
    private var chunkStartOffset: TimeInterval = 0
    private var finalizedWords: [TimedWord] = []
    private var currentChunkWords: [TimedWord] = []
    private var currentFormattedChunkText = ""
    private var finalizedTranscriptPrefix = ""
    private var liveFillerCount = 0
    private var peakRollingWPM: Double = 0
    private var recordingFilename: String?
    private var finalResultContinuation: CheckedContinuation<Void, Never>?
    private var hasReceivedFinalForCurrentChunk = false

    private let fillerDetector = FillerDetector()

    // MARK: - Permissions

    static func requestPermissions() async -> AudioPermissionStatus {
        let micGranted = await AVAudioApplication.requestRecordPermission()
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return AudioPermissionStatus(
            microphoneGranted: micGranted,
            speechRecognitionGranted: speechStatus == .authorized
        )
    }

    // MARK: - Session Lifecycle

    func startSession(configuration: AudioSessionConfiguration = .init()) throws -> AsyncStream<LiveAudioMetrics> {
        guard !isRunning else { throw AudioPipelineError.alreadyRunning }

        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: configuration.localeIdentifier))
        guard let recognizer, recognizer.isAvailable else {
            throw AudioPipelineError.recognizerUnavailable
        }

        resetSessionState(with: configuration)

        // 1. Configure AVAudioSession
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker, .allowBluetoothHFP]
            )
            try session.setActive(true)
        } catch {
            throw AudioPipelineError.audioSessionFailed(error.localizedDescription)
        }

        // 2. Validate hardware input format before installing tap
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw AudioPipelineError.invalidInputFormat
        }

        // 3. Prepare compressed `.m4a` recording file
        var audioFile: AVAudioFile?
        if configuration.recordAudio {
            let url = try AudioPlaybackService.recordingURL(for: configuration.sessionID)
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: inputFormat.sampleRate,
                AVNumberOfChannelsKey: Int(inputFormat.channelCount),
                AVEncoderBitRateKey: 64_000
            ]
            audioFile = try AVAudioFile(
                forWriting: url,
                settings: settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            recordingFilename = url.lastPathComponent
        }

        // 4. Create streams for HUD telemetry and audio frames
        var capturedMetricsCont: AsyncStream<LiveAudioMetrics>.Continuation!
        let metricsStream = AsyncStream<LiveAudioMetrics>(bufferingPolicy: .bufferingNewest(8)) { cont in
            capturedMetricsCont = cont
        }
        self.metricsContinuation = capturedMetricsCont

        var capturedFrameCont: AsyncStream<AudioFramePacket>.Continuation!
        let frameStream = AsyncStream<AudioFramePacket>(bufferingPolicy: .bufferingNewest(32)) { cont in
            capturedFrameCont = cont
        }

        // 5. Start initial SFSpeechRecognizer chunk
        self.speechRecognizer = recognizer
        let initialRequest = makeRecognitionRequest(for: recognizer)
        self.recognitionRequest = initialRequest
        startRecognitionTask(recognizer: recognizer, request: initialRequest, chunkIndex: 0)

        // 6. Wire tap bridge & start AVAudioEngine
        tapBridge.configure(
            audioFile: audioFile,
            recognitionRequest: initialRequest,
            frameContinuation: capturedFrameCont
        )

        let bridge = tapBridge
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { buffer, _ in
            bridge.handleTapBuffer(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            tapBridge.closeFileAndStop()
            throw AudioPipelineError.audioSessionFailed(error.localizedDescription)
        }

        self.audioEngine = engine
        self.isRunning = true

        registerInterruptionObserver()

        frameStreamTask = Task { [weak self] in
            for await packet in frameStream {
                guard let self else { break }
                await self.processAudioFrame(packet)
            }
        }

        metricsContinuation?.yield(.initial)
        return metricsStream
    }

    func stopSession() async -> SessionAnalysisResult {
        guard isRunning else {
            return emptyResult(for: configuration)
        }

        isRunning = false

        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }

        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            audioEngine = nil
        }

        recognitionRequest?.endAudio()
        if recognitionTask != nil && !hasReceivedFinalForCurrentChunk {
            await waitForFinalRecognitionResult(timeoutNanoseconds: 400_000_000)
        }
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil

        tapBridge.closeFileAndStop()
        await frameStreamTask?.value
        frameStreamTask = nil

        // Close any trailing silence interval
        finalizeOpenSilenceIfNeeded()

        // Merge finalized chunks + active chunk
        var allWords = finalizedWords + currentChunkWords
        let acousticFillers = detectUntranscribedVoicedIslands(
            pitchSamples: pitchTracker.samples,
            words: allWords
        )
        allWords.append(contentsOf: acousticFillers)
        allWords.sort { $0.timestamp < $1.timestamp }

        // Flag speed-spike words (>165 WPM in 10s rolling windows) & low-articulation words (<0.65)
        allWords = annotateAcousticWordFlags(allWords)

        // Run local NLP filler, hedging, and inclusive language detection
        let nlpResult = fillerDetector.analyze(
            words: allWords,
            customFillerWords: configuration.customFillerWords
        )

        let clauseEndTimestamps = pauseEvents
            .filter { $0.kind == .powerPause || $0.kind == .hesitationFreeze }
            .map(\.startTime)
        let pitchSummary = pitchTracker.summarize(clauseEndTimestamps: clauseEndTimestamps)

        let result = SpeechScoringEngine.evaluate(
            sessionID: configuration.sessionID,
            audioFilename: recordingFilename,
            durationSeconds: elapsedSeconds,
            activeSpeakingSeconds: activeSpeakingSeconds,
            timedWords: nlpResult.annotatedWords,
            pauseEvents: pauseEvents,
            pitchSummary: pitchSummary,
            fillerMatches: nlpResult.fillerMatches,
            wordChoiceMatches: nlpResult.wordChoiceMatches,
            inclusiveMatches: nlpResult.inclusiveMatches,
            peakRollingWPM: peakRollingWPM,
            activeMetrics: configuration.activeMetrics
        )

        metricsContinuation?.finish()
        metricsContinuation = nil

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return result
    }

    // MARK: - Audio Frame Processing & Calibration

    private func processAudioFrame(_ packet: AudioFramePacket) {
        guard isRunning, !isInterrupted else { return }

        elapsedSeconds += packet.frameDuration

        // 1. Adaptive Noise-Floor Calibration (first 1.0s)
        if isCalibrating {
            calibrationSamplesDB.append(packet.rmsDB)
            if elapsedSeconds >= 1.0 {
                let avgAmbient = calibrationSamplesDB.reduce(0, +) / Float(max(1, calibrationSamplesDB.count))
                silenceThresholdDB = min(-35.0, max(-52.0, avgAmbient + 6.0))
                isCalibrating = false
            }
        }

        // 2. Silence vs. Active Speech Tracking
        let isSilentFrame = packet.rmsDB < silenceThresholdDB
        if !isCalibrating {
            if isSilentFrame {
                if !inSilence {
                    inSilence = true
                    currentSilenceStart = elapsedSeconds
                    currentSilenceDuration = packet.frameDuration
                } else {
                    currentSilenceDuration += packet.frameDuration
                }
            } else {
                finalizeOpenSilenceIfNeeded()
                activeSpeakingSeconds += packet.frameDuration
            }
        }

        // 3. Pitch Estimation (~2048-sample sliding buffer for 75 Hz lower bound)
        pitchSampleAccumulator.append(contentsOf: packet.samples)
        if pitchSampleAccumulator.count >= 2048 {
            let window = Array(pitchSampleAccumulator.suffix(2048))
            pitchSampleAccumulator.removeFirst(pitchSampleAccumulator.count - 1024)
            if !isSilentFrame,
               let f0 = pitchAnalyzer.estimateF0(
                   samples: window,
                   sampleRate: packet.sampleRate,
                   silenceThresholdDB: silenceThresholdDB
               ) {
                currentPitchHz = f0
                pitchTracker.append(timestamp: elapsedSeconds, f0Hz: f0)
            } else if isSilentFrame {
                currentPitchHz = nil
            }
        }

        // 4. Downsample waveform for Studio HUD
        latestWaveform = downsampleWaveform(packet.samples, targetBins: 24)

        // 5. Seamless 55-second SFSpeechRecognizer chunk rollover
        let chunkElapsed = elapsedSeconds - chunkStartOffset
        if (chunkElapsed >= 50.0 && inSilence && currentSilenceDuration >= 0.3) || chunkElapsed >= 55.0 {
            rollOverRecognitionChunk()
        }

        // 6. Publish LiveAudioMetrics at ~12 Hz (>= 80ms)
        if lastMetricsEmitTime < 0 || (elapsedSeconds - lastMetricsEmitTime) >= 0.08 {
            lastMetricsEmitTime = elapsedSeconds
            emitLiveMetrics(rmsDB: packet.rmsDB)
        }
    }

    private func finalizeOpenSilenceIfNeeded() {
        guard inSilence else { return }
        inSilence = false
        let duration = currentSilenceDuration
        currentSilenceDuration = 0

        guard duration >= 0.3 else { return }
        let kind: PauseKind
        if duration <= 1.2 {
            kind = .powerPause
            powerPauseCount += 1
        } else if duration > 2.0 {
            kind = .hesitationFreeze
            hesitationFreezeCount += 1
        } else {
            kind = .normal
        }

        pauseEvents.append(PauseEvent(startTime: currentSilenceStart, duration: duration, kind: kind))
    }

    // MARK: - 55-Second Speech Recognition Chunking

    private func makeRecognitionRequest(for recognizer: SFSpeechRecognizer) -> SFSpeechAudioBufferRecognitionRequest {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let defaultVocalizedFillers = [
            "um", "umm", "uh", "uhh", "er", "erm", "ah", "ahh", "hm", "hmm",
            "like", "you know", "I mean"
        ]
        request.contextualStrings = Array(Set(defaultVocalizedFillers + configuration.customFillerWords))
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        return request
    }

    private func startRecognitionTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        chunkIndex: Int
    ) {
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let segments: [RawTranscriptSegment] = result?.bestTranscription.segments.map { segment in
                RawTranscriptSegment(
                    substring: segment.substring,
                    timestamp: segment.timestamp,
                    duration: segment.duration,
                    confidence: segment.confidence,
                    alternativeSubstrings: segment.alternativeSubstrings
                )
            } ?? []
            let formatted = result?.bestTranscription.formattedString ?? ""
            let isFinal = result?.isFinal ?? false
            let errorDesc = error?.localizedDescription

            Task { [weak self] in
                await self?.handleRecognitionUpdate(
                    RecognitionUpdate(
                        chunkIndex: chunkIndex,
                        segments: segments,
                        formattedString: formatted,
                        isFinal: isFinal,
                        errorDescription: errorDesc
                    )
                )
            }
        }
    }

    private static let vocalizedFillerAlternatives: Set<String> = [
        "um", "umm", "uh", "uhh", "er", "erm", "ah", "ahh", "hm", "hmm"
    ]

    private func handleRecognitionUpdate(_ update: RecognitionUpdate) {
        guard update.chunkIndex == chunkIndex else { return }

        if !update.segments.isEmpty {
            currentChunkWords = update.segments.map { segment in
                let normalized = TimedWord.normalize(segment.substring)
                let hasVocalizedAlt = segment.alternativeSubstrings.contains {
                    Self.vocalizedFillerAlternatives.contains(TimedWord.normalize($0))
                }
                let isShortAmbiguous = normalized.count <= 2 && hasVocalizedAlt
                let isFillerAlt = !Self.vocalizedFillerAlternatives.contains(normalized)
                    && hasVocalizedAlt
                    && (segment.confidence < 0.75 || isShortAmbiguous)

                return TimedWord(
                    text: segment.substring,
                    timestamp: chunkStartOffset + segment.timestamp,
                    duration: segment.duration,
                    confidence: segment.confidence,
                    flags: isFillerAlt ? [.filler] : []
                )
            }
            currentFormattedChunkText = update.formattedString

            let allWords = finalizedWords + currentChunkWords
            liveFillerCount = fillerDetector.analyze(
                words: allWords,
                customFillerWords: configuration.customFillerWords
            ).fillerMatches.count
        }

        if update.isFinal || update.errorDescription != nil {
            hasReceivedFinalForCurrentChunk = true
            resumeFinalResultWaitIfNeeded()
        }
    }

    private func waitForFinalRecognitionResult(timeoutNanoseconds: UInt64) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if hasReceivedFinalForCurrentChunk {
                continuation.resume()
                return
            }
            finalResultContinuation = continuation
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                await self?.resumeFinalResultWaitIfNeeded()
            }
        }
    }

    private func resumeFinalResultWaitIfNeeded() {
        guard let continuation = finalResultContinuation else { return }
        finalResultContinuation = nil
        continuation.resume()
    }

    private func rollOverRecognitionChunk() {
        guard let recognizer = speechRecognizer else { return }

        // Freeze current chunk words and transcript prefix
        finalizedWords.append(contentsOf: currentChunkWords)
        currentChunkWords.removeAll()
        if !currentFormattedChunkText.isEmpty {
            finalizedTranscriptPrefix = finalizedTranscriptPrefix.isEmpty
                ? currentFormattedChunkText
                : "\(finalizedTranscriptPrefix) \(currentFormattedChunkText)"
            currentFormattedChunkText = ""
        }

        // End old recognition request/task
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil

        // Advance chunk offset and start new request
        chunkIndex += 1
        chunkStartOffset = elapsedSeconds
        hasReceivedFinalForCurrentChunk = false
        resumeFinalResultWaitIfNeeded()

        let nextRequest = makeRecognitionRequest(for: recognizer)
        recognitionRequest = nextRequest
        tapBridge.swapRecognitionRequest(nextRequest)
        startRecognitionTask(recognizer: recognizer, request: nextRequest, chunkIndex: chunkIndex)
    }

    // MARK: - Telemetry & Interruption Handling

    private func emitLiveMetrics(rmsDB: Float) {
        let allWords = finalizedWords + currentChunkWords
        let rollingWPM = computeRollingWPM(words: allWords, currentTime: elapsedSeconds, windowSeconds: 10.0)
        if rollingWPM > peakRollingWPM {
            peakRollingWPM = rollingWPM
        }

        let effectiveSpeaking = max(activeSpeakingSeconds, allWords.isEmpty ? 0 : 1.0)
        let overallWPM = effectiveSpeaking > 0
            ? (Double(allWords.count) / effectiveSpeaking) * 60.0
            : 0.0

        let paceState: PaceState
        if isCalibrating {
            paceState = .calibrating
        } else if inSilence && currentSilenceDuration >= 0.4 {
            paceState = .silent
        } else if rollingWPM > 165 {
            paceState = .spike
        } else if rollingWPM > 150 {
            paceState = .fast
        } else if rollingWPM >= 120 {
            paceState = .optimal
        } else if allWords.isEmpty {
            paceState = .silent
        } else {
            paceState = .slow
        }

        let normalizedLevel = min(1.0, max(0.0, (rmsDB + 60.0) / 50.0))
        let transcriptText: String
        if finalizedTranscriptPrefix.isEmpty {
            transcriptText = currentFormattedChunkText
        } else if currentFormattedChunkText.isEmpty {
            transcriptText = finalizedTranscriptPrefix
        } else {
            transcriptText = "\(finalizedTranscriptPrefix) \(currentFormattedChunkText)"
        }

        metricsContinuation?.yield(
            LiveAudioMetrics(
                elapsedSeconds: elapsedSeconds,
                activeSpeakingSeconds: activeSpeakingSeconds,
                rmsDB: rmsDB,
                normalizedLevel: normalizedLevel,
                waveformSamples: latestWaveform,
                currentPitchHz: currentPitchHz,
                rollingWPM: rollingWPM,
                overallWPM: overallWPM,
                paceState: paceState,
                fillerCount: liveFillerCount,
                powerPauseCount: powerPauseCount,
                hesitationFreezeCount: hesitationFreezeCount,
                isCalibrating: isCalibrating,
                silenceThresholdDB: silenceThresholdDB,
                liveTranscript: transcriptText,
                isInterrupted: isInterrupted
            )
        )
    }

    private func registerInterruptionObserver() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { [weak self] in
                await self?.handleInterruption(typeRawValue: typeRaw)
            }
        }
    }

    private func handleInterruption(typeRawValue: UInt?) {
        guard let typeRawValue,
              let type = AVAudioSession.InterruptionType(rawValue: typeRawValue) else { return }

        switch type {
        case .began:
            isInterrupted = true
            audioEngine?.pause()
            emitLiveMetrics(rmsDB: -60)
        case .ended:
            isInterrupted = false
            if isRunning {
                try? AVAudioSession.sharedInstance().setActive(true)
                try? audioEngine?.start()
            }
        @unknown default:
            break
        }
    }

    // MARK: - Helpers

    private func computeRollingWPM(words: [TimedWord], currentTime: TimeInterval, windowSeconds: TimeInterval) -> Double {
        guard !words.isEmpty, currentTime > 0 else { return 0 }
        let windowStart = max(0, currentTime - windowSeconds)
        let effectiveWindow = min(windowSeconds, currentTime)
        guard effectiveWindow >= 1.5 else { return 0 }

        let countInWindow = words.filter { $0.timestamp >= windowStart }.count
        return (Double(countInWindow) / effectiveWindow) * 60.0
    }

    private func annotateAcousticWordFlags(_ words: [TimedWord]) -> [TimedWord] {
        var result = words
        for idx in result.indices {
            if result[idx].confidence > 0 && result[idx].confidence < 0.65 && !result[idx].flags.contains(.lowArticulation) {
                result[idx].flags.append(.lowArticulation)
            }
            let t = result[idx].timestamp
            let localStart = max(0, t - 5.0)
            let localEnd = t + 5.0
            let span = localEnd - localStart
            if span >= 3.0 {
                let localCount = result.filter { $0.timestamp >= localStart && $0.timestamp <= localEnd }.count
                let localWPM = (Double(localCount) / span) * 60.0
                if localWPM > 165.0 && !result[idx].flags.contains(.speedSpike) {
                    result[idx].flags.append(.speedSpike)
                }
            }
        }
        return result
    }

    private func downsampleWaveform(_ samples: [Float], targetBins: Int) -> [Float] {
        guard !samples.isEmpty, targetBins > 0 else {
            return Array(repeating: 0, count: max(1, targetBins))
        }
        let step = max(1, samples.count / targetBins)
        var bins: [Float] = []
        bins.reserveCapacity(targetBins)

        for i in 0..<targetBins {
            let start = min(i * step, samples.count - 1)
            let end = min(start + step, samples.count)
            var peak: Float = 0
            for j in start..<end {
                let magnitude = abs(samples[j])
                if magnitude > peak { peak = magnitude }
            }
            bins.append(min(1.0, peak * 4.0))
        }
        return bins
    }

    /// Detects untranscribed steady-pitch voiced islands (180ms-900ms) that correspond to vocalized "um/uh" fillers
    /// stripped by on-device `SFSpeechRecognizer`.
    private func detectUntranscribedVoicedIslands(
        pitchSamples: [PitchTracker.Sample],
        words: [TimedWord]
    ) -> [TimedWord] {
        guard pitchSamples.count >= 3 else { return [] }

        var clusters: [[PitchTracker.Sample]] = []
        var currentCluster: [PitchTracker.Sample] = [pitchSamples[0]]

        for sample in pitchSamples.dropFirst() {
            if let last = currentCluster.last, (sample.timestamp - last.timestamp) <= 0.12 {
                currentCluster.append(sample)
            } else {
                clusters.append(currentCluster)
                currentCluster = [sample]
            }
        }
        clusters.append(currentCluster)

        var syntheticFillers: [TimedWord] = []
        for cluster in clusters {
            guard cluster.count >= 3,
                  let first = cluster.first,
                  let last = cluster.last else { continue }

            let duration = last.timestamp - first.timestamp
            guard (0.18...0.90).contains(duration) else { continue }

            let freqs = cluster.map(\.f0Hz).sorted()
            let medianF0 = freqs[freqs.count / 2]
            guard medianF0 > 0 else { continue }

            let semitones = cluster.map { 12.0 * log2($0.f0Hz / medianF0) }
            let meanST = semitones.reduce(0, +) / Double(semitones.count)
            let variance = semitones.reduce(0.0) { $0 + pow($1 - meanST, 2) } / Double(semitones.count)
            let stdDev = sqrt(variance)
            guard stdDev <= 1.6 else { continue }

            let windowStart = first.timestamp - 0.12
            let windowEnd = last.timestamp + 0.12
            let overlapsTranscribedWord = words.contains { word in
                let wordStart = word.timestamp
                let wordEnd = word.timestamp + max(word.duration, 0.15)
                return wordEnd >= windowStart && wordStart <= windowEnd
            }
            guard !overlapsTranscribedWord else { continue }

            syntheticFillers.append(
                TimedWord(
                    text: "[um/uh]",
                    normalizedText: "um/uh",
                    timestamp: first.timestamp,
                    duration: duration,
                    confidence: 1.0,
                    flags: [.filler]
                )
            )
        }

        return syntheticFillers
    }

    private func resetSessionState(with config: AudioSessionConfiguration) {
        configuration = config
        isInterrupted = false
        elapsedSeconds = 0
        activeSpeakingSeconds = 0
        isCalibrating = true
        calibrationSamplesDB.removeAll(keepingCapacity: true)
        silenceThresholdDB = -45.0
        lastMetricsEmitTime = -1

        inSilence = false
        currentSilenceStart = 0
        currentSilenceDuration = 0
        pauseEvents.removeAll(keepingCapacity: true)
        powerPauseCount = 0
        hesitationFreezeCount = 0

        pitchTracker.reset()
        pitchSampleAccumulator.removeAll(keepingCapacity: true)
        currentPitchHz = nil
        latestWaveform = Array(repeating: 0, count: 24)

        chunkIndex = 0
        chunkStartOffset = 0
        finalizedWords.removeAll(keepingCapacity: true)
        currentChunkWords.removeAll(keepingCapacity: true)
        currentFormattedChunkText = ""
        finalizedTranscriptPrefix = ""
        liveFillerCount = 0
        peakRollingWPM = 0
        recordingFilename = nil
        hasReceivedFinalForCurrentChunk = false
        resumeFinalResultWaitIfNeeded()
    }

    private func emptyResult(for config: AudioSessionConfiguration) -> SessionAnalysisResult {
        SpeechScoringEngine.evaluate(
            sessionID: config.sessionID,
            audioFilename: nil,
            durationSeconds: 0,
            activeSpeakingSeconds: 0,
            timedWords: [],
            pauseEvents: [],
            pitchSummary: .empty,
            fillerMatches: [],
            wordChoiceMatches: [],
            inclusiveMatches: [],
            peakRollingWPM: 0,
            activeMetrics: config.activeMetrics
        )
    }
}
