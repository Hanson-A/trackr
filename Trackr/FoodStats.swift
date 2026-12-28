import Charts
import SwiftUI

/// Calories, macros and weight over time.
struct FoodStats: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var days = 7
    @State private var weighing = false

    private struct Point: Identifiable { var id: Date { date }; var date: Date; var value: Double }

    var body: some View {
        let dates = Day.last(days, to: store.now)
        let sums = dates.map { ($0, store.data.eaten(on: Day.key($0))) }
        // Today isn't over yet, so it stays out of the averages unless it's all there is.
        let logged = sums.filter { $0.1.kcal > 0 }
        let full = logged.filter { Day.key($0.0) != store.today }
        let used = full.isEmpty ? logged : full
        let count = Double(max(1, used.count))
        let total = used.reduce(Nutrients()) { $0 + $1.1 }

        VStack(spacing: 0) {
            SheetHeader(title: "Progress") { Color.clear }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Choices(options: [(7, "7 days"), (30, "30 days"), (90, "90 days")], value: $days)
                    HStack(spacing: 12) {
                        fact("\(Int((total.kcal / count).rounded()).formatted())", "Cals a day")
                        fact("\(logged.count)", logged.count == 1 ? "day logged" : "days logged")
                        fact("\(store.foodStreak)", "day streak")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Calories", detail: "Goal \(store.settings.calorieGoal.formatted())")
                        Chart {
                            ForEach(sums.map { Point(date: $0.0, value: $0.1.kcal) }) { point in
                                BarMark(x: .value("Day", point.date, unit: .day), y: .value("Calories", point.value), width: .ratio(0.7))
                                    .foregroundStyle(theme.highlight).cornerRadius(5)
                            }
                            RuleMark(y: .value("Goal", store.settings.calorieGoal))
                                .foregroundStyle(theme.ink).lineStyle(StrokeStyle(lineWidth: 1.6, dash: [5, 5]))
                        }
                        .modifier(ChartLook(days: days))
                        .frame(height: 180)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(title: "Daily average")
                        average("Protein", total.protein / count, store.settings.proteinGoal, theme.macros[0])
                        average("Carbs", total.carbs / count, store.settings.carbsGoal, theme.macros[1])
                        average("Fat", total.fat / count, store.settings.fatGoal, theme.macros[2])
                        if let v = total.fiber { extra("Fibre", v / count, "g") }
                        if let v = total.sugar { extra("Sugar", v / count, "g") }
                        if let v = total.sodium { extra("Sodium", v / count, "mg") }
                    }
                    weight(from: dates.first ?? store.now)
                }
                .padding(24)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .sheet(isPresented: $weighing) { WeightSheet().styled(store).presentationDetents([.medium]) }
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.footnote).foregroundStyle(theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 78)
        .background(theme.isDark ? theme.card : theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.isDark ? theme.card : theme.outline, lineWidth: outlineWidth) }
        .accessibilityElement(children: .combine)
    }

    private func average(_ name: String, _ value: Double, _ goal: Int, _ color: Color) -> some View {
        VStack(spacing: 8) {
            HStack { Text(name); Spacer(); Text("\(Int(value.rounded())) of \(goal) g").fontWeight(.medium) }
            ProgressLine(value: value / Double(max(1, goal)), color: color)
        }
        .accessibilityElement(children: .combine)
    }

    private func extra(_ name: String, _ value: Double, _ unit: String) -> some View {
        HStack { Text(name); Spacer(); Text("\(Int(value.rounded()).formatted()) \(unit)") }.foregroundStyle(theme.secondary)
    }

    private func weight(from start: Date) -> some View {
        let unit = store.settings.weightInKg ? 1.0 : 2.20462
        let points = store.data.weights.compactMap { w in Day.date(fromKey: w.day).map { Point(date: $0, value: w.kg * unit) } }
        let shown = points.filter { $0.date >= start }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Weight", detail: store.data.weights.last.map { store.weightText($0.kg) })
            if shown.count > 1 {
                let low = shown.map(\.value).min() ?? 0, high = shown.map(\.value).max() ?? 1
                Chart {
                    ForEach(shown) { point in
                        LineMark(x: .value("Day", point.date), y: .value("Weight", point.value))
                            .foregroundStyle(theme.accentText).lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round))
                        PointMark(x: .value("Day", point.date), y: .value("Weight", point.value))
                            .foregroundStyle(theme.accentText).symbolSize(34)
                    }
                }
                .chartYScale(domain: (low - 2)...(high + 2))
                .modifier(ChartLook(days: days))
                .frame(height: 160)
                let change = (shown.last?.value ?? 0) - (shown.first?.value ?? 0)
                Text("\(change > 0 ? "+" : "")\(change.formatted(.number.precision(.fractionLength(0...1)))) \(store.settings.weightInKg ? "kg" : "lb") over this time")
                    .font(.footnote).foregroundStyle(theme.secondary)
            } else {
                Text("Log your weight a few times to see a line here.").foregroundStyle(theme.secondary)
            }
            Button("Log weight") { weighing = true }.buttonStyle(FlatButton(quiet: true, height: 48))
        }
    }
}

