import Foundation
import AppKit
import QuartzCore

/// Synthesizes crisp, dry, acoustic-style basketball net "swish" sounds at 44.1 kHz.
/// Avoids tonal sine waves and resonant filter sweeps (which sound electronic);
/// instead models real nylon net acoustics using broadband high-passed noise,
/// stochastic cord-snap micro-transients, and subtle early gym-room reflections.
final class SoundManager {
    static let shared = SoundManager()

    private let swishVariants: [Data]
    private var lastPlayTime: TimeInterval = 0
    private var lastVariantIndex: Int = -1

    private init() {
        self.swishVariants = [
            SoundManager.generateAcousticSwishWav(seed: 0x2468ACE1, brightness: 1.00, snapTime: 0.052),
            SoundManager.generateAcousticSwishWav(seed: 0x13579BDF, brightness: 1.08, snapTime: 0.048),
            SoundManager.generateAcousticSwishWav(seed: 0x89ABCDEF, brightness: 0.94, snapTime: 0.056),
            SoundManager.generateAcousticSwishWav(seed: 0x55AA33CC, brightness: 1.04, snapTime: 0.050)
        ]
    }

    func playSwish() {
        guard AppSettings.shared.soundEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastPlayTime > 0.055 else { return }
        lastPlayTime = now

        var idx = Int.random(in: 0..<swishVariants.count)
        if idx == lastVariantIndex {
            idx = (idx + 1) % swishVariants.count
        }
        lastVariantIndex = idx

        if let sound = NSSound(data: swishVariants[idx]) {
            sound.volume = 0.44
            sound.play()
        }
    }

    // MARK: - Static Non-Resonant Biquad Filters (Zero Synth Artifacts)

    private struct Biquad {
        let b0, b1, b2, a1, a2: Double
        var x1: Double = 0, x2: Double = 0, y1: Double = 0, y2: Double = 0

        static func highPass(sampleRate: Double, freq: Double, q: Double = 0.707) -> Biquad {
            let w0 = 2.0 * .pi * freq / sampleRate
            let cosW = cos(w0)
            let alpha = sin(w0) / (2.0 * q)
            let a0 = 1.0 + alpha
            return Biquad(
                b0: ((1.0 + cosW) * 0.5) / a0,
                b1: -(1.0 + cosW) / a0,
                b2: ((1.0 + cosW) * 0.5) / a0,
                a1: (-2.0 * cosW) / a0,
                a2: (1.0 - alpha) / a0
            )
        }

        static func lowPass(sampleRate: Double, freq: Double, q: Double = 0.707) -> Biquad {
            let w0 = 2.0 * .pi * freq / sampleRate
            let cosW = cos(w0)
            let alpha = sin(w0) / (2.0 * q)
            let a0 = 1.0 + alpha
            return Biquad(
                b0: ((1.0 - cosW) * 0.5) / a0,
                b1: (1.0 - cosW) / a0,
                b2: ((1.0 - cosW) * 0.5) / a0,
                a1: (-2.0 * cosW) / a0,
                a2: (1.0 - alpha) / a0
            )
        }

        mutating func process(_ x0: Double) -> Double {
            let y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x0
            y2 = y1; y1 = y0
            return y0
        }
    }

    // MARK: - Acoustic Foley Swish Generator

