import SwiftUI

/// The pill bottle on Nutrition, drawn in the theme's colours.
struct PillBottle: View {
    @Environment(\.theme) private var theme
    var height: CGFloat = 90

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.height / 76, y: size.height / 76)
            let line = StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
            func ink(_ path: Path) { context.stroke(path, with: .color(theme.ink), style: line) }

            var bottle = Path()
            bottle.move(to: CGPoint(x: 12, y: 19))
            bottle.addLine(to: CGPoint(x: 12, y: 22.5))
            bottle.addCurve(to: CGPoint(x: 6, y: 33.5), control1: CGPoint(x: 12, y: 25.1), control2: CGPoint(x: 6, y: 27.5))
            bottle.addArc(tangent1End: CGPoint(x: 6, y: 72), tangent2End: CGPoint(x: 13, y: 72), radius: 7)
            bottle.addArc(tangent1End: CGPoint(x: 46, y: 72), tangent2End: CGPoint(x: 46, y: 65), radius: 7)
            bottle.addLine(to: CGPoint(x: 46, y: 33.5))
            bottle.addCurve(to: CGPoint(x: 40, y: 22.5), control1: CGPoint(x: 46, y: 27.5), control2: CGPoint(x: 40, y: 25.1))
            bottle.addLine(to: CGPoint(x: 40, y: 19))
            context.fill(bottle, with: .color(theme.surface))

            var label = Path()
            label.move(to: CGPoint(x: 6, y: 37))
            label.addArc(tangent1End: CGPoint(x: 30, y: 37), tangent2End: CGPoint(x: 30, y: 40), radius: 3)
            label.addArc(tangent1End: CGPoint(x: 30, y: 57), tangent2End: CGPoint(x: 27, y: 57), radius: 3)
            label.addLine(to: CGPoint(x: 6, y: 57))
            context.fill(label, with: .color(theme.highlight))
            ink(label)
            ink(bottle)

            let cap = Path(roundedRect: CGRect(x: 7, y: 4, width: 38, height: 15), cornerRadius: 4.5)
            context.fill(cap, with: .color(theme.surface))
            ink(cap)
            for x in [16.5, 26, 35.5] { ink(Path { $0.move(to: CGPoint(x: x, y: 9.5)); $0.addLine(to: CGPoint(x: x, y: 13.5)) }) }

            for (x, y, turn) in [(38.0, 57.0, -52.0), (51, 67, 0)] {
                var pill = context
                pill.translateBy(x: x, y: y)
                pill.rotate(by: .degrees(turn))
                let shape = Path(roundedRect: CGRect(x: -11.5, y: -6, width: 23, height: 12), cornerRadius: 6)
                // A gap in the background's colour, so it reads as being in front.
                pill.stroke(shape, with: .color(theme.background), lineWidth: 9)
                pill.fill(shape, with: .color(theme.background))
                var half = pill
                half.clip(to: Path(CGRect(x: -12, y: -7, width: 12, height: 14)))
                half.fill(shape, with: .color(theme.ink))
                pill.stroke(shape, with: .color(theme.ink), style: line)
            }
        }
        .frame(width: height * 66 / 76, height: height)
        .accessibilityHidden(true)
    }
}

/// A water bottle that fills to `level`, from 0 to 1, with a small wave as it rises.
struct WaterBottle: View {
    @Environment(\.theme) private var theme
    var level: Double
    var height: CGFloat = 90

