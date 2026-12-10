import AVFoundation
import os

/// Synthesised sound with AVAudioEngine: no audio files.
/// Uses the ambient category, so the silent switch mutes it and the user's music keeps playing.
final class SoundEngine {
    static let shared = SoundEngine()

    enum Cue {
        case steel(strength: Double)
        case wood(strength: Double)
        case land(TerrainKind, strength: Double)
        case release(power: Double)
        case tick
        case pull(step: Int)
        case point
        case scoreTick
        case carreau
        case win
        case lose
        case coin
        case tape
        case dead
        case whoosh
    }

    private struct Voice {
        var freq: Double
        var freqEnd: Double
        var glide: Double
        var amp: Double
        var decay: Double
        var duration: Double
        var delay = 0.0
        /// 0 for a sine; otherwise filtered noise with this one-pole coefficient.
        var noise = 0.0
        var vibrato = 0.0
        var attack = 0.002
        var t = 0.0
        var phase = 0.0
        var lp = 0.0
        var lp2 = 0.0
    }

    private struct Ambience {
        var kind: TerrainKind?
        var level = 0.0
        var target = 0.0
        var wind1 = 0.0
        var wind2 = 0.0
        var band1 = 0.0
        var band2 = 0.0
        var sea = 0.0
        var t = 0.0
    }

    private struct Synth {
        var voices: [Voice] = []
        var rollTarget = 0.0
        var rollLevel = 0.0
        var rollCutoff = 0.06
        var rollLP = 0.0
        var rollLP2 = 0.0
        var noiseState: UInt32 = 22_222
        var ambience = Ambience()
        var chance: UInt32 = 777

        mutating func white() -> Double {
            noiseState ^= noiseState << 13
            noiseState ^= noiseState >> 17
            noiseState ^= noiseState << 5
            return Double(noiseState) / 2_147_483_648.0 - 1
        }

        mutating func unit() -> Double {
            chance ^= chance << 13
            chance ^= chance >> 17
            chance ^= chance << 5
            return Double(chance) / 4_294_967_296.0
        }
    }

    var effectsEnabled = true {
        didSet { if !effectsEnabled { lock.withLock { $0.voices.removeAll(); $0.rollTarget = 0 } } }
    }

    var ambienceEnabled = true {
        didSet { updateAmbienceTarget() }
    }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let lock = OSAllocatedUnfairLock(initialState: Synth())
    private var started = false
    private var sampleRate = 44_100.0
    private var ambienceKind: TerrainKind?

    private init() {}

