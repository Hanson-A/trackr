import SwiftUI

/// Every widget at its real size, for the simulator screenshots.
struct WidgetGallery: View {
    #if DEBUG
    @EnvironmentObject private var store: Store
    var body: some View {
        let glance = Glance(store.data, steps: 6480, now: store.now).lit(store.theme.isDark ? .dark : .light)
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) { small(TasksGlance(glance: glance)); small(StepsGlance(glance: glance)) }
                wide(TasksGlance(glance: glance, size: .wide))
                tile(TasksGlance(glance: glance, size: .large), 364, 382)
                HStack(spacing: 14) { small(MacrosGlance(glance: glance)); small(WorkoutGlance(glance: glance)) }
                wide(MacrosGlance(glance: glance, wide: true))
                wide(WorkoutGlance(glance: glance, wide: true))
                HStack(spacing: 14) { small(FocusGlance(glance: glance)); Color.clear.frame(width: 170, height: 170) }
            }
            .padding(.top, 20).padding(.bottom, 130)
        }
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x8E93A6))
    }
    private func small(_ view: some View) -> some View { tile(view, 170) }
    private func wide(_ view: some View) -> some View { tile(view, 364) }
    private func tile(_ view: some View, _ width: CGFloat, _ height: CGFloat = 170) -> some View {
        view.padding(16).frame(width: width, height: height)
            .background(store.theme.background, in: RoundedRectangle(cornerRadius: 24))
    }
    #else
    var body: some View { EmptyView() }
    #endif
}
