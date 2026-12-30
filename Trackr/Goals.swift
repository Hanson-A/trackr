import SwiftUI

/// The goals you're working with. Changing them happens on You.
struct GoalsGlance: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "My goals") { Color.clear }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Card {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(store.settings.calorieGoal.formatted()) Cals a day").font(.title.bold())
                            Text(Goals.pace(store.settings.body.weekly, kg: store.settings.weightInKg))
                        }
                    }
                    VStack(spacing: 0) {
                        row("Protein", "\(store.settings.proteinGoal) g"); Line()
                        row("Carbs", "\(store.settings.carbsGoal) g"); Line()
                        row("Fat", "\(store.settings.fatGoal) g")
                        if store.settings.showWater { Line(); row("Water", Water.text(Double(store.settings.waterTarget))) }
                        if store.settings.showSteps { Line(); row("Steps", store.settings.stepGoal.formatted()) }
                    }
                    Button("Edit goals") {
                        dismiss()
                        store.youPages = [.goals]
                        store.goTo = .you
                    }
                    .buttonStyle(FlatButton())
                }
                .padding(20)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack { Text(name).font(.headline); Spacer(); Text(value).font(.headline) }.frame(minHeight: 46).accessibilityElement(children: .combine)
    }
}

enum Goals {
    /// "Lose 1.5 lb a week", or the same in kilograms.
    static func pace(_ pounds: Double, kg: Bool) -> String {
        let amount = abs(kg ? pounds / BodyInfo.poundsInKg : pounds)
        guard amount > 0.04 else { return "Stay the same weight" }
        return "\(pounds < 0 ? "Lose" : "Gain") \(amount.formatted(.number.precision(.fractionLength(0...2)))) \(kg ? "kg" : "lb") a week"
    }
}

/// Everything about goals: the numbers you use, and a calculator to work them out.
struct GoalsPage: View {
    private enum Aim: Hashable { case lose, keep, gain }

    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var weight = 0.0
    @State private var ready = false

