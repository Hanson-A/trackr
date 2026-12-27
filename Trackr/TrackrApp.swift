import Combine
import SwiftUI

@main
struct TrackrApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepCounter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(steps)
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case today, nutrition, workouts, you
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .today: return "today"
        case .nutrition: return "apple"
        case .workouts: return "dumbbell"
        case .you: return "you"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepCounter
    @Environment(\.scenePhase) private var phase
    @State private var tab = Demo.tab
    @State private var adding = Demo.sheet == "add"
    @State private var training = Demo.sheet == "train"
    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var theme: Theme { store.theme }

    private var tabs: [AppTab] {
        AppTab.allCases.filter {
            switch $0 {
            case .nutrition: return store.settings.showNutrition || store.settings.showMedicine || store.settings.showWater
            case .workouts: return store.settings.showWorkouts || store.settings.showSteps
            default: return true
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.background.ignoresSafeArea()
            screen
            BottomBar(tab: $tab, tabs: tabs) { adding = true }
                .ignoresSafeArea(.keyboard)
        }
        .foregroundStyle(theme.ink)
        .tint(theme.isDark ? theme.action : theme.ink)
        .toggleStyle(FlatToggle())
        .environment(\.theme, theme)
        .preferredColorScheme(theme.isDark ? .dark : .light)
        .sheet(isPresented: $adding) { AddSheet().styled(store) }
        .fullScreenCover(isPresented: $training) { ActiveWorkoutView().styled(store) }
        .onReceive(clock) { store.now = $0 }
        .onChange(of: phase, initial: true) { _, new in
            guard new == .active else { return }
            store.now = Date()
            if store.settings.showSteps { steps.start(for: store.now) }
        }
        .onChange(of: store.today) { _, _ in
            if store.settings.showSteps { steps.start(for: store.now) }
        }
        .onChange(of: store.settings.showSteps) { _, on in
            if on { steps.start(for: store.now) }
        }
        .task(id: store.data) {
            // Waits a moment so typing doesn't reschedule on every letter.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await Reminders.refresh(store.data)
        }
    }

    @ViewBuilder private var screen: some View {
        switch tab {
        case .today: TodayView(training: $training)
        case .nutrition: NutritionView()
        case .workouts: WorkoutsView(training: $training)
        case .you: YouView()
        }
    }
}

extension View {
    /// Sheets don't inherit the app's look, so they get it here.
    @MainActor func styled(_ store: Store) -> some View {
        self
            .foregroundStyle(store.theme.ink)
            .tint(store.theme.isDark ? store.theme.action : store.theme.ink)
            .toggleStyle(FlatToggle())
            .environment(\.theme, store.theme)
            .environmentObject(store)
            .preferredColorScheme(store.theme.isDark ? .dark : .light)
    }
}

/// The only Liquid Glass in the app.
struct BottomBar: View {
    @Environment(\.theme) private var theme
    @Binding var tab: AppTab
    var tabs: [AppTab]
    var add: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(tabs) { item in button(item) }
            }
            .padding(5)
            .glassEffect(.regular.interactive(), in: Capsule())

            Button(action: add) {
                Icon("plus", size: 26)
                    .foregroundStyle(theme.onAction)
                    .frame(width: 64, height: 64)
                    .background(theme.action, in: Circle())
                    .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private func button(_ item: AppTab) -> some View {
        let on = item == tab
        return Button {
            withAnimation(.snappy(duration: 0.25)) { tab = item }
        } label: {
            VStack(spacing: 2) {
                Icon(item.icon, size: 24)
                Text(item.label).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(on ? theme.onAction : theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background { if on { Capsule().fill(theme.action) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