    private static func generateAcousticSwishWav(seed initialSeed: UInt32, brightness: Double, snapTime: Double) -> Data {
        let sampleRate = 44100.0
        let duration = 0.21
        let sampleCount = Int(sampleRate * duration)
        var dry = [Double](repeating: 0, count: sampleCount)

        var seed = initialSeed
        func nextUniform() -> Double {
            seed = seed &* 1664525 &+ 1013904223
            return Double(seed >> 8) / 16777216.0 // 0.0..<1.0
        }
        func nextWhite() -> Double {
            nextUniform() * 2.0 - 1.0
        }

        // 1. Pre-scatter irregular micro cord-snaps (the crisp "ch-ch-snap" of coarse nylon mesh knots)
        var microTransients = [Double](repeating: 0, count: sampleCount)
        let grainCount = 42
        for _ in 0..<grainCount {
            // Concentrate crisp cord-snaps around the main net-whip window (18ms..95ms)
            let r1 = nextUniform()
            let r2 = nextUniform()
            let centerTime = 0.015 + (r1 * 0.55 + r2 * 0.45) * 0.095
            let grainDur = 0.0005 + nextUniform() * 0.0014
            let amp = (0.35 + nextUniform() * 0.85) * exp(-abs(centerTime - snapTime) * 26.0)
            let startIdx = max(0, Int(centerTime * sampleRate))
            let len = max(8, Int(grainDur * sampleRate))
            for k in 0..<len where (startIdx + k) < sampleCount {
                let u = Double(k) / Double(len)
                // Fast attack, crisp exponential decay micro-burst
                let env = sin(.pi * min(1.0, u * 2.0)) * exp(-u * 4.5)
                microTransients[startIdx + k] += nextWhite() * env * amp
            }
        }

        // 2. Static acoustic filters (wide, natural Q = 0.65-0.75 -> zero electronic ringing!)
        // Crisp nylon high-band (2.6 kHz .. 11.5 kHz)
        var crispHP = Biquad.highPass(sampleRate: sampleRate, freq: 2600.0 * brightness, q: 0.70)
        var crispLP = Biquad.lowPass(sampleRate: sampleRate, freq: min(13500.0, 11500.0 * brightness), q: 0.70)

        // Mid cloth/cord friction body (1.1 kHz .. 4.2 kHz)
        var midHP = Biquad.highPass(sampleRate: sampleRate, freq: 1100.0 * brightness, q: 0.65)
        var midLP = Biquad.lowPass(sampleRate: sampleRate, freq: 4200.0 * brightness, q: 0.65)

        // Subtle dry air puff (240 Hz .. 720 Hz, purely noise-based, zero sine wave!)
        var puffHP = Biquad.highPass(sampleRate: sampleRate, freq: 240.0, q: 0.70)
        var puffLP = Biquad.lowPass(sampleRate: sampleRate, freq: 720.0, q: 0.70)

        // Extra crisp top-end sparkle on the micro cord snaps (> 4.0 kHz)
        var snapHP = Biquad.highPass(sampleRate: sampleRate, freq: 4000.0 * brightness, q: 0.70)

        for i in 0..<sampleCount {
            let t = Double(i) / sampleRate

            let wA = nextWhite()
            let wB = nextWhite()

            // Dry broadband entry brush (0..45ms)
            let entryEnv = min(1.0, t / 0.008) * exp(-max(0.0, t - 0.018) * 32.0)

            // Crisp whip-through peak (peaks sharply around snapTime ~50ms, decays cleanly)
            let whipEnv: Double
            if t < snapTime {
                let u = max(0.0, (t - 0.012) / max(0.001, snapTime - 0.012))
                whipEnv = u * u
            } else {
                whipEnv = exp(-(t - snapTime) * 24.0)
            }

            // Very brief soft air displacement puff at entry (no pitch/tone!)
            let puffEnv = min(1.0, t / 0.004) * exp(-t * 68.0)

            let crispNoise = crispLP.process(crispHP.process(wA))
            let midNoise = midLP.process(midHP.process(wB))
            let puffNoise = puffLP.process(puffHP.process(wB))
            let snapGrain = snapHP.process(microTransients[i])

            let sample =
                crispNoise * (entryEnv * 0.42 + whipEnv * 1.15) +
                midNoise * (entryEnv * 0.55 + whipEnv * 0.45) +
                snapGrain * 1.35 +
                puffNoise * puffEnv * 0.22

            dry[i] = sample
        }

        // 3. Add subtle early gym/room reflections (+6.8ms, +13.2ms, +21.5ms) for real recorded acoustics
        var wet = dry
        let reflections: [(ms: Double, gain: Double)] = [
            (6.8, 0.22),
            (13.2, 0.13),
            (21.5, 0.07)
        ]
        for refl in reflections {
            let delaySamples = Int(refl.ms * 0.001 * sampleRate)
            for i in delaySamples..<sampleCount {
                wet[i] += dry[i - delaySamples] * refl.gain
            }
        }

        // 4. Clean fade-out & peak normalization
        var maxPeak = 0.0001
        let fadeSamples = Int(0.020 * sampleRate)
        for i in 0..<sampleCount {
            if i > sampleCount - fadeSamples {
                let rem = Double(sampleCount - i) / Double(fadeSamples)
                wet[i] *= max(0.0, rem)
            }
            maxPeak = max(maxPeak, abs(wet[i]))
        }

        var pcm = [Int16](repeating: 0, count: sampleCount)
        let norm = 0.90 / maxPeak
        for i in 0..<sampleCount {
            let s = max(-1.0, min(1.0, wet[i] * norm))
            pcm[i] = Int16(s * 31500.0)
        }

        return encodeWav(samples: pcm, sampleRate: Int(sampleRate))
    }

    private static func encodeWav(samples: [Int16], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataSize = UInt32(samples.count * MemoryLayout<Int16>.size)
        let chunkSize = 36 + dataSize

        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        appendLittleEndian(&data, chunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLittleEndian(&data, UInt32(16))
        appendLittleEndian(&data, UInt16(1)) // PCM
        appendLittleEndian(&data, numChannels)
        appendLittleEndian(&data, UInt32(sampleRate))
        appendLittleEndian(&data, byteRate)
        appendLittleEndian(&data, blockAlign)
        appendLittleEndian(&data, bitsPerSample)
        data.append(contentsOf: "data".utf8)
        appendLittleEndian(&data, dataSize)

        samples.withUnsafeBufferPointer { buf in
            data.append(UnsafeBufferPointer(
                start: UnsafeRawPointer(buf.baseAddress)?.assumingMemoryBound(to: UInt8.self),
                count: Int(dataSize)
            ))
        }
        return data
    }

    private static func appendLittleEndian<T: FixedWidthInteger>(_ data: inout Data, _ value: T) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