    private var settings: AppSettings { store.settings }
    private var info: BodyInfo { settings.body }
    private var kg: Double { settings.weightInKg ? weight : weight / BodyInfo.poundsInKg }
    private var known: Bool { kg >= 35 && kg <= 350 }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            if settings.showNutrition {
                mine
                you
                activity
                aim
                if known { suggestion }
            }
            others
            if settings.showNutrition {
                Text("The suggestion is an estimate from the Mifflin-St Jeor formula, for adults who aren't pregnant. If you have a health condition, check with a doctor or dietitian first.")
                    .font(.footnote).foregroundStyle(theme.secondary)
            }
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            showWeight(store.data.weights.last?.kg)
        }
        .onChange(of: settings.weightInKg) { old, new in
            guard old != new, weight > 0 else { return }
            weight = ((new ? weight / BodyInfo.poundsInKg : weight * BodyInfo.poundsInKg) * 10).rounded() / 10
        }
    }

    private func showWeight(_ last: Double?) {
        guard let last else { return }
        weight = ((settings.weightInKg ? last : last * BodyInfo.poundsInKg) * 10).rounded() / 10
    }

    // MARK: The numbers in use

    private var fromMacros: Int { settings.proteinGoal * 4 + settings.carbsGoal * 4 + settings.fatGoal * 9 }

    private var mine: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "What I'm using").padding(.bottom, 4)
            NumberRow(title: "Calories", value: $store.data.settings.calorieGoal); Line()
            NumberRow(title: "Protein", unit: "g", value: $store.data.settings.proteinGoal); Line()
            NumberRow(title: "Carbs", unit: "g", value: $store.data.settings.carbsGoal); Line()
            NumberRow(title: "Fat", unit: "g", value: $store.data.settings.fatGoal)
            VStack(alignment: .leading, spacing: 10) {
                if abs(fromMacros - settings.calorieGoal) > max(50, settings.calorieGoal / 25) {
                    Text("Your protein, carbs and fat add up to \(fromMacros.formatted()) Cals, not \(settings.calorieGoal.formatted()).")
                        .font(.footnote).foregroundStyle(theme.secondary)
                    Button("Keep protein, fit carbs and fat") { withAnimation { fit() } }.buttonStyle(FlatButton(quiet: true, height: 44))
                } else {
                    Text("Tap any number to set your own.").font(.footnote).foregroundStyle(theme.secondary)
                }
                if Double(settings.calorieGoal) < info.lowest {
                    Text("That's under \(Int(info.lowest).formatted()) Cals a day. Eating that little is best done with a doctor's advice.").font(.footnote)
                }
            }
            .padding(.top, 10)
            Toggle(isOn: $store.data.settings.addBurned) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add calories I burn").font(.headline)
                    Text("Raises the day's goal by an estimate from your steps and workouts.").font(.footnote).foregroundStyle(theme.secondary)
                }
            }
            .padding(.top, 16)
        }
    }

    /// Protein stays as you set it, fat gets up to 28% and carbs the rest.
    private func fit() {
        let kcal = Double(settings.calorieGoal), left = max(0, kcal - Double(settings.proteinGoal * 4))
        let fat = (min(kcal * 0.28, left) / 9).rounded()
        store.data.settings.fatGoal = Int(fat)
        store.data.settings.carbsGoal = Int((max(0, left - fat * 9) / 4).rounded())
    }

    // MARK: The calculator

    private var you: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "About you")
            Choices(options: [(BodyInfo.Sex.male, "Male"), (.female, "Female")], value: $store.data.settings.body.sex)
            VStack(spacing: 0) {
                Stepper(value: $store.data.settings.body.age, in: 18...90) { pair("Age", "\(info.age)") }.frame(minHeight: 46)
                Line()
                Stepper(value: inches, in: 48...95) { pair("Height", "\(inches.wrappedValue / 12) ft \(inches.wrappedValue % 12) in") }.frame(minHeight: 46)
                Line()
                HStack(spacing: 10) {
                    Text("Weight").font(.headline)
                    Spacer()
                    NumberField(value: $weight).modifier(NumberBox(width: 80)).accessibilityLabel("Weight")
                    Choices(options: [(false, "lb"), (true, "kg")], value: $store.data.settings.weightInKg).frame(width: 110)
                }
                .frame(minHeight: 50)
            }
        }
    }

    private var inches: Binding<Int> {
        Binding(get: { Int((info.cm / 2.54).rounded()) }, set: { store.data.settings.body.cm = Double($0) * 2.54 })
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: "How active are you?")
            ForEach(BodyInfo.Activity.allCases) { level in
                let on = level == info.activity
                Button { withAnimation(.snappy) { store.data.settings.body.activity = level } } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(level.label).font(.headline)
                            Text(level.detail).font(.footnote).foregroundStyle(theme.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Tick(on: on)
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                if level != BodyInfo.Activity.allCases.last { Line() }
            }
            Text(settings.addBurned ? "\"Add calories I burn\" is on, so pick what your day is like without workouts, or they count twice."
                 : "Not sure? Pick the lower one, then adjust after a few weeks.")
                .font(.footnote).foregroundStyle(theme.secondary).padding(.top, 6)
        }
    }

    private var aimNow: Aim { info.weekly < -0.04 ? .lose : info.weekly > 0.04 ? .gain : .keep }

    private var aim: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "What do you want to do?")
            Choices(options: [(Aim.lose, "Lose weight"), (.keep, "Stay the same"), (.gain, "Gain weight")],
                    value: Binding(get: { aimNow }, set: { new in
                        guard new != aimNow else { return }
                        let unit = settings.weightInKg ? BodyInfo.poundsInKg * 0.5 : 1
                        store.data.settings.body.pace = new == .lose ? -unit : new == .gain ? unit / 2 : 0
                    }))
            if aimNow != .keep {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Goals.pace(info.weekly, kg: settings.weightInKg)).font(.title3.bold()).contentTransition(.numericText())
                    Slider(value: speed, in: slow...fast, step: slow) { Text("Pace") }
                        .tint(theme.isDark ? theme.action : theme.ink)
                        .accessibilityValue(Goals.pace(info.weekly, kg: settings.weightInKg))
                    HStack {
                        Text("\(slow.formatted()) \(settings.weightInKg ? "kg" : "lb")"); Spacer()
                        Text("\(fast.formatted()) \(settings.weightInKg ? "kg" : "lb")")
                    }
                    .font(.footnote).foregroundStyle(theme.secondary)
                    if aimNow == .lose {
                        Text("1 to 2 lb (about 0.5 to 0.9 kg) a week is the range the CDC suggests. Slower is easier to keep up.")
                            .font(.footnote).foregroundStyle(theme.secondary)
                    }
                }
            }
        }
    }

    private var slow: Double { settings.weightInKg ? 0.1 : 0.25 }
    /// 2 lb a week is 0.9 kg. Gaining stops at half of that.
    private var fast: Double {
        let most = aimNow == .gain ? BodyInfo.fastestGain : BodyInfo.fastestLoss
        return settings.weightInKg ? (most / BodyInfo.poundsInKg * 10).rounded(.down) / 10 : most
    }
    private var speed: Binding<Double> {
        Binding(get: {
            let now = abs(info.weekly) / (settings.weightInKg ? BodyInfo.poundsInKg : 1)
            return min(fast, max(slow, now))
        }, set: { new in
            let pounds = new * (settings.weightInKg ? BodyInfo.poundsInKg : 1)
            withAnimation(.snappy) { store.data.settings.body.pace = aimNow == .gain ? pounds : -pounds }
        })
    }

    private var suggestion: some View {
        let plan = info.plan(kg: kg)
        let using = plan.calories == settings.calorieGoal && plan.protein == settings.proteinGoal && plan.carbs == settings.carbsGoal && plan.fat == settings.fatGoal
        return VStack(alignment: .leading, spacing: 12) {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Suggested for you").font(.subheadline)
                    Text("\(plan.calories.formatted()) Cals a day").font(.title.bold()).contentTransition(.numericText(value: Double(plan.calories)))
                    Text("\(plan.protein) g protein, \(plan.carbs) g carbs, \(plan.fat) g fat")
                    if info.weekly < 0, info.realPace(kg: kg) > info.weekly + 0.05 {
                        Text("Trackr doesn't suggest less than \(Int(info.lowest).formatted()) Cals, so expect about: \(Goals.pace(min(0, info.realPace(kg: kg)), kg: settings.weightInKg).lowercased()).")
                            .font(.footnote).padding(.top, 4)
                    }
                }
            }
            Button(using ? "Using these goals" : "Use these goals") {
                withAnimation {
                    store.data.settings.calorieGoal = plan.calories
                    store.data.settings.proteinGoal = plan.protein
                    store.data.settings.carbsGoal = plan.carbs
                    store.data.settings.fatGoal = plan.fat
                }
                store.logWeight(kg, on: store.today)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            .buttonStyle(FlatButton()).disabled(using).opacity(using ? 0.5 : 1)
        }
    }

    // MARK: Water and steps

    @ViewBuilder private var others: some View {
        if settings.showWater || settings.showSteps {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(title: "Water and steps").padding(.bottom, 4)
                if settings.showWater {
                    Stepper(value: Binding(get: { settings.waterTarget }, set: { store.data.settings.waterMl = $0 }), in: 1000...5000, step: 200) {
                        pair("Water", Water.text(Double(settings.waterTarget)))
                    }
                    .frame(minHeight: 46)
                }
                if settings.showWater && settings.showSteps { Line() }
                if settings.showSteps { NumberRow(title: "Steps", value: $store.data.settings.stepGoal) }
            }
        }
    }

    private func pair(_ name: String, _ value: String) -> some View {
        HStack { Text(name).font(.headline); Spacer(); Text(value).font(.headline) }
    }
}
