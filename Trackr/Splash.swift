import SwiftUI

/// The app icon drawing itself when Trackr opens, then its name, then the app fades in. It starts on the launch screen's lilac, so there's no jump.
/// It plays once each time the app starts, not when you come back to it.
struct Splash: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var start: Date? = nil
    @State private var gone = false

    var body: some View {
        if !gone {
            TimelineView(.animation) { timeline in
                let time = Demo.splash ?? start.map { timeline.date.timeIntervalSince($0) / SplashFrame.pace } ?? 0
                // Without motion, the finished logo just shows for a moment.
                let frame = SplashFrame(time: still && Demo.splash == nil ? SplashFrame.settled : time)
                Canvas { context, size in frame.draw(in: context, size: size) }
                    .opacity(1 - frame.fade)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
            .task {
                guard Demo.splash == nil else { return }
                start = Date()
                try? await Task.sleep(for: .seconds(still ? 0.7 : SplashFrame.length * SplashFrame.pace))
                withAnimation(still ? .easeOut(duration: 0.25) : nil) { gone = true }
            }
        }
    }
}

/// One moment of the animation, worked out from the time alone. Sizes are the icon's own, out of 1024.
struct SplashFrame {
    /// Real seconds for each second below. Higher is slower.
    static let pace = 1.35
    static let length = 1.95
    static let settled = 1.4
    var time: Double

    /// How far along something is between two moments, from 0 to 1.
    private func part(_ from: Double, _ to: Double) -> Double { min(1, max(0, (time - from) / (to - from))) }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func easeInOut(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }

    var ring: Double { easeInOut(part(0.05, 0.55)) }
    var fill: Double { easeOut(part(0.40, 0.68)) }
    var check: Double { easeOut(part(0.60, 0.84)) }
    var scale: Double { 1 + 0.08 * sin(.pi * part(0.74, 0.98)) }
    /// The name sliding out from under the logo.
    var name: Double { easeOut(part(0.88, 1.24)) }
    /// The app coming through.
    var fade: Double { easeInOut(part(1.60, 1.95)) }

    func draw(in context: GraphicsContext, size: CGSize) {
        let lilac = Color(hex: 0xC9B3FF), lemon = Color(hex: 0xD2FF52), ink = Color(hex: 0x211A33)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(lilac))

        // The logo starts in the middle and moves up a little to make room for the name.
        let middle = size.height / 2 - 29 * name
        if name > 0 {
            var word = context
            // Nothing shows above the bottom of the logo, so the name seems to come from behind it.
            word.clip(to: Path(CGRect(x: 0, y: middle + 52, width: size.width, height: size.height)))
            word.opacity = min(1, name * 1.5)
            word.draw(Text("Trackr.").font(.system(size: 34, weight: .bold)).kerning(-0.8).foregroundStyle(ink),
                      at: CGPoint(x: size.width / 2, y: middle + 30 + 58 * name))
        }

        // The logo is 104 points across, a little bigger than the icon on the Home Screen.
        var logo = context
        logo.translateBy(x: size.width / 2, y: middle)
        logo.scaleBy(x: scale * 104 / 624, y: scale * 104 / 624)
        if fill > 0 {
            let r = 290 * fill
            logo.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .color(lemon))
        }
        if ring > 0 {
            let circle = Path { $0.addArc(center: .zero, radius: 290, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * ring), clockwise: false) }
            logo.stroke(circle, with: .color(ink), style: StrokeStyle(lineWidth: 44, lineCap: .round))
        }
        if check > 0 {
            let tick = Path {
                $0.move(to: CGPoint(x: -120, y: 12))
                $0.addLine(to: CGPoint(x: -36, y: 96))
                $0.addLine(to: CGPoint(x: 128, y: -94))
            }
            logo.stroke(tick.trimmedPath(from: 0, to: check), with: .color(ink), style: StrokeStyle(lineWidth: 60, lineCap: .round, lineJoin: .round))
        }
    }
}
