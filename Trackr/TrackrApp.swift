import Combine
import SwiftUI
import UserNotifications
import WidgetKit

@main
struct TrackrApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var steps = StepCounter()

    init() {
        // The Lock Screen buttons can start the app without opening it.
        FocusRemote.run = { await Store.shared.run($0) }
        RunRemote.toggle = { await RunEngine.shared.toggle() }
        UNUserNotificationCenter.current().delegate = Notices.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(steps)
                .overlay { Splash() }
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case today, nutrition, focus, workouts, you
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .today: return "today"
        case .nutrition: return "apple"
        case .focus: return "timer"
        case .workouts: return "dumbbell"
        case .you: return "you"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepCounter
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @State private var tab = Demo.tab
    @State private var adding = Demo.sheet == "add"
    @State private var typing = false
    @ObservedObject private var runner = RunEngine.shared
    @State private var training = Demo.sheet == "train"
    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var theme: Theme { store.theme }

    /// The + starts on whatever the screen you're on is about.
    private var addKind: AddSheet.Kind {
        switch tab {
        case .nutrition: return store.settings.showNutrition ? .food : store.settings.showMedicine ? .medicine : .task
        case .workouts: return store.settings.showWorkouts ? .workout : .task
        case .today, .focus, .you: return .task
        }
    }

    private var tabs: [AppTab] {
        AppTab.allCases.filter {
            switch $0 {
            case .nutrition: return store.settings.showNutrition || store.settings.showMedicine || store.settings.showWater
            case .workouts: return store.settings.showWorkouts || store.settings.showSteps
            case .focus: return store.settings.showFocus
            default: return true
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.background.ignoresSafeArea()
            Group { if Demo.sheet == "widgets" { WidgetGallery() } else { screen } }
                .id(tab)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .identity))
                .animation(.easeOut(duration: 0.25), value: tab)
            BottomBar(tab: $tab, tabs: tabs) { adding = true }
                // Out of the way while you type.
                .opacity(typing ? 0 : 1).allowsHitTesting(!typing).accessibilityHidden(typing)
                .sheet(isPresented: $store.planning) { PlanSheet().styled(store) }
        }
        .foregroundStyle(theme.ink)
        .tint(theme.isDark ? theme.action : theme.ink)
        .toggleStyle(FlatToggle())
        .dynamicTypeSize(.compact)
        .environment(\.theme, theme)
        .preferredColorScheme(store.scheme)
        .sheet(isPresented: $adding) { AddSheet(kind: addKind).styled(store) }
        .fullScreenCover(isPresented: $training) { ActiveWorkoutView().styled(store) }
        .background { Color.clear.fullScreenCover(isPresented: $runner.showing) { RunScreen().styled(store) } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.easeOut(duration: 0.2)) { typing = false } }
        .onReceive(clock) { store.now = $0 }
        .onChange(of: phase, initial: true) { _, new in
            guard new == .active else { return }
            store.now = Date()
            store.takeTaps()
            store.armFocus()
            if store.settings.showSteps { steps.start(for: store.now) }
            if store.settings.health { Task { await steps.readHealth(store); await HealthSync.shared.readWeight(into: store) } }
        }
        .onOpenURL { url in
            if url.host() == "plan" { store.planning = true }
            if url.host() == "run" { adding = false; training = false; runner.showing = runner.live != nil; tab = .workouts }
            if let to = AppTab(rawValue: url.host() ?? ""), tabs.contains(to) { adding = false; tab = to }
        }
        .onChange(of: store.goTo) { _, to in
            guard let to else { return }
            tab = to
            store.goTo = nil
        }
        .onChange(of: tab) { _, new in if new != .you { store.youPages = [] } }
        .onChange(of: store.planning) { _, now in if now { adding = false; training = false; tab = .today } }
        .onChange(of: scheme, initial: true) { _, new in
            if store.settings.matchPhone { store.phoneDark = new == .dark }
        }
        .onChange(of: store.settings.matchPhone) { _, on in
            guard on else { return }
            store.phoneDark = scheme == .dark
            // Lets go of the light or dark that was forced before.
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                for window in scene.windows { window.overrideUserInterfaceStyle = .unspecified }
            }
        }
        .onChange(of: store.settings.look) { _, _ in store.armFocus() }
        .onChange(of: store.today) { old, _ in
            Task { await keepSteps(old) }
            if store.settings.showSteps { steps.start(for: store.now) }
        }
        .onChange(of: store.settings.showSteps) { _, on in
            if on { steps.start(for: store.now) }
        }
        .task(id: store.data) {
            // Waits a moment so typing doesn't reschedule on every letter.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            SharedFiles.write(store.data)
            WidgetCenter.shared.reloadAllTimelines()
            await Reminders.refresh(store.data)
            await HealthSync.shared.sync(store.data)
        }
        .task {
            // The morning reminder is on from the start, so this asks the first time the app opens.
            guard !Demo.on, store.settings.planReminder else { return }
            _ = await Reminders.ask()
            await Reminders.refresh(store.data)
        }
        .task {
            // Yesterday's total, for the days the app was closed at midnight.
            for back in 1...6 where store.settings.showSteps { await keepSteps(Day.add(-back, to: store.today)) }
        }
    }

    private func keepSteps(_ day: String) async {
        guard store.data.steps[day] == nil, let date = Day.date(fromKey: day) else { return }
        let phone = await StepCounter.count(on: date)
        let health = store.settings.health ? await HealthSync.shared.steps(on: date) : nil
        if let most = [phone, health].compactMap({ $0 }).max() { store.data.steps[day] = most }
    }

    @ViewBuilder private var screen: some View {
        switch tab {
        case .today: TodayView(training: $training) { tab = .focus }
        case .nutrition: NutritionView()
        case .focus: FocusView()
        case .workouts: WorkoutsView(training: $training)
        case .you: YouView()
        }
    }
}

