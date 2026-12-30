import MapKit
import SwiftUI

/// The second side of the Workouts page.
struct RunsTab: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @ObservedObject private var engine = RunEngine.shared
    @AppStorage("run.kind") private var kind = RunKind.run
    @AppStorage("run.treadmill") private var treadmill = false
    @State private var open: RunLog?
    @State private var all = false

    private var miles: Bool { store.settings.miles }
    private var runs: [RunLog] { store.data.runs.sorted { $0.start > $1.start } }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            start
            week
            history
        }
        .sheet(item: $open) { RunDetail(log: $0).styled(store) }
    }

    @ViewBuilder private var start: some View {
        if let live = engine.live {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text(live.isPaused ? "Paused" : "In progress").font(.subheadline.weight(.medium))
                    Text(live.kind.label).font(.system(size: 26, weight: .bold))
                    Text("\(Runs.distance(live.meters, miles: miles)) \(Runs.unit(miles))")
                }
                Button { engine.showing = true } label: { Label { Text("Open") } icon: { Icon(live.kind.icon, size: 20) } }
                    .buttonStyle(FlatButton())
            }
        } else {
            VStack(spacing: 10) {
                Choices(options: RunKind.allCases.map { ($0, $0.label) }, value: $kind)
                Choices(options: [(false, "Outside"), (true, "Treadmill")], value: $treadmill)
                Button { engine.start(kind, treadmill: treadmill) } label: {
                    Label { Text(kind == .run ? "Start run" : "Start walk") } icon: { Icon(kind.icon, size: 22) }
                }
                .buttonStyle(FlatButton(height: 50))
                .padding(.top, 4)
                if treadmill {
                    Text("Keep the phone on you, not on the treadmill. Your steps are what it counts.")
                        .font(.footnote).foregroundStyle(theme.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var week: some View {
        let days = Day.last(7, to: store.now).map { date in
            let key = Day.key(date)
            return (date, runs.filter { Day.key($0.start) == key }.reduce(0) { $0 + $1.meters })
        }
        let total = days.reduce(0) { $0 + $1.1 }, top = max(2000, days.map(\.1).max() ?? 0)
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Last 7 days", detail: total == 0 ? nil : "\(Runs.distance(total, miles: miles)) \(Runs.unit(miles))")
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(days, id: \.0) { date, meters in
                    VStack(spacing: 6) {
                        Text(meters > 0 ? String(format: "%.1f", meters / (miles ? Runs.mile : 1000)) : " ").font(.caption2).foregroundStyle(theme.secondary)
                        if meters > 0 {
                            RoundedRectangle(cornerRadius: 10).fill(theme.highlight)
                                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth) }
                                .frame(height: max(20, 76 * meters / top))
                        } else {
                            Capsule().fill(theme.divider).frame(height: 6)
                        }
                        Text(Day.letters[Day.weekday(date) - 1]).font(.footnote).foregroundStyle(theme.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Day.names[Day.weekday(date) - 1]), \(Runs.distance(meters, miles: miles)) \(Runs.unit(miles))")
                }
            }
        }
    }

    private var history: some View {
        let shown = all ? runs : Array(runs.prefix(10))
        return VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: "Runs and walks", detail: runs.isEmpty ? nil : "\(runs.count)")
            if runs.isEmpty { Text("Your first one shows up here, with its map.").foregroundStyle(theme.secondary) }
            ForEach(shown) { log in
                Button { open = log } label: {
                    HStack(spacing: 14) {
                        Icon(log.treadmill ? "treadmill" : log.kind.icon, size: 26).foregroundStyle(theme.listIcon)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(log.name).font(.headline)
                            Text(log.start.formatted(.dateTime.weekday().month().day())).font(.footnote).foregroundStyle(theme.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(Runs.distance(log.meters, miles: miles)) \(Runs.unit(miles))").font(.headline)
                            Text("\(Runs.time(log.seconds)), \(Runs.paceText(log.pace(miles: miles))) /\(Runs.unit(miles))")
                                .font(.footnote).monospacedDigit().foregroundStyle(theme.secondary)
                        }
                    }
                    .frame(minHeight: 54).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if log.id != shown.last?.id { Line() }
            }
            if runs.count > shown.count {
                Button("Show all \(runs.count)") { withAnimation { all = true } }.buttonStyle(FlatButton(quiet: true, height: 42)).padding(.top, 8)
            }
        }
    }
}

