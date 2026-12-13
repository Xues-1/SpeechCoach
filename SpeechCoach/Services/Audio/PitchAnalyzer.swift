import Accelerate
import Foundation

/// Estimates fundamental frequency ($F_0$ in Hz) on voiced frames using `Accelerate` (`vDSP`) autocorrelation.
struct PitchAnalyzer: Sendable {
    let minFrequencyHz: Double
    let maxFrequencyHz: Double
    let voicingThreshold: Float
    let minRMSDB: Float

    init(
        minFrequencyHz: Double = 75.0,
        maxFrequencyHz: Double = 400.0,
        voicingThreshold: Float = 0.35,
        minRMSDB: Float = -50.0
    ) {
        self.minFrequencyHz = minFrequencyHz
        self.maxFrequencyHz = maxFrequencyHz
        self.voicingThreshold = voicingThreshold
        self.minRMSDB = minRMSDB
    }

    /// Returns the estimated $F_0$ in Hz if the frame is voiced, or `nil` for silence/unvoiced frames.
    func estimateF0(samples: [Float], sampleRate: Double, silenceThresholdDB: Float) -> Double? {
        guard sampleRate > 0 else { return nil }

        let minLag = max(1, Int((sampleRate / maxFrequencyHz).rounded(.down)))
        let maxLag = Int((sampleRate / minFrequencyHz).rounded(.up))
        let count = samples.count
        guard maxLag > minLag, count >= maxLag * 2 else { return nil }

        // 1. Gate out silent or near-silent frames.
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(count))
        let rmsDB = 20.0 * log10f(max(rms, 1e-7))
        let effectiveGate = max(minRMSDB, silenceThresholdDB)
        guard rmsDB >= effectiveGate else { return nil }

        // 2. Remove DC offset and apply a Hann window.
        var mean: Float = 0
        vDSP_meanv(samples, 1, &mean, vDSP_Length(count))
        var negMean = -mean
        var centered = [Float](repeating: 0, count: count)
        vDSP_vsadd(samples, 1, &negMean, &centered, 1, vDSP_Length(count))

        var window = [Float](repeating: 0, count: count)
        vDSP_hann_window(&window, vDSP_Length(count), Int32(vDSP_HANN_NORM))

        var windowed = [Float](repeating: 0, count: count)
        vDSP_vmul(centered, 1, window, 1, &windowed, 1, vDSP_Length(count))

        // 3. Zero-lag energy for normalized autocorrelation.
        var zeroLagEnergy: Float = 0
        vDSP_dotpr(windowed, 1, windowed, 1, &zeroLagEnergy, vDSP_Length(count))
        guard zeroLagEnergy > 1e-9 else { return nil }

        // 4. Autocorrelation across lags corresponding to 75–400 Hz.
        var correlations = [Float](repeating: 0, count: maxLag + 2)
        var bestLag = minLag
        var bestCorrelation: Float = -1

        windowed.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            let searchUpper = min(maxLag + 1, count - 1)
            for lag in minLag...searchUpper {
                let overlapLength = vDSP_Length(count - lag)
                var dot: Float = 0
                vDSP_dotpr(base, 1, base.advanced(by: lag), 1, &dot, overlapLength)
                let normalized = dot / zeroLagEnergy
                correlations[lag] = normalized

                if lag <= maxLag && normalized > bestCorrelation {
                    bestCorrelation = normalized
                    bestLag = lag
                }
            }
        }

        guard bestCorrelation >= voicingThreshold else { return nil }

        // 5. Parabolic interpolation around `bestLag` for sub-sample frequency precision.
        var refinedLag = Double(bestLag)
        if bestLag > minLag && bestLag < maxLag {
            let left = Double(correlations[bestLag - 1])
            let center = Double(correlations[bestLag])
            let right = Double(correlations[bestLag + 1])
            let denominator = left - (2.0 * center) + right
            if abs(denominator) > 1e-7 {
                let delta = 0.5 * (left - right) / denominator
                if abs(delta) <= 1.0 {
                    refinedLag += delta
                }
            }
        }

        let f0 = sampleRate / refinedLag
        guard f0 >= minFrequencyHz && f0 <= maxFrequencyHz else { return nil }
        return f0
    }
}

/// Accumulates timestamped $F_0$ samples across a session and summarizes semitone variation & statement endings.
struct PitchTracker: Sendable {
    struct Sample: Sendable {
        let timestamp: TimeInterval
        let f0Hz: Double
    }

    private(set) var samples: [Sample] = []

    mutating func append(timestamp: TimeInterval, f0Hz: Double) {
        samples.append(Sample(timestamp: timestamp, f0Hz: f0Hz))
    }

    mutating func reset() {
        samples.removeAll(keepingCapacity: true)
    }

    /// Computes speaker-relative semitone standard deviation and final-syllable pitch slopes.
    func summarize(clauseEndTimestamps: [TimeInterval]) -> PitchSummary {
        guard !samples.isEmpty else { return .empty }

        let frequencies = samples.map(\.f0Hz).sorted()
        let count = frequencies.count
        let meanF0 = frequencies.reduce(0, +) / Double(count)
        let medianF0: Double
        if count % 2 == 0 {
            medianF0 = (frequencies[count / 2 - 1] + frequencies[count / 2]) * 0.5
        } else {
            medianF0 = frequencies[count / 2]
        }

        let fRef = medianF0 > 0 ? medianF0 : 150.0
        let semitones = samples.map { 12.0 * log2($0.f0Hz / fRef) }
        let meanST = semitones.reduce(0, +) / Double(semitones.count)
        let variance = semitones.reduce(0.0) { partial, value in
            let diff = value - meanST
            return partial + (diff * diff)
        } / Double(semitones.count)
        let semitoneStdDev = sqrt(variance)

        var uptalkCount = 0
        var downwardCount = 0
        var evaluatedEndings = 0

        for endTime in clauseEndTimestamps {
            let windowStart = endTime - 0.35
            let tail = samples.filter { $0.timestamp >= windowStart && $0.timestamp <= endTime }
            guard tail.count >= 2, let first = tail.first, let last = tail.last else { continue }

            let startST = 12.0 * log2(first.f0Hz / fRef)
            let endST = 12.0 * log2(last.f0Hz / fRef)
            let deltaST = endST - startST

            evaluatedEndings += 1
            if deltaST > 1.5 {
                uptalkCount += 1
            } else if deltaST <= 0.5 {
                downwardCount += 1
            }
        }

        let downwardRatio = evaluatedEndings > 0
            ? Double(downwardCount) / Double(evaluatedEndings)
            : 1.0

        return PitchSummary(
            meanF0Hz: meanF0,
            medianF0Hz: medianF0,
            semitoneStdDev: semitoneStdDev,
            uptalkCount: uptalkCount,
            downwardEndingRatio: downwardRatio,
            voicedFrameCount: count
        )
    }
}
