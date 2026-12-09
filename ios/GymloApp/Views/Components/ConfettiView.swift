import SwiftUI

struct ConfettiView: View {
    private struct ConfettiParticle: Identifiable {
        let id: Int
        let originXFraction: Double
        let originYFraction: Double
        let velocityX: Double
        let velocityY: Double
        let gravity: Double
        let drag: Double
        let width: Double
        let height: Double
        let color: Color
        let initialRotation: Double
        let rotationSpeed: Double
        let flutterSpeed: Double
        let flutterPhase: Double
        let isCircle: Bool
        let delay: Double
        let lifetime: Double
    }

    private static let marloColors: [Color] = [
        Color(hex: 0x976232),
        Color(hex: 0xC48A52),
        Color(hex: 0xFDFBF7),
        Color(hex: 0x4A423D),
    ]

    @State private var particles: [ConfettiParticle] = ConfettiView.generateParticles(count: 84)
    @State private var startDate: Date = Date()
    @State private var isFinished: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: isFinished)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)

            Canvas { context, size in
                guard elapsed >= 0, elapsed <= 3.8 else { return }

                for particle in particles {
                    let t = elapsed - particle.delay
                    guard t > 0, t < particle.lifetime else { continue }

                    let progress = t / particle.lifetime
                    let fadeStart = 0.72
                    let opacity: Double
                    if progress > fadeStart {
                        opacity = max(0.0, 1.0 - (progress - fadeStart) / (1.0 - fadeStart))
                    } else {
                        opacity = 1.0
                    }

                    // Decaying horizontal velocity + gravitational acceleration
                    let decay = (1.0 - exp(-particle.drag * t)) / particle.drag
                    let canvasWidth = Double(size.width)
                    let canvasHeight = Double(size.height)
                    let x = canvasWidth * particle.originXFraction + particle.velocityX * decay
                    let y = canvasHeight * particle.originYFraction
                        + particle.velocityY * decay
                        + 0.5 * particle.gravity * t * t

                    guard y < canvasHeight + 40, x > -40, x < canvasWidth + 40 else { continue }

                    let angle = particle.initialRotation + particle.rotationSpeed * t
                    let flutter = cos(particle.flutterPhase + particle.flutterSpeed * t)
                    let scaleY = max(0.22, abs(flutter))

                    var pieceContext = context
                    pieceContext.opacity = opacity
                    pieceContext.translateBy(x: CGFloat(x), y: CGFloat(y))
                    pieceContext.rotate(by: .radians(angle))
                    pieceContext.scaleBy(x: 1.0, y: CGFloat(scaleY))

                    let rect = CGRect(
                        x: -particle.width / 2.0,
                        y: -particle.height / 2.0,
                        width: particle.width,
                        height: particle.height
                    )

                    let path: Path
                    if particle.isCircle {
                        path = Path(ellipseIn: rect)
                    } else {
                        path = Path(roundedRect: rect, cornerRadius: 1.5, style: .continuous)
                    }

                    pieceContext.fill(path, with: .color(particle.color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(nanoseconds: 3_800_000_000)
            isFinished = true
        }
    }

    private static func generateParticles(count: Int) -> [ConfettiParticle] {
        (0..<count).map { index in
            let spreadAngle = Double.random(in: -Double.pi * 0.85 ... -Double.pi * 0.15)
            let speed = Double.random(in: 240.0 ... 640.0)
            let isCircle = index % 5 == 0
            let w = isCircle ? Double.random(in: 6.0 ... 9.0) : Double.random(in: 6.0 ... 11.0)
            let h = isCircle ? w : Double.random(in: 4.0 ... 6.5)

            return ConfettiParticle(
                id: index,
                originXFraction: Double.random(in: 0.36 ... 0.64),
                originYFraction: Double.random(in: 0.16 ... 0.28),
                velocityX: cos(spreadAngle) * speed,
                velocityY: sin(spreadAngle) * speed,
                gravity: Double.random(in: 520.0 ... 780.0),
                drag: Double.random(in: 1.2 ... 2.1),
                width: w,
                height: h,
                color: marloColors[index % marloColors.count],
                initialRotation: Double.random(in: 0 ... (.pi * 2.0)),
                rotationSpeed: Double.random(in: -7.0 ... 7.0),
                flutterSpeed: Double.random(in: 6.0 ... 14.0),
                flutterPhase: Double.random(in: 0 ... (.pi * 2.0)),
                isCircle: isCircle,
                delay: Double.random(in: 0.0 ... 0.22),
                lifetime: Double.random(in: 2.3 ... 3.3)
            )
        }
    }
}
