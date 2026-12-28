import Foundation
import AppKit

/// Zero-asset procedural PCM WAV synthesizer for native macOS pet sounds.
final class PetAudioEngine {
    var enabled = true
    var volume: Float = 0.65
    private var activeSounds: [NSSound] = []

    func play(_ kind: String, pitch: Double = 1.0) {
        guard enabled, volume > 0.01 else { return }
        let wav: Data
        switch kind {
        case "meow": wav = synthMeow(pitch: pitch)
        case "purr": wav = synthPurr()
        case "swatL": wav = synthSwat(startFreq: 290)
        case "swatR": wav = synthSwat(startFreq: 340)
        case "pounce": wav = synthPounce()
        case "dizzy": wav = synthDizzy()
        case "roll": wav = synthRoll()
        case "chirp": wav = synthChirp(pitch: pitch)
        default: return
        }
        guard let sound = NSSound(data: wav) else { return }
        sound.volume = volume
        activeSounds.removeAll { !$0.isPlaying }
        activeSounds.append(sound)
        sound.play()
    }

    private func buildWAV(samples: [Double], sampleRate: Int = 44100) -> Data {
        let count = samples.count
        let dataSize = count * 2
        var data = Data(capacity: 44 + dataSize)
        func appendU32(_ v: UInt32) { var le = v.littleEndian; withUnsafeBytes(of: &le) { data.append(contentsOf: $0) } }
        func appendU16(_ v: UInt16) { var le = v.littleEndian; withUnsafeBytes(of: &le) { data.append(contentsOf: $0) } }

        data.append(contentsOf: "RIFF".utf8)
        appendU32(UInt32(36 + dataSize))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendU32(16)
        appendU16(1) // PCM
        appendU16(1) // Mono
        appendU32(UInt32(sampleRate))
        appendU32(UInt32(sampleRate * 2))
        appendU16(2)
        appendU16(16)
        data.append(contentsOf: "data".utf8)
        appendU32(UInt32(dataSize))

        for s in samples {
            let clamped = max(-1.0, min(1.0, s))
            var i16 = Int16(clamped * 32767.0).littleEndian
            withUnsafeBytes(of: &i16) { data.append(contentsOf: $0) }
        }
        return data
    }

    private func synthMeow(pitch: Double) -> Data {
        let sr = 44100, dur = 0.34, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph1 = 0.0, ph2 = 0.0
        var lp = 0.0
        let base = 520.0 * pitch
        for i in 0..<n {
            let u = Double(i) / Double(n)
            let f: Double
            if u < 0.30 { f = lerp(base * 0.88, base * 1.48, u / 0.30) }
            else if u < 0.62 { f = lerp(base * 1.48, base * 1.30, (u - 0.30) / 0.32) }
            else { f = lerp(base * 1.30, base * 0.78, (u - 0.62) / 0.38) }

            ph1 += kTau * f / Double(sr)
            ph2 += kTau * (f * 2.0) / Double(sr)
            let tri = (2.0 / .pi) * asin(sin(ph1))
            let raw = tri * 0.82 + sin(ph2) * 0.18
            // Gentle 1-pole lowpass warmth
            lp += (raw - lp) * 0.22
            let env = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.60, 1.0, u))
            out[i] = lp * env * 0.32
        }
        return buildWAV(samples: out, sampleRate: sr)
    }

    private func synthPurr() -> Data {
        let sr = 44100, dur = 0.72, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph = 0.0, lp = 0.0
        for i in 0..<n {
            let t = Double(i) / Double(sr)
            let u = Double(i) / Double(n)
            ph += kTau * 54.0 / Double(sr)
            let saw = (ph / kTau).truncatingRemainder(dividingBy: 1.0) * 2.0 - 1.0
            lp += (saw - lp) * 0.04
            let mod = 0.55 + 0.45 * sin(kTau * 25.0 * t)
            let env = smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.72, 1.0, u))
            out[i] = lp * mod * env * 0.38
        }
        return buildWAV(samples: out, sampleRate: sr)
    }

    private func synthSwat(startFreq: Double) -> Data {
        let sr = 44100, dur = 0.075, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph = 0.0
        for i in 0..<n {
            let u = Double(i) / Double(n)
            let f = startFreq * pow(95.0 / startFreq, u)
            ph += kTau * f / Double(sr)
            let env = smoothstep(0.0, 0.08, u) * pow(1.0 - u, 1.8)
            out[i] = sin(ph) * env * 0.28
        }
        return buildWAV(samples: out, sampleRate: sr)
    }

    private func synthPounce() -> Data {
        let sr = 44100, dur = 0.26, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph = 0.0
        for i in 0..<n {
            let u = Double(i) / Double(n)
            let f = u < 0.45 ? lerp(220, 480, u / 0.45) : lerp(480, 110, (u - 0.45) / 0.55)
            ph += kTau * f / Double(sr)
            let env = smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.65, 1.0, u))
            out[i] = sin(ph) * env * 0.25
        }
        return buildWAV(samples: out, sampleRate: sr)
    }

    private func synthDizzy() -> Data {
        let sr = 44100, dur = 0.52, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph = 0.0
        for i in 0..<n {
            let t = Double(i) / Double(sr)
            let u = Double(i) / Double(n)
            let f = lerp(620, 260, u) + sin(kTau * 14.0 * t) * 55.0
            ph += kTau * f / Double(sr)
            let env = smoothstep(0.0, 0.06, u) * (1.0 - smoothstep(0.75, 1.0, u))
            out[i] = sin(ph) * env * 0.22
        }
        return buildWAV(samples: out, sampleRate: sr)
    }

    private func synthRoll() -> Data {
        let sr = 44100, dur = 0.34, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph = 0.0
        for i in 0..<n {
            let u = Double(i) / Double(n)
            let f = 280.0 + sin(u * .pi) * 260.0
            ph += kTau * f / Double(sr)
            let env = smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.7, 1.0, u))
            out[i] = sin(ph) * env * 0.20
        }
        return buildWAV(samples: out, sampleRate: sr)
    }

    private func synthChirp(pitch: Double) -> Data {
        let sr = 44100, dur = 0.15, n = Int(Double(sr) * dur)
        var out = [Double](repeating: 0, count: n)
        var ph = 0.0
        for i in 0..<n {
            let u = Double(i) / Double(n)
            let f = lerp(520, 960, u) * pitch
            ph += kTau * f / Double(sr)
            let env = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.6, 1.0, u))
            out[i] = sin(ph) * env * 0.22
        }
        return buildWAV(samples: out, sampleRate: sr)
    }
}
