import SwiftUI

struct NutritionView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var food: FoodEntry? = nil
    @State private var shown: DayRow? = nil
    @State private var filled = 0.0
    @State private var cupsBefore = 0
    @State private var goalHits = 0

    var body: some View {
        Page {
            PageTitle(title: "Nutrition")
            if store.settings.showNutrition {
                ring
                macros
            }
            if store.settings.showMedicine { medicine }
            if store.settings.showWater { water }
        }
        .sheet(item: $food) { entry in FoodSheet(entry: entry).styled(store) }
    }

    // MARK: Calories

    /// Where logged food sits around the ring, starting with the four spots from the design.
    private static let spots: [CGPoint] = [
        CGPoint(x: -0.40, y: -0.47), CGPoint(x: 0.40, y: -0.47), CGPoint(x: -0.61, y: 0.06), CGPoint(x: 0.54, y: 0.31),
        CGPoint(x: -0.44, y: 0.47), CGPoint(x: 0.61, y: -0.10), CGPoint(x: 0.0, y: -0.55), CGPoint(x: 0.12, y: 0.55)
    ]

    private var ring: some View {
        let eaten = store.total(\.calories)
        let goal = max(1, store.settings.calorieGoal)
        let share = min(1, Double(eaten) / Double(goal))
        let recent = Array(store.foodsToday.suffix(Self.spots.count))
        let size: CGFloat = 206

        return ZStack {
            Circle().strokeBorder(theme.outline, lineWidth: 18.2)
            Circle().strokeBorder(theme.surface, lineWidth: 15).padding(1.6)
            if filled > 0 {
                Circle().inset(by: 9.1).trim(from: 0, to: filled)
                    .stroke(theme.actionOutline, style: StrokeStyle(lineWidth: 18.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().inset(by: 9.1).trim(from: 0, to: filled)
                    .stroke(theme.action, style: StrokeStyle(lineWidth: 15, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text(eaten, format: .number).font(.system(size: 34, weight: .bold))
                    .contentTransition(.numericText(value: Double(eaten)))
                    .animation(.snappy, value: eaten)
                Text("of \(goal.formatted()) Cals").font(.subheadline).foregroundStyle(theme.secondary)
            }
            .accessibilityElement(children: .combine)
            ForEach(Array(recent.enumerated()), id: \.element.id) { index, entry in
                let spot = Self.spots[index]
                Button { food = entry } label: {
                    Icon(entry.kind.icon, size: 56).floating(index).contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .transition(.scale(scale: 0.2).combined(with: .opacity))
                .accessibilityLabel("\(entry.name), \(entry.calories) calories")
                .offset(x: spot.x * 255, y: spot.y * 255)
            }
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .animation(.spring(duration: 0.6, bounce: 0.5), value: recent.map(\.id))
        .onAppear { withAnimation(.spring(duration: 1, bounce: 0.2).delay(0.1)) { filled = share } }
        .onChange(of: share) { _, new in withAnimation(.spring(duration: 0.9, bounce: 0.25)) { filled = new } }
    }

    private var macros: some View {
        HStack(spacing: 20) {
            macro("Protein", store.total(\.protein), store.settings.proteinGoal, theme.macros[0])
            macro("Carbs", store.total(\.carbs), store.settings.carbsGoal, theme.macros[1])
            macro("Fat", store.total(\.fat), store.settings.fatGoal, theme.macros[2])
        }
    }

    private func macro(_ name: String, _ value: Int, _ goal: Int, _ color: Color) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.footnote).foregroundStyle(theme.secondary)
                Spacer(minLength: 2)
                Text("\(value) g").font(.subheadline.weight(.medium))
            }
            ProgressLine(value: Double(value) / Double(max(1, goal)), color: color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(value) of \(goal) grams")
    }

    // MARK: Medicine. The pill says what it is, the check logs it.

    @ViewBuilder private var medicine: some View {
        let doses = store.doses
        if !doses.isEmpty {
            // Rows of three, centred like the design.
            let starts = Array(stride(from: 0, to: doses.count, by: 3))
            VStack(spacing: 24) {
                ForEach(starts, id: \.self) { start in
                    HStack(spacing: 48) {
                        ForEach(doses[start..<min(start + 3, doses.count)]) { dose in pill(dose) }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private func pill(_ dose: DayRow) -> some View {
        PillDose(done: dose.isDone, time: Day.time(dose.minutes ?? 0), isShown: isShown(dose)) {
            shown = dose
        } log: {
            store.toggle(dose)
        } details: {
            details(dose)
        }
    }

    private func isShown(_ dose: DayRow) -> Binding<Bool> {
        Binding(get: { shown?.id == dose.id }, set: { if !$0 { shown = nil } })
    }

    private func details(_ dose: DayRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(dose.title).font(.headline)
            if !dose.note.isEmpty { Text(dose.note).font(.footnote) }
            Text(dose.doneAt.map { "Taken at " + $0.formatted(date: .omitted, time: .shortened) }
                 ?? "Due at " + Day.time(dose.minutes ?? 0))
                .font(.footnote)
                .foregroundStyle(theme.secondary)
        }
        .foregroundStyle(theme.ink)
        .padding(16)
        .presentationCompactAdaptation(.popover)
    }

    // MARK: Water

    private var water: some View {
        let count = min(12, max(store.settings.waterGoal, 1))
        return HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                Button { tapCup(i, of: count) } label: {
                    // Several at once fill one after the other.
                    Drop(full: i < store.cups, delay: Double(max(0, i - cupsBefore)) * 0.07, wave: goalHits, place: i)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(Press(scale: 0.8))
                .accessibilityLabel("Cup \(i + 1), \(i < store.cups ? "full" : "empty")")
            }
        }
    }

    private func tapCup(_ i: Int, of count: Int) {
        cupsBefore = store.cups
        store.tapCup(i)
        guard store.cups > cupsBefore else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        if store.cups >= count {
            goalHits += 1
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }
}

/// The pill says which medicine it is, the check under it logs it.
struct PillDose<Details: View>: View {
    @Environment(\.theme) private var theme
    var done: Bool
    var time: String
    @Binding var isShown: Bool
    var show: () -> Void
    var log: () -> Void
    @ViewBuilder var details: Details
    @State private var takes = 0

    var body: some View {
        VStack(spacing: 0) {
            Button(action: show) {
                Icon("pill", size: 54).hop(takes, height: 12, tilt: 16).contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel("Medicine at \(time)")
            .accessibilityHint("Shows which medicine it is")
            .popover(isPresented: $isShown) { details }
            Button {
                if !done { takes += 1 }
                log()
                UIImpactFeedbackGenerator(style: done ? .light : .medium).impactOccurred()
            } label: {
                ZStack {
                    CheckShape()
                        .stroke(theme.notTaken, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    CheckShape().trim(from: 0, to: done ? 1 : 0)
                        .stroke(theme.taken, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .opacity(done ? 1 : 0)
                        .animation(.spring(duration: 0.45, bounce: 0.2).delay(done ? 0.08 : 0), value: done)
                }
                .frame(width: 24, height: 20)
                .hop(takes, height: 4)
                .background { Burst(trigger: takes, color: theme.taken, radius: 32, dots: 10) }
                .frame(width: 60, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel(done ? "Taken" : "Not taken yet")
            .accessibilityHint("Logs it as taken")
        }
    }
}

struct Drop: View {
    @Environment(\.theme) private var theme
    var full: Bool
    var delay: Double = 0
    /// Goes up when the day's goal is reached, and every drop hops in a row.
    var wave = 0
    var place = 0
    @State private var fills = 0
    var body: some View {
        ZStack {
            DropShape().fill(theme.water)
                .mask(alignment: .bottom) { Rectangle().frame(height: full ? 25 : 0) }
            DropShape().stroke(full ? theme.water : theme.outline, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .frame(width: 20, height: 25)
        .animation(.spring(duration: 0.5, bounce: 0.1).delay(full ? delay : 0), value: full)
        .hop(fills, height: 7, delay: delay)
        .hop(wave, height: 12, delay: 0.45 + Double(place) * 0.06)
        .background { Burst(trigger: fills, color: theme.water, radius: 24, dots: 7) }
        .onChange(of: full) { _, now in if now { fills += 1 } }
    }
}

/// The same drop as the Akar icon, as a shape so it can be filled.
struct DropShape: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + (x - 4) / 16 * r.width, y: r.minY + (y - 2) / 20 * r.height)
        }
        var path = Path()
        path.move(to: p(12, 22))
        path.addCurve(to: p(4, 14), control1: p(7.58, 22), control2: p(4, 18.42))
        path.addCurve(to: p(9.09, 5.13), control1: p(4, 10.5), control2: p(6.71, 7.7))
        path.addLine(to: p(12, 2))
        path.addLine(to: p(14.91, 5.13))
        path.addCurve(to: p(20, 14), control1: p(17.29, 7.7), control2: p(20, 10.5))
        path.addCurve(to: p(12, 22), control1: p(20, 18.42), control2: p(16.42, 22))
        path.closeSubpath()
        return path
    }
}
