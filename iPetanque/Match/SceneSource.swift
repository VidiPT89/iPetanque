import Foundation
import CoreGraphics

/// Where the camera wants to be.
enum CameraFocus: Equatable {
    /// Behind the circle, looking down the piste towards a point.
    case aim(circle: Vec2, look: Vec2)
    /// Following a body in flight, a little behind.
    case follow(id: Int)
    /// Close to the jack after the boule stops.
    case jack
    /// Very close, for the tape measure.
    case measure
    /// A wider look at the head, for the end summary.
    case overview
    /// Low and close to where the replayed throw strikes.
    case replay(at: Vec2)
    /// Slowly drifting, for the home screen.
    case showcase
}

/// What the scene draws while a player aims.
struct AimPreview: Equatable {
    var circle: Vec2
    var input: ThrowInput
    var isJack: Bool
    var line: AimLine
    /// A rival's intention, shown faintly.
    var ghost = false
}

/// One-off visual effects, drained by the scene each frame.
enum SceneEffect {
    case dust(at: Vec2, strength: Double)
    case sparks(at: Vec3, strength: Double, wood: Bool)
    case shake(Double)
    case flash
    case carreau(at: Vec2)
    case score(id: Int)
}

/// Drawing rings on the ground for training.
struct GroundRings: Equatable {
    var center: Vec2
    var radii: [Double]
}

/// Everything the game scene needs to draw a frame.
@MainActor
protocol SceneSource: AnyObject {
    var world: World { get }
    var circle: Vec2 { get }
    var cameraFocus: CameraFocus { get }
    var aimPreview: AimPreview? { get }
    var holderID: Int? { get }
    var scoringIDs: [Int] { get }
    var measureIDs: [Int] { get }
    var measureProgress: Double { get }
    var rings: GroundRings? { get }
    var targetID: Int? { get }
    var marks: [Vec2] { get }
    var playerSet: BouleSet { get }
    var rivalSet: BouleSet { get }
    var showCircle: Bool { get }
    func tick(_ dt: Double)
    func drainEffects() -> [SceneEffect]
}
