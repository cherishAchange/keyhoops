import Foundation
import CoreGraphics

enum BallPhase {
    case flying
    case swishing
}

struct TrailPoint {
    var position: CGPoint
    var age: CGFloat
}

struct Basketball {
    let id: UUID = UUID()
    var position: CGPoint
    var startPoint: CGPoint
    var targetPoint: CGPoint
    var velocity: CGPoint
    var gravity: CGFloat
    var flightDuration: CGFloat
    var elapsed: CGFloat = 0
    var swishElapsed: CGFloat = 0
    var angle: CGFloat = 0
    var angularVelocity: CGFloat
    var radius: CGFloat = 15.0
    var phase: BallPhase = .flying
    var trail: [TrailPoint] = []
    var scored: Bool = false

    static let swishDuration: CGFloat = 0.42
}

struct ScorePopup {
    let id: UUID = UUID()
    var localOrigin: CGPoint
    var elapsed: CGFloat = 0
    let duration: CGFloat = 0.75
    var text: String = "+1"
    var driftX: CGFloat
}

final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let score = "keyhoops.score"
        static let isLocked = "keyhoops.isLocked"
        static let soundEnabled = "keyhoops.soundEnabled"
        static let shooterOrigin = "keyhoops.shooterOrigin"
        static let hoopOrigin = "keyhoops.hoopOrigin"
    }

    var score: Int {
        get { defaults.integer(forKey: Keys.score) }
        set { defaults.set(newValue, forKey: Keys.score) }
    }

    var isLocked: Bool {
        get { defaults.bool(forKey: Keys.isLocked) }
        set { defaults.set(newValue, forKey: Keys.isLocked) }
    }

    var soundEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.soundEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.soundEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.soundEnabled) }
    }

    var shooterOrigin: CGPoint? {
        get { readPoint(forKey: Keys.shooterOrigin) }
        set { writePoint(newValue, forKey: Keys.shooterOrigin) }
    }

    var hoopOrigin: CGPoint? {
        get { readPoint(forKey: Keys.hoopOrigin) }
        set { writePoint(newValue, forKey: Keys.hoopOrigin) }
    }

    private func readPoint(forKey key: String) -> CGPoint? {
        guard let dict = defaults.dictionary(forKey: key),
              let x = dict["x"] as? CGFloat,
              let y = dict["y"] as? CGFloat else {
            return nil
        }
        return CGPoint(x: x, y: y)
    }

    private func writePoint(_ point: CGPoint?, forKey key: String) {
        if let p = point {
            defaults.set(["x": p.x, "y": p.y], forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
