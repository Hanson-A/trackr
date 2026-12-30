import SwiftUI
import UniformTypeIdentifiers

/// The pages behind the list on You.
enum YouPage: String, Hashable {
    case goals, colours, reminders, health, training, backup, about
    var title: String {
        switch self {
        case .goals: return "Daily goals"
        case .colours: return "Colours"
        case .reminders: return "Reminders"
        case .health: return "Apple Health"
        case .training: return "Workouts and focus"
        case .backup: return "Your data"
        case .about: return "About Trackr"
        }
    }
    var icon: String {
        switch self {
        case .goals: return "calculator"
        case .colours: return "sparkles"
        case .reminders: return "bell"
        case .health: return "stats"
        case .training: return "dumbbell"
        case .backup: return "share"
        case .about: return "info"
        }
    }
}

struct YouView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @EnvironmentObject private var steps: StepCounter
    @ObservedObject private var health = HealthSync.shared
    @State private var erasing = false
    @State private var opening = false
    @State private var opened: AppData? = nil
    @State private var unreadable = false

    var body: some View {
        NavigationStack(path: $store.youPages) {
            Page {
                profile
                sections
                pages
            }
            .foregroundStyle(theme.ink)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: YouPage.self) { page in
                Page { content(page) }
                    .foregroundStyle(theme.ink)
                    .navigationTitle(page.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(theme.background, for: .navigationBar)
            }
        }
        .confirmationDialog("Erase everything in the app?", isPresented: $erasing, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { store.data = AppData(); Routes.deleteAll() }
        } message: {
            Text("This can't be undone.")
        }
        .fileImporter(isPresented: $opening, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            opened = Store.readBackup(url)
            unreadable = opened == nil
        }
        .alert("Replace what's in the app with this backup?",
               isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
            Button("Replace", role: .destructive) { if let opened { store.data = opened } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("That file isn't a Trackr backup", isPresented: $unreadable) {}
    }

    private var pages: some View {
        let all: [YouPage] = [.goals, .colours, .reminders, .health, .training, .backup, .about]
        let shown = all.filter { $0 != .training || store.settings.showWorkouts || store.settings.showFocus }
        return VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: "Settings")
            ForEach(shown, id: \.self) { page in
                NavigationLink(value: page) {
                    HStack(spacing: 14) {
                        Icon(page.icon).foregroundStyle(theme.listIcon)
                        Text(page.title).font(.headline)
                        Spacer()
                        if let now = summary(page) { Text(now).foregroundStyle(theme.secondary) }
                        Icon("right", size: 18).foregroundStyle(theme.secondary)
                    }
                    .frame(minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if page != shown.last { Line() }
            }
        }
    }

    /// What's set now, where one word says it.
    private func summary(_ page: YouPage) -> String? {
        switch page {
        case .goals: return store.settings.showNutrition ? "\(store.settings.calorieGoal.formatted()) Cals" : nil
        case .colours: return store.settings.theme.label
        case .health: return store.settings.health ? "On" : "Off"
        default: return nil
        }
    }

    @ViewBuilder private func content(_ page: YouPage) -> some View {
        switch page {
        case .goals: GoalsPage()
        case .colours: colours
        case .reminders: reminders
        case .health: healthPage
        case .training: training
        case .backup: backup
        case .about: about
        }
    }

    private var profile: some View {
        VStack(spacing: 10) {
            Text(store.settings.name.first.map { String($0).uppercased() } ?? "?")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(theme.onHighlight)
                .frame(width: 60, height: 60)
                .background(theme.highlight, in: Circle())
                .overlay {
                    Circle().strokeBorder(theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth)
                }
                .accessibilityHidden(true)
            TextField("Your name", text: $store.data.settings.name,
                      prompt: Text("Your name").foregroundStyle(theme.secondary))
                .font(.system(size: 24, weight: .bold))
                .multilineTextAlignment(.center)
                .submitLabel(.done)
        }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: "Show in app")
            show("apple", "Nutrition", $store.data.settings.showNutrition)
            Line()
            show("pill", "Medicine", $store.data.settings.showMedicine)
            Line()
            show("drop", "Water", $store.data.settings.showWater)
            Line()
            show("steps", "Steps", $store.data.settings.showSteps)
            Line()
            show("dumbbell", "Workouts", $store.data.settings.showWorkouts)
            Line()
            show("timer", "Focus", $store.data.settings.showFocus)
        }
    }

    private func show(_ icon: String, _ title: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            HStack(spacing: 14) {
                Icon(icon).foregroundStyle(icon == "drop" ? theme.water : theme.listIcon)
                Text(title).font(.headline)
            }
        }
        .frame(minHeight: 46)
    }

    private var colours: some View {
        VStack(alignment: .leading, spacing: 12) {
            Choices(options: [(AppSettings.Shade.phone, "Match phone"), (.light, "Light"), (.dark, "Dark")], value: $store.data.settings.shade)
                .padding(.bottom, 6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 18) {
                ForEach(ThemeID.allCases) { id in swatch(id) }
            }
        }
    }

    private func swatch(_ id: ThemeID) -> some View {
        let on = store.settings.theme == id
        let look = Theme.of(Look(theme: id, dark: store.theme.isDark), phone: store.phoneDark)
        // The two colours that make the theme what it is.
        let pair = id == .gray ? (look.isDark ? (Color(hex: 0x6E6E75), Color.white) : (Color(hex: 0xC2C2C9), Color(hex: 0x6E6E75)))
            : look.flat ? (look.notTaken, look.action) : look.hero != look.card ? (look.hero, look.action)
            : id == .lemon && !look.isDark ? (look.action, look.card) : (look.background, look.action)
        return Button { withAnimation { store.data.settings.theme = id } } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topLeading) {
                    dot(pair.0, lined: !look.flat)
                    dot(pair.1, lined: !look.flat).offset(x: 15, y: 15)
                }
                .frame(width: 44, height: 44, alignment: .topLeading)
                Text(id.label)
                    .font(on ? .subheadline.weight(.semibold) : .footnote)
                    .foregroundStyle(on ? theme.ink : theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func dot(_ color: Color, lined: Bool) -> some View {
        Circle().fill(color)
            .overlay { Circle().strokeBorder(lined ? theme.ink : .clear, lineWidth: outlineWidth) }
            .frame(width: 29, height: 29)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Text(value).font(.headline)
        }
    }

    private var healthPage: some View {
        VStack(alignment: .leading, spacing: 4) {
            option("Share with Apple Health", "Sends the food, water, weight and workouts you log from today on, and reads your steps and weight.",
                   Binding(get: { store.settings.health }, set: { on in
                       store.data.settings.health = on
                       health.problem = nil
                       if on { Task { await health.turnOn(store); await steps.readHealth(store) } }
                   }))
            if let problem = health.problem { Text(problem).font(.footnote) }
            if let check = health.check { Text(check).font(.footnote) }
        }
    }

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 4) {
            option("Remind me to plan my day", "Every morning, to add anything extra on top of your routines.",
                   Binding(get: { store.settings.planReminder }, set: { on in
                       store.data.settings.planReminder = on
                       if on { Task { _ = await Reminders.ask(); await Reminders.refresh(store.data) } }
                   }))
            if store.settings.planReminder {
                DatePicker("At", selection: Binding(get: { Day.date(minutes: store.settings.planAt) },
                                                    set: { store.data.settings.planAt = Day.minutes($0) }),
                           displayedComponents: .hourAndMinute).padding(.bottom, 8)
            }
            if store.settings.showNutrition {
                Line()
                Toggle("Remind me to log food", isOn: Binding(get: { !store.settings.foodReminders.isEmpty }, set: { on in
                    store.data.settings.foodReminders = on ? [13 * 60, 20 * 60] : []
                    if on { Task { _ = await Reminders.ask() } }
                })).font(.headline).frame(minHeight: 46)
                ForEach(store.settings.foodReminders.indices, id: \.self) { i in
                    DatePicker(i == 0 ? "First" : "Second", selection: Binding(
                        get: { Day.date(minutes: i < store.settings.foodReminders.count ? store.settings.foodReminders[i] : 0) },
                        set: { if i < store.settings.foodReminders.count { store.data.settings.foodReminders[i] = Day.minutes($0) } }),
                        displayedComponents: .hourAndMinute)
                }
            }
        }
    }

    private var training: some View {
        VStack(alignment: .leading, spacing: 4) {
            if store.settings.showWorkouts {
                Stepper(value: $store.data.settings.restSeconds, in: 15...300, step: 15) {
                    row("Rest between sets", "\(store.settings.restSeconds) s")
                }
                .frame(minHeight: 46)
                Line()
                HStack {
                    Text("Run distances in").font(.headline)
                    Spacer()
                    Choices(options: [(false, "km"), (true, "miles")], value: $store.data.settings.miles).frame(width: 150)
                }
                .frame(minHeight: 52)
            }
            if store.settings.showWorkouts && store.settings.showFocus { Line() }
            if store.settings.showFocus {
                option("Keep the Lock Screen timer moving", "Trackr stays awake quietly during a focus session, so the timer goes on to the next block by itself. Uses a little battery.",
                       $store.data.settings.focus.keepUpdated)
            }
        }
    }

    private func option(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: on).font(.headline).frame(minHeight: 46)
            Text(detail).font(.footnote).foregroundStyle(theme.secondary)
        }
        .padding(.bottom, 8)
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Food data from the USDA food database and [Open Food Facts](https://openfoodfacts.org), available under the [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/).")
                .font(.footnote).foregroundStyle(theme.secondary)
            Text("Fast food numbers come from each chain's Canadian nutrition information. Menus change, and Trackr isn't connected to any of them.")
                .font(.footnote).foregroundStyle(theme.secondary)
            Text("Exercise data by [RepDB (repdb.co)](https://repdb.co)")
                .font(.footnote).foregroundStyle(theme.secondary)
            Text("Some exercise drawings adapted from [Everkinetic](https://github.com/everkinetic/data) via [open-exercise-muscles](https://github.com/ABaiMate/open-exercise-muscles), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Exercise list and photos from [free-exercise-db](https://github.com/yuhonas/free-exercise-db).")
                .font(.footnote).foregroundStyle(theme.secondary)
            Text("Icons from Lucide, Tabler and Hugeicons.")
                .font(.footnote).foregroundStyle(theme.secondary)
        }
    }

    private var backup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Everything you add stays on this phone, and in Apple Health if you share it. Deleting the app deletes it too. The export has your runs, but not their maps.")
                .font(.footnote).foregroundStyle(theme.secondary)
            ShareLink(item: store.backup, preview: SharePreview("Trackr backup")) {
                Label { Text("Export my data") } icon: { Icon("share", size: 18) }
            }
            .buttonStyle(FlatButton(quiet: true, height: 44))
            Button("Restore a backup") { opening = true }
                .buttonStyle(FlatButton(quiet: true, height: 44))
            Button("Erase everything", role: .destructive) { erasing = true }
                .frame(minHeight: 44)
        }
    }
}
