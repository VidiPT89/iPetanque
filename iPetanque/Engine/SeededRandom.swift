import Foundation

/// A small deterministic generator (SplitMix64). The same seed gives the same
/// sequence on every device, which is what the Play of the Day relies on.
struct SeededRandom: RandomNumberGenerator, Codable, Equatable, Sendable {
    private(set) var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A value in [0, 1).
    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }

    /// A value in [lo, hi).
    mutating func range(_ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * unit()
    }

    /// An integer in [lo, hi].
    mutating func int(_ lo: Int, _ hi: Int) -> Int {
        lo + Int(next() % UInt64(hi - lo + 1))
    }

    /// A normally distributed value (Box–Muller), mean 0 and deviation 1.
    mutating func gaussian() -> Double {
        let u1 = max(unit(), 1e-12)
        let u2 = unit()
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }

    mutating func chance(_ p: Double) -> Bool { unit() < p }
}

extension SeededRandom {
    /// Mixes several numbers into one seed.
    static func seed(_ parts: UInt64...) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for p in parts {
            h ^= p
            h = h &* 0x100_0000_01B3
            h ^= h >> 29
        }
        return h
    }
}
