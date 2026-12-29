import SwiftUI

// The app's small animations. They all calm down when Reduce Motion is on.

/// A slow, wobbly hover. Each seed drifts differently so nothing moves in step.
struct Floating: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    var seed: Int

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            let s = Double(seed)
            let speed = 1 + 0.13 * Double(seed % 4)
            content
                .rotationEffect(.degrees(still ? 0 : 8 * sin(t * 1.3 * speed + s * 2.1)))
                .scaleEffect(still ? 1 : 1 + 0.03 * sin(t * 1.9 * speed + s))
                .offset(x: still ? 0 : 2.5 * sin(t * 0.9 * speed + s * 1.7),
                        y: still ? 0 : 4 * sin(t * 1.5 * speed + s * 1.1))
        }
    }
}

/// Little dots that fly outwards each time `trigger` changes.
struct Burst: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var trigger: Int
    var color: Color
    var radius: CGFloat = 26
    var dots = 8

    var body: some View {
        if !still {
            Color.clear
                .frame(width: 1, height: 1)
                .keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, p in
                    view.overlay {
                        ForEach(0..<dots, id: \.self) { i in
                            let angle = Double(i) / Double(dots) * 2 * .pi
                            let far = radius * (0.45 + 0.55 * p)
                            Circle()
                                .fill(color)
                                .frame(width: 5, height: 5)
                                .scaleEffect(1 - 0.7 * p)
                                .offset(x: cos(angle) * far, y: sin(angle) * far)
                                .opacity(p >= 1 ? 0 : 1 - p * p)
                        }
                    }
                } keyframes: { _ in
                    MoveKeyframe(0)
                    CubicKeyframe(1, duration: 0.55)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Squash, stretch and hop each time `trigger` changes.
struct Hop: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    var trigger: Int
    var height: CGFloat = 8
    var tilt: Double = 0
    var delay: Double = 0

    private struct Pose { var scale = CGSize(width: 1, height: 1); var y: CGFloat = 0; var angle = 0.0 }

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: still ? 0 : trigger) { view, pose in
            view
                .scaleEffect(pose.scale, anchor: .bottom)
                .rotationEffect(.degrees(pose.angle))
                .offset(y: pose.y)
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                LinearKeyframe(CGSize(width: 1, height: 1), duration: delay + 0.001)
                CubicKeyframe(CGSize(width: 1.18, height: 0.8), duration: 0.1)
                CubicKeyframe(CGSize(width: 0.9, height: 1.15), duration: 0.13)
                SpringKeyframe(CGSize(width: 1, height: 1), duration: 0.45, spring: .bouncy(extraBounce: 0.2))
            }
            KeyframeTrack(\.y) {
                LinearKeyframe(0, duration: delay + 0.08)
                CubicKeyframe(-height, duration: 0.16)
                SpringKeyframe(0, duration: 0.45, spring: .bouncy)
            }
            KeyframeTrack(\.angle) {
                LinearKeyframe(0, duration: delay + 0.08)
                CubicKeyframe(-tilt, duration: 0.1)
                CubicKeyframe(tilt, duration: 0.14)
                SpringKeyframe(0, duration: 0.5, spring: .bouncy(extraBounce: 0.25))
            }
        }
    }
}

extension View {
    func floating(_ seed: Int) -> some View { modifier(Floating(seed: seed)) }
    func hop(_ trigger: Int, height: CGFloat = 8, tilt: Double = 0, delay: Double = 0) -> some View {
        modifier(Hop(trigger: trigger, height: height, tilt: tilt, delay: delay))
    }
}

/// A plain button that gives a little when pressed.
struct Press: ButtonStyle {
    var scale: CGFloat = 0.9
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(duration: 0.3, bounce: 0.5), value: configuration.isPressed)
    }
}

/// A tick that can be drawn on with `trim`.
struct CheckShape: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.minX + r.width * 0.12, y: r.minY + r.height * 0.55))
        path.addLine(to: CGPoint(x: r.minX + r.width * 0.39, y: r.minY + r.height * 0.82))
        path.addLine(to: CGPoint(x: r.minX + r.width * 0.90, y: r.minY + r.height * 0.22))
        return path
    }
}