    private func startIfNeeded() {
        guard !started else { return }
        started = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        let format = engine.outputNode.inputFormat(forBus: 0)
        sampleRate = format.sampleRate > 0 ? format.sampleRate : 44_100
        let rate = sampleRate
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        let node = AVAudioSourceNode(format: mono) { [lock] _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let dt = 1.0 / rate
            lock.withLock { s in
                for frame in 0..<Int(frameCount) {
                    var sample = 0.0
                    sample += SoundEngine.renderRoll(&s)
                    sample += SoundEngine.renderAmbience(&s, dt: dt)
                    var i = 0
                    while i < s.voices.count {
                        var v = s.voices[i]
                        if v.delay > 0 {
                            v.delay -= dt
                            s.voices[i] = v
                            i += 1
                            continue
                        }
                        let k = min(v.t / max(v.glide, 0.0001), 1)
                        var f = v.freq + (v.freqEnd - v.freq) * k
                        if v.vibrato > 0 { f *= 1 + v.vibrato * sin(v.t * 2 * .pi * 7) }
                        let attack = min(v.t / v.attack, 1)
                        let env = v.amp * attack * exp(-v.t / v.decay)
                        if v.noise > 0 {
                            let w = s.white()
                            v.lp += (w - v.lp) * v.noise
                            v.lp2 += (v.lp - v.lp2) * v.noise
                            sample += v.lp2 * env * 2.4
                        } else {
                            v.phase += 2 * .pi * f * dt
                            if v.phase > 2 * .pi { v.phase -= 2 * .pi }
                            sample += sin(v.phase) * env
                        }
                        v.t += dt
                        if v.t > v.duration {
                            s.voices.remove(at: i)
                        } else {
                            s.voices[i] = v
                            i += 1
                        }
                    }
                    // Soft clip.
                    out[frame] = Float(tanh(sample * 1.1))
                }
                for b in buffers.dropFirst() {
                    b.mData?.copyMemory(from: out, byteCount: Int(frameCount) * MemoryLayout<Float>.size)
                }
            }
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: mono)
        engine.mainMixerNode.outputVolume = 0.85
        do { try engine.start() } catch { started = false }
        // After a call, an alarm or a change of headphones, start again so the ambience comes back.
        let centre = NotificationCenter.default
        centre.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.ensureRunning()
        }
        centre.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.ensureRunning()
        }
    }

    /// A call, an alarm or a route change stops the engine; start it again on the next sound.
    private func ensureRunning() {
        startIfNeeded()
        if started && !engine.isRunning {
            try? AVAudioSession.sharedInstance().setActive(true)
            try? engine.start()
        }
    }

    // MARK: Rolling and ambience (audio thread)

    private static func renderRoll(_ s: inout Synth) -> Double {
        s.rollLevel += (s.rollTarget - s.rollLevel) * 0.002
        guard s.rollLevel > 0.0004 else { return 0 }
        let w = s.white()
        s.rollLP += (w - s.rollLP) * s.rollCutoff
        s.rollLP2 += (s.rollLP - s.rollLP2) * s.rollCutoff
        return s.rollLP2 * s.rollLevel * 2.6
    }

    private static func renderAmbience(_ s: inout Synth, dt: Double) -> Double {
        var a = s.ambience
        a.level += (a.target - a.level) * 0.00005
        a.t += dt
        defer { s.ambience = a }
        guard a.level > 0.0005, let kind = a.kind else { return 0 }
        var out = 0.0
        // A soft wind everywhere.
        let w = s.white()
        a.wind1 += (w - a.wind1) * 0.004
        a.wind2 += (a.wind1 - a.wind2) * 0.004
        let gust = 0.6 + 0.4 * sin(a.t * 0.23) * sin(a.t * 0.071 + 1)
        out += a.wind2 * 3.2 * gust
        switch kind {
        case .beach:
            // Waves: low noise swelling and drawing back.
            let n = s.white()
            a.sea += (n - a.sea) * 0.02
            let swell = pow(max(0, sin(a.t * 2 * .pi / 7.5)), 3)
            out += a.sea * (0.25 + 1.6 * swell)
        case .pines:
            // Cicadas: a high band, pulsing.
            let n = s.white()
            a.band1 += (n - a.band1) * 0.55
            a.band2 += (a.band1 - a.band2) * 0.55
            let high = a.band1 - a.band2
            let pulse = 0.5 + 0.5 * sin(a.t * 2 * .pi * 38)
            let phrase = max(0, sin(a.t * 2 * .pi / 4.3))
            out += high * pulse * phrase * 0.12
        default:
            break
        }
        // Occasional calls: birds, gulls, a distant bell.
        if s.voices.count < 18 {
            let r = s.unit()
            let rate: Double
            switch kind {
            case .garden: rate = 0.9
            case .square: rate = 0.25
            case .beach: rate = 0.12
            case .boulodrome: rate = 0.45
            case .pines: rate = 0.15
            }
            if r < rate * dt {
                SoundEngine.spawnCall(&s, kind: kind, level: a.level)
            }
        }
        return out * a.level
    }

    private static func spawnCall(_ s: inout Synth, kind: TerrainKind, level: Double) {
        let amp = 0.5 * level
        switch kind {
        case .beach:
            let f = 1150 + s.unit() * 300
            for k in 0..<2 {
                s.voices.append(Voice(freq: f, freqEnd: f * 0.72, glide: 0.35, amp: amp * 0.5, decay: 0.25, duration: 0.42,
                                      delay: Double(k) * 0.32, vibrato: 0.03, attack: 0.05))
            }
        case .square where s.unit() < 0.25:
            // A distant church bell.
            for (ratio, a) in [(1.0, 1.0), (2.0, 0.5), (2.4, 0.4), (3.0, 0.3), (4.2, 0.2)] {
                s.voices.append(Voice(freq: 392 * ratio, freqEnd: 392 * ratio, glide: 0, amp: amp * 0.18 * a,
                                      decay: 1.6, duration: 3.4, attack: 0.004))
            }
        default:
            // Sparrows: quick chirps.
            let base = 3200 + s.unit() * 1800
            let count = 2 + Int(s.unit() * 4)
            for k in 0..<count {
                s.voices.append(Voice(freq: base, freqEnd: base * (0.75 + s.unit() * 0.5), glide: 0.05,
                                      amp: amp * 0.22, decay: 0.035, duration: 0.07, delay: Double(k) * (0.09 + s.unit() * 0.05)))
            }
        }
    }

    // MARK: Public

    /// The ambience of the terrain on screen, or nil for none.
    func setAmbience(_ kind: TerrainKind?) {
        ambienceKind = kind
        updateAmbienceTarget()
    }

    private func updateAmbienceTarget() {
        let kind = ambienceKind
        let target = ambienceEnabled && kind != nil ? 0.35 : 0
        if target > 0 { ensureRunning() }
        lock.withLock {
            if let kind { $0.ambience.kind = kind }
            $0.ambience.target = target
        }
    }

    /// Rolling noise follows the fastest boule. Each ground has its own grain.
    func setRoll(speed: Double, terrain: TerrainKind) {
        guard effectsEnabled else { return }
        let target = speed > 0.05 ? min(speed / 4, 1) * 0.07 : 0
        let cutoff: Double
        switch terrain {
        case .square: cutoff = 0.05
        case .garden: cutoff = 0.16
        case .beach: cutoff = 0.025
        case .pines: cutoff = 0.04
        case .boulodrome: cutoff = 0.09
        }
        if target > 0 { ensureRunning() }
        lock.withLock {
            $0.rollTarget = target
            $0.rollCutoff = cutoff
        }
    }

    func play(_ cue: Cue) {
        guard effectsEnabled else { return }
        ensureRunning()
        var new: [Voice] = []
        switch cue {
        case let .steel(strength):
            // Steel on steel: a bright clack with an inharmonic ring.
            let s = clamp(strength / 3, 0.08, 1)
            new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.25 * s, decay: 0.004, duration: 0.012, noise: 0.9))
            for (f, a, d) in [(2380.0, 0.5, 0.16), (3710.0, 0.35, 0.11), (5230.0, 0.22, 0.07), (6920.0, 0.14, 0.05), (1320.0, 0.2, 0.09)] {
                new.append(Voice(freq: f, freqEnd: f * 0.998, glide: 0.2, amp: a * 0.32 * s, decay: d * (0.6 + 0.6 * s), duration: d * 4))
            }
        case let .wood(strength):
            let s = clamp(strength / 0.2, 0.1, 1)
            new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.2 * s, decay: 0.003, duration: 0.01, noise: 0.7))
            new.append(Voice(freq: 980, freqEnd: 860, glide: 0.03, amp: 0.28 * s, decay: 0.022, duration: 0.07))
            new.append(Voice(freq: 1720, freqEnd: 1600, glide: 0.03, amp: 0.12 * s, decay: 0.014, duration: 0.05))
        case let .land(terrain, strength):
            let s = clamp(strength / 6, 0.1, 1)
            switch terrain {
            case .square:
                new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.4 * s, decay: 0.05, duration: 0.18, noise: 0.06))
                new.append(Voice(freq: 95, freqEnd: 60, glide: 0.08, amp: 0.35 * s, decay: 0.06, duration: 0.15))
            case .garden:
                for k in 0..<5 {
                    new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.22 * s, decay: 0.012, duration: 0.03,
                                     delay: Double(k) * 0.017, noise: 0.35))
                }
                new.append(Voice(freq: 120, freqEnd: 80, glide: 0.06, amp: 0.2 * s, decay: 0.04, duration: 0.1))
            case .beach:
                new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.38 * s, decay: 0.09, duration: 0.25, noise: 0.03))
                new.append(Voice(freq: 70, freqEnd: 50, glide: 0.08, amp: 0.25 * s, decay: 0.07, duration: 0.16))
            case .pines:
                new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.32 * s, decay: 0.05, duration: 0.16, noise: 0.05))
                for k in 0..<2 {
                    new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.12 * s, decay: 0.006, duration: 0.02,
                                     delay: 0.02 + Double(k) * 0.03, noise: 0.5))
                }
                new.append(Voice(freq: 100, freqEnd: 65, glide: 0.08, amp: 0.3 * s, decay: 0.06, duration: 0.14))
            case .boulodrome:
                new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.36 * s, decay: 0.03, duration: 0.1, noise: 0.14))
                new.append(Voice(freq: 140, freqEnd: 90, glide: 0.05, amp: 0.25 * s, decay: 0.04, duration: 0.1))
            }
        case let .release(power):
            new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.05 + 0.1 * power, decay: 0.08, duration: 0.2, noise: 0.08, attack: 0.03))
        case .tick:
            new.append(Voice(freq: 2600, freqEnd: 2400, glide: 0.01, amp: 0.06, decay: 0.006, duration: 0.02))
        case let .pull(step):
            let f = 600 + Double(step) * 70
            new.append(Voice(freq: f, freqEnd: f, glide: 0, amp: 0.035, decay: 0.012, duration: 0.03))
        case .point:
            new.append(Voice(freq: 1568, freqEnd: 1568, glide: 0, amp: 0.13, decay: 0.12, duration: 0.3))
            new.append(Voice(freq: 2093, freqEnd: 2093, glide: 0, amp: 0.11, decay: 0.16, duration: 0.4, delay: 0.09))
        case .scoreTick:
            new.append(Voice(freq: 1760, freqEnd: 1760, glide: 0, amp: 0.12, decay: 0.08, duration: 0.2))
            new.append(Voice(freq: 3520, freqEnd: 3520, glide: 0, amp: 0.04, decay: 0.05, duration: 0.12))
        case .carreau:
            for (f, a, d) in [(2380.0, 0.5, 0.3), (3710.0, 0.35, 0.22), (5230.0, 0.22, 0.14), (1190.0, 0.3, 0.25)] {
                new.append(Voice(freq: f, freqEnd: f, glide: 0, amp: a * 0.4, decay: d, duration: d * 4))
            }
            for (i, f) in [1046.5, 1318.5, 1568.0, 2093.0].enumerated() {
                new.append(Voice(freq: f, freqEnd: f, glide: 0, amp: 0.12, decay: 0.14, duration: 0.4, delay: 0.25 + Double(i) * 0.08))
            }
        case .win:
            for (i, f) in [784.0, 988.0, 1175.0, 1568.0, 1976.0].enumerated() {
                new.append(Voice(freq: f, freqEnd: f, glide: 0, amp: 0.13, decay: i == 4 ? 0.5 : 0.12, duration: i == 4 ? 1.4 : 0.35,
                                 delay: Double(i) * 0.11, vibrato: i == 4 ? 0.004 : 0))
            }
        case .lose:
            new.append(Voice(freq: 523, freqEnd: 392, glide: 0.35, amp: 0.12, decay: 0.25, duration: 0.6))
            new.append(Voice(freq: 392, freqEnd: 330, glide: 0.4, amp: 0.1, decay: 0.3, duration: 0.7, delay: 0.3))
        case .coin:
            for k in 0..<6 {
                new.append(Voice(freq: 4200, freqEnd: 4100, glide: 0.02, amp: 0.05, decay: 0.03, duration: 0.08, delay: Double(k) * 0.12))
            }
            new.append(Voice(freq: 3300, freqEnd: 3300, glide: 0, amp: 0.1, decay: 0.25, duration: 0.6, delay: 0.85))
        case .tape:
            for k in 0..<10 {
                new.append(Voice(freq: 3000 + Double(k) * 40, freqEnd: 2900, glide: 0.005, amp: 0.035, decay: 0.006, duration: 0.015,
                                 delay: Double(k) * 0.035))
            }
        case .dead:
            new.append(Voice(freq: 330, freqEnd: 220, glide: 0.2, amp: 0.1, decay: 0.12, duration: 0.3))
        case .whoosh:
            new.append(Voice(freq: 0, freqEnd: 0, glide: 0, amp: 0.12, decay: 0.12, duration: 0.35, noise: 0.12, attack: 0.08))
        }
        let added = new
        lock.withLock { s in
            s.voices.append(contentsOf: added)
            if s.voices.count > 40 { s.voices.removeFirst(s.voices.count - 40) }
        }
    }
}
