import SwiftUI

struct NutritionView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var food: FoodEntry? = nil
    @State private var shown: DayRow? = nil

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
            if share > 0 {
                Circle().inset(by: 9.1).trim(from: 0, to: share)
                    .stroke(theme.actionOutline, style: StrokeStyle(lineWidth: 18.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().inset(by: 9.1).trim(from: 0, to: share)
                    .stroke(theme.action, style: StrokeStyle(lineWidth: 15, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text(eaten, format: .number).font(.system(size: 34, weight: .bold))
                Text("of \(goal.formatted()) Cals").font(.subheadline).foregroundStyle(theme.secondary)
            }
            .accessibilityElement(children: .combine)
            ForEach(Array(recent.enumerated()), id: \.element.id) { index, entry in
                let spot = Self.spots[index]
                Button { food = entry } label: {
                    Icon(entry.kind.icon, size: 56).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(entry.name), \(entry.calories) calories")
                .offset(x: spot.x * 255, y: spot.y * 255)
            }
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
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
        VStack(spacing: 0) {
            Button { shown = dose } label: { Icon("pill", size: 54).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("Medicine at \(Day.time(dose.minutes ?? 0))")
                .accessibilityHint("Shows which medicine it is")
                .popover(isPresented: isShown(dose)) { details(dose) }
            Button {
                withAnimation(.snappy) { store.toggle(dose) }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } label: {
                Icon("check-bold", size: 26)
                    .foregroundStyle(dose.isDone ? theme.taken : theme.notTaken)
                    .frame(width: 60, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dose.isDone ? "Taken" : "Not taken yet")
            .accessibilityHint("Logs it as taken")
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
                Button { withAnimation(.snappy) { store.tapCup(i) } } label: {
                    Drop(full: i < store.cups)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cup \(i + 1), \(i < store.cups ? "full" : "empty")")
            }
        }
    }
}

struct Drop: View {
    @Environment(\.theme) private var theme
    var full: Bool
    var body: some View {
        ZStack {
            if full { DropShape().fill(theme.water) }
            DropShape().stroke(full ? theme.water : theme.outline, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .frame(width: 20, height: 25)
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
