import Foundation
import CoreGraphics
import QuartzCore

final class PhysicsEngine {
    private(set) var balls: [Basketball] = []

    var onScore: ((Basketball) -> Void)?
    var onFrame: (() -> Void)?

    private var timer: Timer?
    private var lastTimestamp: CFTimeInterval = 0

    func start() {
        guard timer == nil else { return }
        lastTimestamp = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Spawns a basketball on an exact closed-form parabolic arc that always starts at
    /// `start` and descends cleanly into `target` from above, regardless of monitor layout.
    func spawnBall(from start: CGPoint, to target: CGPoint) {
        let dx = target.x - start.x
        let dy = target.y - start.y
        let distance = hypot(dx, dy)

        // Natural flight time scaling with distance (cross-monitor shots feel weighty & exciting)
        let duration = max(0.54, min(1.15, 0.50 + distance / 2500.0))

        // Guarantee apex is cleanly above both start and hoop so the ball always drops IN from above
        let highestY = max(start.y, target.y)
        let randomJitter = CGFloat.random(in: -16...20)
        let arcClearance = max(135.0, min(370.0, 125.0 + distance * 0.20)) + randomJitter
        let apexY = highestY + arcClearance

        let deltaStart = max(20.0, apexY - start.y)
        let deltaEnd = max(20.0, apexY - target.y)

        // Exact Newtonian gravity & initial vertical velocity:
        // T = sqrt(2*d0/g) + sqrt(2*d1/g) => g = 2 * (sqrt(d0) + sqrt(d1))^2 / T^2
        let rootSum = sqrt(deltaStart) + sqrt(deltaEnd)
        let gravity = (2.0 * rootSum * rootSum) / (duration * duration)
        let vy0 = (2.0 * sqrt(deltaStart) * rootSum) / duration
        let vx0 = dx / duration

        // Backspin direction matches horizontal travel direction
        let spinSign: CGFloat = dx >= 0 ? -1.0 : 1.0
        let angularVelocity = spinSign * CGFloat.random(in: 8.5...13.5)

        let ball = Basketball(
            position: start,
            startPoint: start,
            targetPoint: target,
            velocity: CGPoint(x: vx0, y: vy0),
            gravity: gravity,
            flightDuration: duration,
            angularVelocity: angularVelocity
        )

        // Cap simultaneous balls to keep performance silky even during keyboard mashing
        if balls.count >= 45 {
            balls.removeFirst()
        }
        balls.append(ball)
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let rawDt = CGFloat(now - lastTimestamp)
        lastTimestamp = now
        let dt = min(max(rawDt, 1.0 / 240.0), 1.0 / 24.0)

        guard !balls.isEmpty else {
            onFrame?()
            return
        }

        var scoredThisFrame: [Basketball] = []

        for i in balls.indices.reversed() {
            switch balls[i].phase {
            case .flying:
                balls[i].elapsed += dt
                let t = min(balls[i].elapsed, balls[i].flightDuration)

                // Record trail point
                balls[i].trail.append(TrailPoint(position: balls[i].position, age: 0))
                for j in balls[i].trail.indices {
                    balls[i].trail[j].age += dt
                }
                balls[i].trail.removeAll { $0.age > 0.14 }

                // Exact parabolic position
                let x = balls[i].startPoint.x + balls[i].velocity.x * t
                let y = balls[i].startPoint.y + balls[i].velocity.y * t - 0.5 * balls[i].gravity * t * t
                balls[i].position = CGPoint(x: x, y: y)
                balls[i].angle += balls[i].angularVelocity * dt

                if balls[i].elapsed >= balls[i].flightDuration {
                    balls[i].phase = .swishing
                    balls[i].position = balls[i].targetPoint
                    balls[i].trail.removeAll()

                    // Compute entry velocity and dampen it as the net catches the ball
                    let entryVy = balls[i].velocity.y - balls[i].gravity * balls[i].flightDuration
                    balls[i].velocity = CGPoint(
                        x: balls[i].velocity.x * 0.12,
                        y: max(-240.0, min(-95.0, entryVy * 0.34))
                    )
                    balls[i].angularVelocity *= 0.35

                    if !balls[i].scored {
                        balls[i].scored = true
                        scoredThisFrame.append(balls[i])
                    }
                }

            case .swishing:
                balls[i].swishElapsed += dt
                balls[i].velocity.x *= pow(0.08, dt)
                balls[i].velocity.y -= 520.0 * dt
                balls[i].position.x += balls[i].velocity.x * dt
                balls[i].position.y += balls[i].velocity.y * dt
                balls[i].angle += balls[i].angularVelocity * dt

                if balls[i].swishElapsed >= Basketball.swishDuration {
                    balls.remove(at: i)
                }
            }
        }

        for ball in scoredThisFrame {
            onScore?(ball)
        }

        onFrame?()
    }
}
