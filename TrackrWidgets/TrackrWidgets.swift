import ActivityKit
import AlarmKit
import CoreMotion
import SwiftUI
import WidgetKit

@main
struct TrackrWidgets: WidgetBundle {
    var body: some Widget {
        TasksWidget()
        MacrosWidget()
        StepsWidget()
        WorkoutWidget()
        FocusWidget()
        FocusActivity()
        RunActivity()
        SnoozeActivity()
    }
}

struct Moment: TimelineEntry {
    var date: Date
    var glance: Glance
}

struct Provider: TimelineProvider {
    /// Widgets that show steps ask the phone for a fresh count.
    var counts = false

    func placeholder(in context: Context) -> Moment { Moment(date: .now, glance: Glance()) }

    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) {
        load { completion($0) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        load { now in
            var entries = [now]
            // Redraws when something comes due, so late things turn up on top.
            if !counts, let data = SharedFiles.read() {
                let soon = Set(data.nextUp(on: .now).compactMap(\.minutes).flatMap { [$0 - 30, $0 + 1] })
                for minute in soon.sorted() where minute > Day.minutes(.now) && minute < 24 * 60 {
                    let date = Day.date(minutes: minute)
                    entries.append(Moment(date: date, glance: Glance(data, steps: now.glance.steps, now: date)))
                }
            }
            // At midnight the widget starts the new day by itself.
            if let data = SharedFiles.read(),
               let midnight = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) {
                entries.append(Moment(date: midnight, glance: Glance(data, steps: 0, now: midnight)))
            }
            completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(counts ? 20 * 60 : 60 * 60))))
        }
    }

    private func load(_ done: @escaping (Moment) -> Void) {
        guard let data = SharedFiles.read() else { return done(Moment(date: .now, glance: Glance())) }
        let saved = SharedFiles.readSteps()
        let last = saved?.day == Day.key(.now) ? saved?.count ?? 0 : 0
        guard counts, CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .authorized else {
            return done(Moment(date: .now, glance: Glance(data, steps: last, now: .now)))
        }
        let pedometer = CMPedometer()
        pedometer.queryPedometerData(from: Calendar.current.startOfDay(for: .now), to: .now) { result, _ in
            let fresh = result?.numberOfSteps.intValue ?? 0
            _ = pedometer
            done(Moment(date: .now, glance: Glance(data, steps: max(last, fresh), now: .now)))
        }
    }
}

private extension View {
    func page(_ glance: Glance, _ link: String) -> some View {
        self.containerBackground(glance.theme.background, for: .widget).widgetURL(URL(string: "trackr://" + link))
    }
}

/// Hands the widget its colours for how the phone looks right now.
private struct Lit<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var glance: Glance
    @ViewBuilder var content: (Glance) -> Content
    var body: some View { content(glance.lit(scheme)) }
}

/// The Lock Screen card with its background.
private struct FocusCard: View {
    @Environment(\.colorScheme) private var scheme
    var state: FocusAttributes.ContentState
    var stale: Bool
    var body: some View {
        let theme = Theme.of(state.look, phone: scheme == .dark)
        FocusLockView(state: state, stale: stale)
            .activityBackgroundTint(theme.background)
            .activitySystemActionForegroundColor(theme.ink)
    }
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tasks", provider: Provider()) { moment in Lit(glance: moment.glance) { TasksEntry(glance: $0) } }
            .configurationDisplayName("Tasks")
            .description("Everything on today. Tap a circle to tick it off.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct TasksEntry: View {
    @Environment(\.widgetFamily) private var family
    var glance: Glance
    var body: some View {
        Group {
            switch family {
            case .systemMedium: TasksGlance(glance: glance, size: .wide)
            case .systemLarge: TasksGlance(glance: glance, size: .large)
            case .accessoryInline: Text(glance.tasks.first?.title ?? "All done")
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    ForEach(glance.tasks.prefix(3)) { row in
                        HStack(spacing: 4) {
                            Text(row.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                            Spacer(minLength: 2)
                            if let time = row.minutes { Text(Day.time(time)).font(.system(size: 12)).fixedSize() }
                        }
                    }
                    if glance.tasks.isEmpty { Text("All done").font(.headline) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default: TasksGlance(glance: glance)
            }
        }
        .page(glance, glance.hasData && glance.total == 0 ? "plan" : "today")
    }
}

struct MacrosWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "macros", provider: Provider()) { moment in Lit(glance: moment.glance) { MacrosEntry(glance: $0) } }
            .configurationDisplayName("Calories and macros")
            .description("What you've eaten today.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct MacrosEntry: View {
    @Environment(\.widgetFamily) private var family
    var glance: Glance
    var body: some View {
        Group {
            if family == .accessoryCircular {
                Gauge(value: min(1, glance.eaten.kcal / Double(max(1, glance.calorieGoal)))) { Text("Cals") } currentValueLabel: {
                    Text(Int(glance.eaten.kcal), format: .number)
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                MacrosGlance(glance: glance, wide: family == .systemMedium)
            }
        }
        .page(glance, "nutrition")
    }
}

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "steps", provider: Provider(counts: true)) { moment in Lit(glance: moment.glance) { StepsEntry(glance: $0) } }
            .configurationDisplayName("Steps")
            .description("Today's steps and your goal.")
            .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct StepsEntry: View {
    @Environment(\.widgetFamily) private var family
    var glance: Glance
    var body: some View {
        Group {
            if family == .accessoryCircular {
                Gauge(value: min(1, Double(glance.steps) / Double(max(1, glance.stepGoal)))) { Icon("steps", size: 14) } currentValueLabel: {
                    Text(glance.steps, format: .number.notation(.compactName))
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                StepsGlance(glance: glance)
            }
        }
        .page(glance, "workouts")
    }
}

struct WorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "workout", provider: Provider()) { moment in Lit(glance: moment.glance) { WorkoutEntry(glance: $0) } }
            .configurationDisplayName("Workout")
            .description("Today's routine and your last 7 days.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct WorkoutEntry: View {
    @Environment(\.widgetFamily) private var family
    var glance: Glance
    var body: some View { WorkoutGlance(glance: glance, wide: family == .systemMedium).page(glance, "workouts") }
}

struct FocusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "focus", provider: Provider()) { moment in
            Lit(glance: moment.glance) { FocusGlance(glance: $0).page($0, "focus") }
        }
        .configurationDisplayName("Focus")
        .description("Time focused today and this week.")
        .supportedFamilies([.systemSmall])
    }
}