private struct ChartLook: ViewModifier {
    @Environment(\.theme) private var theme
    var days: Int
    func body(content: Content) -> some View {
        content
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: days <= 7 ? 1 : days <= 30 ? 7 : 21)) { _ in
                    AxisValueLabel(format: days <= 7 ? .dateTime.weekday(.narrow) : .dateTime.month(.abbreviated).day(), centered: days <= 7)
                        .foregroundStyle(theme.secondary)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(theme.divider)
                    AxisValueLabel().foregroundStyle(theme.secondary)
                }
            }
    }
}

struct WeightSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var value = 0.0
    @State private var date = Date()

    var body: some View {
        SheetFrame(title: "Log weight", saveLabel: "Save", canSave: value > 0, save: {
            store.logWeight(store.settings.weightInKg ? value : value / 2.20462, on: Day.key(date))
        }) {
            HStack(spacing: 12) {
                NumberField(value: $value).multilineTextAlignment(.center).font(.system(size: 40, weight: .bold))
                    .frame(height: 72)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 22))
                    .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(theme.outline, lineWidth: outlineWidth) }
                    .accessibilityLabel("Weight")
                Choices(options: [(false, "lb"), (true, "kg")], value: $store.data.settings.weightInKg).frame(width: 120)
            }
            DatePicker("Day", selection: $date, in: ...Date(), displayedComponents: .date).font(.headline)
        }
        .onAppear {
            guard value == 0, let last = store.data.weights.last?.kg else { return }
            value = ((store.settings.weightInKg ? last : last * 2.20462) * 10).rounded() / 10
        }
    }
}

/// Works out a daily goal from a few facts about you.
struct GoalSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var body_ = BodyInfo()
    @State private var weight = 0.0
    @State private var feet = 5
    @State private var inches = 9

    private var kg: Double { store.settings.weightInKg ? weight : weight / 2.20462 }

    var body: some View {
        SheetFrame(title: "Work out my goals", saveLabel: "Use these goals", canSave: kg >= 35, save: save) {
            Choices(options: [(BodyInfo.Sex.male, "Male"), (.female, "Female")], value: $body_.sex)
            VStack(spacing: 0) {
                Stepper(value: $body_.age, in: 18...90) { pair("Age", "\(body_.age)") }.frame(minHeight: 52)
                Line()
                Stepper(value: $feet, in: 4...7) { pair("Height, feet", "\(feet)") }.frame(minHeight: 52)
                Stepper(value: $inches, in: 0...11) { pair("and inches", "\(inches)") }.frame(minHeight: 52)
                Line()
                HStack(spacing: 10) {
                    Text("Weight").font(.headline)
                    Spacer()
                    NumberField(value: $weight).modifier(NumberBox(width: 80)).accessibilityLabel("Weight")
                    Choices(options: [(false, "lb"), (true, "kg")], value: $store.data.settings.weightInKg).frame(width: 110)
                }
                .frame(minHeight: 60)
            }
            pick("How active are you, not counting workouts?", BodyInfo.Activity.allCases.map { ($0, $0.label) }, $body_.activity)
            pick("What do you want to do?", BodyInfo.Aim.allCases.map { ($0, $0.label) }, $body_.aim)
            if kg >= 35 {
                let plan = body_.plan(kg: kg)
                Card {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(plan.calories.formatted()) Cals a day").font(.title.bold())
                        Text("\(plan.protein) g protein, \(plan.carbs) g carbs, \(plan.fat) g fat")
                    }
                }
            }
            Text("An estimate from the Mifflin-St Jeor formula. You can change any number yourself on the You tab. If you have a health condition, check with a doctor or dietitian first.")
                .font(.footnote).foregroundStyle(theme.secondary)
        }
        .onAppear {
            body_ = store.settings.body
            let total = Int((body_.cm / 2.54).rounded())
            feet = total / 12; inches = total % 12
            if let last = store.data.weights.last?.kg { weight = ((store.settings.weightInKg ? last : last * 2.20462) * 10).rounded() / 10 }
        }
        .onChange(of: feet * 12 + inches) { _, new in body_.cm = Double(new) * 2.54 }
    }

    private func pair(_ name: String, _ value: String) -> some View {
        HStack { Text(name).font(.headline); Spacer(); Text(value).font(.headline) }
    }

    private func pick<T: Hashable>(_ title: String, _ options: [(T, String)], _ value: Binding<T>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            Choices(options: Array(options.prefix(2)), value: value)
            Choices(options: Array(options.dropFirst(2)), value: value)
        }
    }

    private func save() {
        let plan = body_.plan(kg: kg)
        store.data.settings.body = body_
        store.data.settings.calorieGoal = plan.calories
        store.data.settings.proteinGoal = plan.protein
        store.data.settings.carbsGoal = plan.carbs
        store.data.settings.fatGoal = plan.fat
        store.logWeight(kg, on: store.today)
    }
}