// MARK: The route

/// The line on the map: lilac's deeper purple on white, so it shows on parks, roads and water.
enum RouteLook {
    static let line = Color(hex: 0x6A3DE8)
    static let start = Color(hex: 0xD2FF52)
    static let ink = Color(hex: 0x211A33)

    static func parts(_ points: [RoutePoint]) -> [[CLLocationCoordinate2D]] {
        var out: [[CLLocationCoordinate2D]] = [], last: Int?
        for p in points {
            if p.part != last { out.append([]); last = p.part }
            out[out.count - 1].append(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon))
        }
        return out.filter { $0.count > 1 }
    }

    /// The area to show, with some room around the line.
    static func area(_ points: [RoutePoint], bottom: Double = 0) -> MKMapRect {
        var box = MKMapRect.null
        for p in points { box = box.union(MKMapRect(origin: MKMapPoint(CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)), size: MKMapSize(width: 0, height: 0))) }
        guard let first = points.first else { return .world }
        let least = 500 * MKMapPointsPerMeterAtLatitude(first.lat), side = max(least, box.width, box.height) * 1.35
        // `bottom` is the share of the picture that's covered by numbers.
        let whole = side / (1 - bottom)
        return MKMapRect(x: box.midX - whole / 2, y: box.midY - side / 2, width: whole, height: whole)
    }

    static func dot(_ color: Color, size: CGFloat = 16) -> some View {
        Circle().fill(color).overlay { Circle().strokeBorder(.white, lineWidth: size * 0.19) }
            .frame(width: size, height: size).shadow(color: .black.opacity(0.25), radius: 1.5)
    }
}

struct RouteMap: View {
    var points: [RoutePoint]
    /// Follows you, instead of showing the finished line.
    var following = false
    @State private var camera = MapCameraPosition.automatic

    var body: some View {
        let parts = RouteLook.parts(points)
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(parts.indices, id: \.self) { i in
                MapPolyline(coordinates: parts[i]).stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            }
            ForEach(parts.indices, id: \.self) { i in
                MapPolyline(coordinates: parts[i]).stroke(RouteLook.line, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let first = points.first {
                Annotation("Start", coordinate: CLLocationCoordinate2D(latitude: first.lat, longitude: first.lon)) { RouteLook.dot(RouteLook.start) }
                    .annotationTitles(.hidden)
            }
            if let last = points.last, points.count > 1 {
                Annotation(following ? "You" : "Finish", coordinate: CLLocationCoordinate2D(latitude: last.lat, longitude: last.lon)) {
                    RouteLook.dot(following ? RouteLook.line : RouteLook.ink, size: following ? 20 : 16)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .onAppear { aim() }
        .onChange(of: points.count) { _, _ in if following { withAnimation(.linear(duration: 0.8)) { aim() } } }
    }

    private func aim() {
        guard let last = points.last else { return camera = .userLocation(fallback: .automatic) }
        camera = following ? .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: last.lat, longitude: last.lon), distance: 1100))
            : .rect(RouteLook.area(points))
    }
}

// MARK: While it's going

struct RunScreen: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @ObservedObject private var engine = RunEngine.shared
    @State private var ending = false

    private var miles: Bool { store.settings.miles }