struct FocusActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            FocusCard(state: context.state, stale: context.isStale)
                .widgetURL(URL(string: "trackr://focus"))
        } dynamicIsland: { context in
            // The island is always black, so it uses the dark side of the theme.
            let look = Theme.of(Look(theme: context.state.look.theme, dark: true), phone: true)
            let now = context.state.shown(stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(now?.block.label ?? "Done").font(.system(size: 18, weight: .bold))
                        Text(now?.leftText ?? "Session done").font(.system(size: 13)).foregroundStyle(look.secondary)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let now {
                        FocusClock(state: now).font(.system(size: 32, weight: .bold)).monospacedDigit()
                            .multilineTextAlignment(.trailing).frame(maxWidth: 120, alignment: .trailing)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let now {
                        HStack(spacing: 12) {
                            FocusStrip(state: now, theme: look)
                            Button(intent: FocusToggleIntent()) {
                                Icon(now.pausedLeft == nil ? "pause" : "play", size: 16)
                                    .foregroundStyle(look.onAction).frame(width: 34, height: 34)
                                    .background(look.action, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 6)
                    }
                }
            } compactLeading: {
                Icon(now?.block.kind == .focus ? "timer" : "coffee", size: 18).foregroundStyle(look.action)
            } compactTrailing: {
                if let now {
                    FocusClock(state: now).monospacedDigit().multilineTextAlignment(.trailing)
                        .frame(maxWidth: 46).foregroundStyle(look.action)
                }
            } minimal: {
                Icon("timer", size: 16).foregroundStyle(look.action)
            }
            .widgetURL(URL(string: "trackr://focus"))
        }
    }
}

struct RunActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunAttributes.self) { context in
            RunLockCard(state: context.state).widgetURL(URL(string: "trackr://run"))
        } dynamicIsland: { context in
            let look = Theme.of(Look(theme: context.state.look.theme, dark: true), phone: true)
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Runs.distance(state.meters, miles: state.miles)) \(Runs.unit(state.miles))").font(.system(size: 24, weight: .bold)).monospacedDigit()
                        Text(state.paused == nil ? state.kind.label : "Paused").font(.system(size: 13)).foregroundStyle(look.secondary)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        RunClock(state: state).font(.system(size: 24, weight: .bold)).monospacedDigit().multilineTextAlignment(.trailing)
                        Text("\(Runs.paceText(state.pace)) /\(Runs.unit(state.miles))").font(.system(size: 13)).monospacedDigit().foregroundStyle(look.secondary)
                    }
                    .frame(maxWidth: 130, alignment: .trailing)
                }
            } compactLeading: {
                Icon(state.kind.icon, size: 18).foregroundStyle(look.action)
            } compactTrailing: {
                Text(Runs.distance(state.meters, miles: state.miles)).monospacedDigit().foregroundStyle(look.action)
            } minimal: {
                Icon(state.kind.icon, size: 16).foregroundStyle(look.action)
            }
            .widgetURL(URL(string: "trackr://run"))
        }
    }
}

private struct RunLockCard: View {
    @Environment(\.colorScheme) private var scheme
    var state: RunAttributes.ContentState
    var body: some View {
        let theme = Theme.of(state.look, phone: scheme == .dark)
        RunLockView(state: state, theme: theme).activityBackgroundTint(theme.background).activitySystemActionForegroundColor(theme.ink)
    }
}

/// The five minutes after you snooze an alarm.
struct SnoozeActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<AlarmNote>.self) { context in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.presentation.alert.title).font(.headline)
                    Text("Snoozed").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                SnoozeClock(mode: context.state.mode).font(.system(size: 34, weight: .bold)).monospacedDigit()
            }
            .padding(18)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.attributes.presentation.alert.title).font(.headline).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { SnoozeClock(mode: context.state.mode).font(.title.bold()).monospacedDigit().frame(maxWidth: 110) }
            } compactLeading: {
                Icon("alarm", size: 18)
            } compactTrailing: {
                SnoozeClock(mode: context.state.mode).monospacedDigit().frame(maxWidth: 46)
            } minimal: {
                Icon("alarm", size: 16)
            }
        }
    }
}

private struct SnoozeClock: View {
    var mode: AlarmPresentationState.Mode
    var body: some View {
        if case .countdown(let left) = mode {
            Text(timerInterval: Date.now...max(.now, left.fireDate), countsDown: true).multilineTextAlignment(.trailing)
        }
    }
}