    var body: some View {
        let full = min(1, max(0, level)), line = 3.4 * height / 76
        ZStack {
            WaterBottleShape().fill(theme.surface)
            WaterShape(level: full, phase: full * 5)
                .fill(theme.water)
                .clipShape(WaterBottleShape())
                .animation(.spring(duration: 1.3, bounce: 0.22), value: full)
            WaterBottleShape().stroke(theme.ink, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
            RoundedRectangle(cornerRadius: 3.5 * height / 76)
                .fill(theme.surface)
                .stroke(theme.ink, style: StrokeStyle(lineWidth: line, lineJoin: .round))
                .frame(width: 21 * height / 76, height: 11 * height / 76)
                .position(x: 23 * height / 76, y: 9.5 * height / 76)
        }
        .frame(width: height * 46 / 76, height: height)
        .accessibilityHidden(true)
    }
}

struct WaterBottleShape: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.height / 76
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        return Path { path in
            path.move(to: p(15, 15))
            path.addLine(to: p(15, 19.5))
            path.addCurve(to: p(7, 32.5), control1: p(15, 23), control2: p(7, 25.5))
            path.addCurve(to: p(9, 41), control1: p(7, 36.1), control2: p(9, 37.5))
            path.addCurve(to: p(7, 50), control1: p(9, 44.5), control2: p(7, 46))
            path.addArc(tangent1End: p(7, 72), tangent2End: p(14, 72), radius: 7 * s)
            path.addArc(tangent1End: p(39, 72), tangent2End: p(39, 65), radius: 7 * s)
            path.addLine(to: p(39, 50))
            path.addCurve(to: p(37, 41), control1: p(39, 46), control2: p(37, 44.5))
            path.addCurve(to: p(39, 32.5), control1: p(37, 37.5), control2: p(39, 36.1))
            path.addCurve(to: p(31, 19.5), control1: p(39, 25.5), control2: p(31, 23))
            path.addLine(to: p(31, 15))
            path.closeSubpath()
        }
    }
}

struct WaterShape: Shape {
    var level: Double
    /// How far the wave has rolled. It only moves while the level does.
    var phase: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, phase) }
        set { level = newValue.first; phase = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        guard level > 0.001 else { return Path() }
        let s = r.height / 76
        // Full reaches the neck, with nothing left to ripple.
        let top = 72 - min(1.02, level) * 57.5, swell = 1.7 * min(1, (1.02 - min(1.02, level)) * 12)
        return Path { path in
            path.move(to: CGPoint(x: r.minX, y: r.maxY))
            for x in stride(from: 0.0, through: 46, by: 1) {
                path.addLine(to: CGPoint(x: r.minX + x * s, y: r.minY + (top + sin(x / 32 * 2 * .pi + phase * 2 * .pi) * swell) * s))
            }
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            path.closeSubpath()
        }
    }
}

// MARK: Medication