    var body: some View {
        Group {
            if let log = engine.finished { RunDetail(log: log, fresh: true) { engine.showing = false; engine.finished = nil } }
            else if let run = engine.live { going(run) }
            else { Color.clear.onAppear { engine.showing = false } }
        }
        .background(theme.background.ignoresSafeArea())
    }

    private func going(_ run: LiveRun) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button { engine.showing = false } label: { Icon("down", size: 24).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(Press()).accessibilityLabel("Close, keeps it going")
                Spacer()
                Text(run.isPaused ? "Paused" : run.kind.label).font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            if run.treadmill {
                Spacer()
                Icon("treadmill", size: 84).foregroundStyle(theme.listIcon)
            } else {
                RouteMap(points: run.points, following: true)
                    .overlay(alignment: .top) { notice }
            }
            if run.treadmill { notice.padding(.top, 20) }
            TimelineView(.periodic(from: .now, by: 1)) { context in numbers(run, run.seconds(at: context.date)) }
                .padding(.horizontal, 20).padding(.top, 22)
            if run.treadmill { Spacer() }
            HStack(spacing: 12) {
                Button { Task { await engine.toggle() } } label: {
                    Label { Text(run.isPaused ? "Resume" : "Pause") } icon: { Icon(run.isPaused ? "play" : "pause", size: 20) }
                }
                .buttonStyle(FlatButton(quiet: !run.isPaused, height: 54))
                Button { ending = true } label: { Label { Text("Finish") } icon: { Icon("flag", size: 20) } }
                    .buttonStyle(FlatButton(quiet: run.isPaused, height: 54))
            }
            .padding(20)
        }
        .confirmationDialog("Finish this \(run.kind.label.lowercased())?", isPresented: $ending, titleVisibility: .visible) {
            Button("Finish and save") { Task { await engine.finish() } }
            Button("Discard", role: .destructive) { engine.discard() }
            Button("Keep going", role: .cancel) {}
        }
    }

    private func numbers(_ run: LiveRun, _ seconds: Double) -> some View {
        VStack(spacing: 18) {
            VStack(spacing: 0) {
                Text(Runs.distance(run.meters, miles: miles)).font(.system(size: 68, weight: .bold)).monospacedDigit()
                Text(miles ? "miles" : "kilometres").foregroundStyle(theme.secondary)
            }
            .accessibilityElement(children: .combine)
            HStack {
                number(Runs.time(seconds), "Time")
                number(Runs.paceText(Runs.pace(meters: run.meters, seconds: seconds, miles: miles)), "Pace /\(Runs.unit(miles))")
                number(run.steps.formatted(), "Steps")
            }
        }
    }

    private func number(_ value: String, _ name: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(name).font(.footnote).foregroundStyle(theme.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var notice: some View {
        let text: String? = switch engine.signal {
        case .good: nil
        case .searching: "Finding you. It helps to be outside, away from tall buildings."
        case .weak: "The GPS signal is weak here, so the distance may lag."
        case .blocked: "Trackr can't see your location, so there's no map or distance."
        case .rough: "Precise Location is off for Trackr, so it can't measure your distance."
        case .noSteps: "Steps are off for Trackr, so it can't work out your distance."
        }
        if let text {
            VStack(spacing: 10) {
                Text(text).font(.subheadline).multilineTextAlignment(.center)
                if [.blocked, .rough, .noSteps].contains(engine.signal) {
                    Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                        .buttonStyle(FlatButton(height: 40)).frame(width: 160)
                }
            }
            .padding(14)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(theme.outline, lineWidth: outlineWidth) }
            .padding(14)
        }
    }
}

// MARK: Afterwards

