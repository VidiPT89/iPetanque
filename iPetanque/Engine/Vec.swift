import Foundation

/// A point or a direction on the terrain, in metres. x runs across the piste, y along it.
struct Vec2: Codable, Equatable, Hashable, Sendable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    static let zero = Vec2(0, 0)

    var length: Double { (x * x + y * y).squareRoot() }
    var lengthSquared: Double { x * x + y * y }

    var normalized: Vec2 {
        let l = length
        return l > 1e-12 ? Vec2(x / l, y / l) : .zero
    }

    /// Turned a quarter to the right (clockwise, seen from above).
    var perpendicular: Vec2 { Vec2(y, -x) }

    func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }

    func distance(to o: Vec2) -> Double { (self - o).length }

    /// A unit vector at `angle` radians from +y, turning towards +x.
    static func heading(_ angle: Double) -> Vec2 { Vec2(sin(angle), cos(angle)) }

    /// The angle from +y towards +x, the inverse of `heading`.
    var heading: Double { atan2(x, y) }

    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    static func * (s: Double, a: Vec2) -> Vec2 { Vec2(a.x * s, a.y * s) }
    static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    static func += (a: inout Vec2, b: Vec2) { a = a + b }
    static func -= (a: inout Vec2, b: Vec2) { a = a - b }
}

/// A point in space, in metres. z is the height above the ground.
struct Vec3: Codable, Equatable, Hashable, Sendable {
    var x: Double
    var y: Double
    var z: Double

    init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    init(_ ground: Vec2, z: Double) {
        self.init(ground.x, ground.y, z)
    }

    static let zero = Vec3(0, 0, 0)

    var ground: Vec2 {
        get { Vec2(x, y) }
        set { x = newValue.x; y = newValue.y }
    }

    var length: Double { (x * x + y * y + z * z).squareRoot() }

    var normalized: Vec3 {
        let l = length
        return l > 1e-12 ? Vec3(x / l, y / l, z / l) : .zero
    }

    func dot(_ o: Vec3) -> Double { x * o.x + y * o.y + z * o.z }

    func cross(_ o: Vec3) -> Vec3 {
        Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    }

    static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
    static func * (s: Double, a: Vec3) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
    static func += (a: inout Vec3, b: Vec3) { a = a + b }
    static func -= (a: inout Vec3, b: Vec3) { a = a - b }
}

func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }

func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

func smoothstep(_ x: Double) -> Double {
    let c = clamp(x, 0, 1)
    return c * c * (3 - 2 * c)
}
