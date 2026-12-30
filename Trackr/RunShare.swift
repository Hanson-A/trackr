import MapKit
import PhotosUI
import SwiftUI

/// The square picture you share. It's laid out 360 across and saved three times as big.
struct RunCard: View {
    enum Third { case pace, calories }
    static let side: CGFloat = 360
    /// Where Apple puts its name on a map picture.
    static let credit = CGRect(x: 12, y: 332, width: 56, height: 19)

    var log: RunLog
    var miles: Bool
    var third: Third
    /// Your photo, or the map with the route already drawn on.
    var picture: UIImage?
    var isMap: Bool
    var credit: UIImage?
    var zoom: CGFloat = 1
    var shift: CGSize = .zero

    var body: some View {
        ZStack {
            Color(hex: 0x2A2733)
            if let picture {
                Image(uiImage: picture).resizable().scaledToFill()
                    .frame(width: Self.side, height: Self.side)
                    .scaleEffect(isMap ? 1 : zoom).offset(isMap ? .zero : shift)
            }
            // Dark enough at the bottom to read white on anything.
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(isMap ? 0.74 : 0.5), location: 0.78), .init(color: .black.opacity(0.78), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            // Apple's name stays readable on their map, in white like the rest.
            if isMap, let credit {
                Image(uiImage: credit).resizable().frame(width: Self.credit.width, height: Self.credit.height)
                    .position(x: Self.credit.midX, y: Self.credit.midY)
            }
            VStack {
                HStack { Spacer(); RunLogo(onMap: isMap) }.padding(14)
                Spacer()
                HStack(alignment: .top, spacing: 0) {
                    number("route", Runs.distance(log.meters, miles: miles), miles ? "DISTANCE (MI)" : "DISTANCE (KM)")
                    number("timer", Runs.time(log.seconds), "TIME")
                    if third == .pace { number("gauge", Runs.paceText(log.pace(miles: miles)), miles ? "PACE (MIN/MI)" : "PACE (MIN/KM)") }
                    else { number("fire", log.calories.formatted(), "CALORIES") }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, isMap ? 34 : 18)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .clipped()
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(.large)
    }

    private func number(_ icon: String, _ value: String, _ name: String) -> some View {
        VStack(spacing: 3) {
            Icon(icon, size: 23)
            Text(value).font(.system(size: 31, weight: .bold)).fontWidth(.condensed).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(name).font(.system(size: 9.5, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 2)
        .frame(maxWidth: .infinity)
    }
}

/// White on a photo. On the map it's a small lilac tag with the lemon tick.
struct RunLogo: View {
    var onMap: Bool
    private let lilac = Color(hex: 0xC9B3FF), lemon = Color(hex: 0xD2FF52), ink = Color(hex: 0x211A33)

    var body: some View {
        HStack(spacing: 5) {
            Canvas { context, size in
                let k = size.width / 624
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.scaleBy(x: k, y: k)
                let circle = Path(ellipseIn: CGRect(x: -290, y: -290, width: 580, height: 580))
                let tick = Path {
                    $0.move(to: CGPoint(x: -120, y: 12)); $0.addLine(to: CGPoint(x: -36, y: 96)); $0.addLine(to: CGPoint(x: 128, y: -94))
                }
                if onMap { context.fill(circle, with: .color(lemon)) }
                context.stroke(circle, with: .color(onMap ? ink : .white), lineWidth: onMap ? 44 : 56)
                context.stroke(tick, with: .color(onMap ? ink : .white), style: StrokeStyle(lineWidth: onMap ? 60 : 68, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 20, height: 20)
            Text("Trackr").font(.system(size: 15, weight: .bold)).kerning(-0.3)
        }
        .foregroundStyle(onMap ? ink : .white)
        .padding(.horizontal, onMap ? 9 : 0).padding(.vertical, onMap ? 5 : 0)
        .background { if onMap { Capsule().fill(lilac).overlay { Capsule().strokeBorder(ink, lineWidth: 1.4) } } }
        .shadow(color: .black.opacity(onMap ? 0 : 0.35), radius: 2)
    }
}

struct RunShare: View {
    private enum Style: Hashable { case photo, map }

    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var log: RunLog
    var points: [RoutePoint]

    @State private var style: Style
    @State private var third = RunCard.Third.pace
    @State private var photo: UIImage?
    @State private var chosen: PhotosPickerItem?
    @State private var map: UIImage?
    @State private var credit: UIImage?
    @State private var failed = false
    @AppStorage("run.hideEnds") private var hideEnds = true
    @State private var zoom: CGFloat = 1
    @State private var zoomed: CGFloat = 1
    @State private var shift = CGSize.zero
    @State private var shifted = CGSize.zero

    init(log: RunLog, points: [RoutePoint]) {
        self.log = log
        self.points = points
        _style = State(initialValue: points.count > 1 ? .map : .photo)
    }

    private var hasMap: Bool { points.count > 1 }
    private var card: RunCard {
        RunCard(log: log, miles: store.settings.miles, third: third, picture: style == .map ? map : photo, isMap: style == .map, credit: credit, zoom: zoom, shift: shift)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetBar(title: "Share") { dismiss() }
            ScrollView {
                VStack(spacing: 16) {
                    if hasMap { Choices(options: [(Style.map, "Route map"), (.photo, "My photo")], value: $style) }
                    preview
                    if style == .photo {
                        PhotosPicker(selection: $chosen, matching: .images) {
                            Label { Text(photo == nil ? "Choose a photo" : "Change photo") } icon: { Icon("photo", size: 20) }
                        }
                        .buttonStyle(FlatButton(quiet: photo != nil, height: 44))
                        if photo != nil { Text("Drag or pinch the photo to move it.").font(.footnote).foregroundStyle(theme.secondary) }
                    }
                    Choices(options: [(RunCard.Third.pace, "Pace"), (.calories, "Calories")], value: $third)
                    if style == .map {
                        VStack(alignment: .leading, spacing: 2) {
                            Toggle("Hide where it starts and ends", isOn: $hideEnds).font(.headline).frame(minHeight: 44)
                            Text("Leaves about 200 m off each end, so the picture doesn't show where you live.").font(.footnote).foregroundStyle(theme.secondary)
                        }
                    }
                    if style == .map ? map != nil : photo != nil {
                        Button { if let picture = render() { Sender.show(picture) } } label: { Label { Text("Share picture") } icon: { Icon("share", size: 20) } }
                            .buttonStyle(FlatButton())
                    }
                }
                .padding(20)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .task(id: hideEnds) { await draw() }
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: raw) {
                    // Big enough for the finished picture, and quick to drag around.
                    let k = min(1, 2200 / max(image.size.width, image.size.height, 1))
                    photo = await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * k, height: image.size.height * k)) ?? image
                    zoom = 1; zoomed = 1; shift = .zero; shifted = .zero
                }
                chosen = nil
            }
        }
    }

    private var preview: some View {
        GeometryReader { box in
            let k = box.size.width / RunCard.side
            card
                .overlay {
                    if style == .map, map == nil {
                        VStack(spacing: 8) {
                            if failed { Text("The map needs the internet.") } else { ProgressView().tint(.white) }
                        }
                        .font(.subheadline).foregroundStyle(.white).padding(.bottom, 60)
                    } else if style == .photo, photo == nil {
                        Text("Your photo goes here").font(.subheadline).foregroundStyle(.white).padding(.bottom, 60)
                    }
                }
                .scaleEffect(k, anchor: .topLeading)
                .gesture(style == .photo && photo != nil ? drag(k) : nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Preview of the picture")
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }

    private func drag(_ k: CGFloat) -> some Gesture {
        SimultaneousGesture(
            DragGesture().onChanged { shift = held(CGSize(width: shifted.width + $0.translation.width / k, height: shifted.height + $0.translation.height / k)) }
                .onEnded { _ in shifted = shift },
            MagnifyGesture().onChanged { zoom = min(4, max(1, zoomed * $0.magnification)); shift = held(shift) }
                .onEnded { _ in zoomed = zoom; shifted = shift })
    }

    /// Never past the edge of the photo.
    private func held(_ wanted: CGSize) -> CGSize {
        guard let size = photo?.size, size.width > 0, size.height > 0 else { return .zero }
        let fill = RunCard.side / min(size.width, size.height) * zoom
        let x = max(0, (size.width * fill - RunCard.side) / 2), y = max(0, (size.height * fill - RunCard.side) / 2)
        return CGSize(width: min(x, max(-x, wanted.width)), height: min(y, max(-y, wanted.height)))
    }

    private func render() -> UIImage? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// Apple's grey name, lifted off the map and made white. The light map behind it turns clear.
    private static func whiteName(on map: UIImage) -> UIImage? {
        let box = RunCard.credit, k = 3
        let width = Int(box.width) * k, height = Int(box.height) * k
        var gray = [UInt8](repeating: 255, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.translateBy(x: 0, y: CGFloat(height)); c.scaleBy(x: CGFloat(k), y: -CGFloat(k))
            UIGraphicsPushContext(c)
            map.draw(in: CGRect(x: -box.minX, y: -box.minY, width: RunCard.side, height: RunCard.side))
            UIGraphicsPopContext()
            return true
        }
        guard drawn else { return nil }
        // White, as strong as the spot was dark.
        var white = [UInt8](repeating: 0, count: width * height * 4)
        for i in gray.indices {
            let strength = UInt8(min(255, max(0, (165 - Int(gray[i])) * 5)))
            for part in 0..<4 { white[i * 4 + part] = strength }
        }
        guard let data = CGDataProvider(data: Data(white) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: image, scale: CGFloat(k), orientation: .up)
    }

    /// Asks Apple Maps for a picture of the area, then draws the route on it.
    private func draw() async {
        guard hasMap else { return }
        failed = false
        var line = hideEnds ? Runs.hidingEnds(points) : points
        // Too short to hide anything and still have a line.
        let hidden = hideEnds
        if line.count < 2 { line = hidden ? [] : points }
        let options = MKMapSnapshotter.Options()
        options.size = CGSize(width: RunCard.side, height: RunCard.side)
        options.traitCollection = UITraitCollection { $0.userInterfaceStyle = .light; $0.displayScale = 3 }
        let setup = MKStandardMapConfiguration()
        setup.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = setup
        options.mapRect = RouteLook.area(line.isEmpty ? points : line, bottom: 0.3)
        guard let shot = try? await MKMapSnapshotter(options: options).start() else { failed = map == nil; return }
        guard !Task.isCancelled else { return }
        credit = Self.whiteName(on: shot.image)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        map = UIGraphicsImageRenderer(size: options.size, format: format).image { context in
            shot.image.draw(at: .zero)
            let c = context.cgContext
            c.setLineCap(.round); c.setLineJoin(.round)
            for (color, width) in [(UIColor.white, 8.0), (UIColor(RouteLook.line), 5.0)] {
                c.setStrokeColor(color.cgColor); c.setLineWidth(width)
                for part in RouteLook.parts(line) { c.addLines(between: part.map(shot.point(for:))); c.strokePath() }
            }
            guard !hidden, let first = line.first, let last = line.last else { return }
            for (p, color) in [(first, UIColor(RouteLook.start)), (last, UIColor(RouteLook.ink))] {
                let at = shot.point(for: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon))
                c.setFillColor(UIColor.white.cgColor); c.fillEllipse(in: CGRect(x: at.x - 9, y: at.y - 9, width: 18, height: 18))
                c.setFillColor(color.cgColor); c.fillEllipse(in: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12))
            }
        }
    }
}

/// Apple's own share sheet, on top of whatever is open.
@MainActor private enum Sender {
    static func show(_ picture: UIImage) {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard var top = windows.first?.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let sheet = UIActivityViewController(activityItems: [picture], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        top.present(sheet, animated: true)
    }
}