struct RunDetail: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var log: RunLog
    var fresh = false
    var close: (() -> Void)?
    @State private var points: [RoutePoint] = []
    @State private var sharing = false
    @State private var deleting = false
    @State private var said = 0.0
    @State private var asked = false

    /// The saved one, so a corrected distance shows right away.
    private var now: RunLog { store.data.runs.first { $0.id == log.id } ?? log }
    private var miles: Bool { store.settings.miles }
    private func leave() { if let close { close() } else { dismiss() } }

    var body: some View {
        VStack(spacing: 0) {
            SheetBar(title: now.name, close: leave)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if points.count > 1 {
                        RouteMap(points: points)
                            .frame(height: 280)
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                    }
                    numbers
                    if now.treadmill { treadmill }
                    Button { sharing = true } label: { Label { Text("Share") } icon: { Icon("share", size: 20) } }
                        .buttonStyle(FlatButton())
                    splits
                    Button("Delete this \(now.kind.label.lowercased())", role: .destructive) { deleting = true }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(theme.background.ignoresSafeArea())
        .onAppear { points = Routes.load(log.id); if now.treadmill && Demo.on { points = [] } }
        .sheet(isPresented: $sharing) { RunShare(log: now, points: points).styled(store) }
        .confirmationDialog("Delete this \(now.kind.label.lowercased()) and its map?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { let old = now; leave(); RunEngine.shared.delete(old) }
        }
    }

    private var numbers: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Runs.distance(now.meters, miles: miles)) \(Runs.unit(miles))").font(.system(size: 40, weight: .bold))
                Text(now.start.formatted(.dateTime.weekday(.wide).month().day().hour().minute())).foregroundStyle(theme.secondary)
            }
            HStack(alignment: .top) {
                number(Runs.time(now.seconds), "Time")
                number(Runs.paceText(now.pace(miles: miles)), "Pace /\(Runs.unit(miles))")
                number(now.steps.formatted(), "Steps")
                number(now.calories.formatted(), "Cals")
            }
            if store.data.weights.isEmpty {
                Text("Calories are worked out for 75 kg. Add your weight on Nutrition to make them yours.").font(.footnote).foregroundStyle(theme.secondary)
            }
        }
    }

    private func number(_ value: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(name).font(.footnote).foregroundStyle(theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var treadmill: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What did the treadmill say?").font(.headline)
            HStack(spacing: 10) {
                NumberField(value: $said).modifier(NumberBox(width: 96)).accessibilityLabel("Treadmill distance")
                Text(Runs.unit(miles)).foregroundStyle(theme.secondary)
                Button("Use this") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    RunEngine.shared.correct(now, to: said * (miles ? Runs.mile : 1000))
                    withAnimation { asked = true }
                }
                .buttonStyle(FlatButton(quiet: true, height: 40)).disabled(said <= 0).opacity(said <= 0 ? 0.5 : 1)
            }
            Text(asked ? "Fixed, and the next one will start from your stride." : "Your phone guessed this from your steps. Typing the real distance fixes it, and makes the next guess closer.")
                .font(.footnote).foregroundStyle(theme.secondary)
        }
    }

    @ViewBuilder private var splits: some View {
        let list = now.splits(miles: miles), unit = miles ? Runs.mile : 1000
        if !list.isEmpty {
            let paces = list.map { $0.seconds / $0.meters * unit }
            let slow = paces.max() ?? 1
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(title: "Splits", detail: "per \(Runs.unit(miles))")
                ForEach(list.indices, id: \.self) { i in
                    let whole = list[i].meters >= unit - 1
                    HStack(spacing: 12) {
                        Text(whole ? "\(list[i].number)" : Runs.distance(list[i].meters, miles: miles)).font(.headline).frame(width: 44, alignment: .leading)
                        GeometryReader { box in
                            // The longer the bar, the faster it was.
                            Capsule().fill(theme.highlight)
                                .overlay { Capsule().strokeBorder(theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth) }
                                .frame(width: max(18, box.size.width * min(1, 0.55 * slow / max(1, paces[i]))))
                        }
                        .frame(height: 18)
                        Text(Runs.paceText(paces[i])).font(.headline).monospacedDigit().frame(width: 64, alignment: .trailing)
                    }
                    .frame(minHeight: 36)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