/// Every medicine with its times. Tick a time to log it, tap a medicine to change it.
struct MedicationSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var editing: Medicine?
    @State private var deleting: Medicine?
    @State private var adding = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Medication") { Color.clear }
            ScrollView {
                VStack(spacing: 0) {
                    if store.data.medicines.isEmpty {
                        VStack(spacing: 14) {
                            PillBottle(height: 110)
                            Text("Nothing here yet. Add what you take and when, and tick it off each day.")
                                .foregroundStyle(theme.secondary).multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 24)
                    }
                    ForEach(store.data.medicines) { medicine in
                        row(medicine)
                        if medicine.id != store.data.medicines.last?.id { Line() }
                    }
                    Button { adding = true } label: { Label { Text("Add a medicine") } icon: { Icon("plus", size: 18) } }
                        .buttonStyle(FlatButton(quiet: !store.data.medicines.isEmpty)).padding(.top, 20)
                }
                .padding(20)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .sheet(item: $editing) { MedicineSheet(medicine: $0).styled(store) }
        .sheet(isPresented: $adding) { MedicineSheet(medicine: Medicine(), showsList: false).styled(store) }
        .deletes($deleting, store)
    }

    private func row(_ medicine: Medicine) -> some View {
        let doses = store.doses.filter { $0.source == .medicine(medicine.id) }
        return HStack(spacing: 16) {
            Button { editing = medicine } label: {
                VStack(spacing: 6) {
                    Icon("pill", size: 52).foregroundStyle(theme.ink)
                    Text(medicine.name).font(.headline).multilineTextAlignment(.center)
                    if !medicine.dose.isEmpty { Text(medicine.dose).font(.footnote).foregroundStyle(theme.secondary).multilineTextAlignment(.center) }
                }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel([medicine.name, medicine.dose].filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityHint("Changes the dose or times")
            .contextMenu {
                Button("Edit dose and times") { editing = medicine }
                Button("Delete", role: .destructive) { deleting = medicine }
            }
            VStack(spacing: 6) {
                ForEach(doses) { dose in
                    let time = Day.time(dose.minutes ?? 0)
                    Button {
                        store.toggle(dose)
                        UIImpactFeedbackGenerator(style: dose.isDone ? .light : .medium).impactOccurred()
                    } label: {
                        HStack(spacing: 8) {
                            Text(time).font(.headline).monospacedDigit().lineLimit(1)
                                .frame(width: 112, height: 40)
                                .background(theme.surface, in: RoundedRectangle(cornerRadius: 14))
                                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                            Tick(on: dose.isDone)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Press(scale: 0.96))
                    .accessibilityLabel("\(medicine.name) at \(time)").accessibilityValue(dose.isDone ? "Taken" : "Not taken yet")
                }
            }
            Menu {
                Button("Edit") { editing = medicine }
                Button("Delete", role: .destructive) { deleting = medicine }
            } label: { Icon("dots", size: 20).frame(width: 30, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Options for \(medicine.name)")
        }
        .padding(.vertical, 18)
    }
}

// MARK: Water

struct WaterSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    var day: String
    /// Nothing until you type it or pick one.
    @State private var amount = 0.0
    @State private var emptying = false

    private var total: Double { store.data.water(on: day) }
    private var goal: Double { Double(max(1, store.settings.waterTarget)) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Log water") { Color.clear }
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 14) {
                        WaterBottle(level: total / goal, height: 130)
                        Text(Water.progress(total, of: goal)).font(.title.bold()).contentTransition(.numericText(value: total))
                            .accessibilityLabel("\(Water.text(total)) of \(Water.text(goal))")
                    }
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Text("Amount").font(.headline)
                            Spacer()
                            NumberField(value: $amount, decimals: false).modifier(NumberBox(width: 96)).accessibilityLabel("Amount")
                            Text("ml").foregroundStyle(theme.secondary)
                        }
                        Choices(options: [(250.0, "250 ml"), (500.0, "500 ml")], value: $amount)
                    }
                    VStack(spacing: 10) {
                        Button("Log water") { log() }
                            .buttonStyle(FlatButton()).disabled(amount < 1).opacity(amount < 1 ? 0.5 : 1)
                        if total > 0 {
                            Button("Empty it") { emptying = true }.buttonStyle(FlatButton(quiet: true, height: 44))
                                .confirmationDialog("Empty the bottle?", isPresented: $emptying, titleVisibility: .visible) {
                                    Button("Empty it", role: .destructive) { withAnimation(.snappy) { store.data.waterLog[day] = nil } }
                                } message: { Text("This removes the \(Water.text(total)) logged for this day.") }
                        }
                    }
                    if let sips = store.data.waterLog[day], !sips.isEmpty { list(sips) }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private func log() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let before = total
        withAnimation(.snappy) { store.data.waterLog[day, default: []].append(Sip(ml: amount, at: day == store.today ? Date() : nil)) }
        if before < goal && total >= goal { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        else { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        amount = 0
    }

    private func list(_ sips: [Sip]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Logged")
            ForEach(sips.reversed()) { sip in
                HStack {
                    Text(Water.text(sip.ml)).font(.headline)
                    Spacer()
                    if let at = sip.at { Text(at.formatted(date: .omitted, time: .shortened)).foregroundStyle(theme.secondary) }
                    Button { withAnimation(.snappy) { store.data.waterLog[day]?.removeAll { $0.id == sip.id } } } label: {
                        Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Remove \(Water.text(sip.ml))")
                }
                .frame(minHeight: 46)
                if sip.id != sips.first?.id { Line() }
            }
        }
    }
}