extension DynamicTypeSize {
    /// Two steps under the phone's own text size, so the app stays calm but still follows that setting.
    @MainActor static var compact: DynamicTypeSize {
        let all = allCases
        let phone = DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory) ?? .large
        // Large accessibility sizes are left alone.
        guard !phone.isAccessibilitySize, let i = all.firstIndex(of: phone) else { return phone }
        return all[max(0, i - 2)]
    }
}

extension View {
    /// Sheets don't inherit the app's look, so they get it here.
    @MainActor func styled(_ store: Store) -> some View {
        self
            .foregroundStyle(store.theme.ink)
            .tint(store.theme.isDark ? store.theme.action : store.theme.ink)
            .toggleStyle(FlatToggle())
            .dynamicTypeSize(.compact)
            .environment(\.theme, store.theme)
            .environmentObject(store)
            .preferredColorScheme(store.scheme)
    }
}

/// The only Liquid Glass in the app. The tabs are Apple's own tab bar,
/// so the glass bubble lifts, stretches and drags like it does in other apps.
struct BottomBar: View {
    @Environment(\.theme) private var theme
    @Binding var tab: AppTab
    var tabs: [AppTab]
    var add: () -> Void

    var body: some View {
        // Apple's bar is 83 points tall: 62 of glass and 21 below it for the home indicator.
        HStack(alignment: .top, spacing: 0) {
            GlassTabs(tab: $tab, tabs: tabs, tint: UIColor(theme.accentText))
                .frame(height: 83)
            Button(action: add) {
                Icon("plus", size: 22)
                    .foregroundStyle(theme.onAction)
                    .frame(width: 46, height: 46)
                    .background(theme.action, in: Circle())
                    .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
                    // Centred on the glass beside it.
                    .frame(height: 62)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel("Add")
            .padding(.trailing, 20)
        }
        .ignoresSafeArea(.container, edges: .bottom)
    }
}

struct GlassTabs: UIViewRepresentable {
    @Binding var tab: AppTab
    var tabs: [AppTab]
    var tint: UIColor

    func makeUIView(context: Context) -> UITabBar {
        let bar = UITabBar()
        bar.delegate = context.coordinator
        bar.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return bar
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.shown != tabs {
            context.coordinator.shown = tabs
            bar.items = tabs.enumerated().map { i, item in
                UITabBarItem(title: item.label, image: Self.icon(item.icon), tag: i)
            }
        }
        bar.tintColor = tint
        if let i = tabs.firstIndex(of: tab), bar.selectedItem !== bar.items?[i] { bar.selectedItem = bar.items?[i] }
    }

    /// The tab bar draws pictures at their own size, so they're redrawn bigger from the vector.
    private static func icon(_ name: String) -> UIImage? {
        guard let image = UIImage(named: "icon-" + name) else { return nil }
        let size = CGSize(width: 30, height: 30)
        return UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.withRenderingMode(.alwaysTemplate)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITabBar, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 300, height: proposal.height ?? 83)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITabBarDelegate {
        var parent: GlassTabs
        var shown: [AppTab] = []
        init(_ parent: GlassTabs) { self.parent = parent }
        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            guard parent.tabs.indices.contains(item.tag) else { return }
            parent.tab = parent.tabs[item.tag]
        }
    }
}
