import SwiftUI

/// The main flat button. `quiet` is the plain version next to it.
struct FlatButton: ButtonStyle {
    @Environment(\.theme) private var theme
    var quiet = false
    var height: CGFloat = 46
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(quiet ? theme.ink : theme.onAction)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(quiet ? theme.quietButton : theme.action, in: Capsule())
            .overlay {
                Capsule().strokeBorder(quiet ? (theme.isDark ? theme.quietButton : theme.outline) : theme.actionOutline,
                                       lineWidth: outlineWidth)
            }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.5), value: configuration.isPressed)
    }
}

struct FlatToggle: ToggleStyle {
    @Environment(\.theme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(duration: 0.35, bounce: 0.4)) { configuration.isOn.toggle() }
        } label: {
            HStack {
                configuration.label
                Spacer(minLength: 12)
                track(configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
    private func track(_ on: Bool) -> some View {
        Capsule()
            .fill(on ? theme.action : theme.off)
            .overlay { Capsule().strokeBorder(on ? theme.actionOutline : theme.outline, lineWidth: outlineWidth) }
            .overlay(alignment: on ? .trailing : .leading) {
                Circle()
                    .fill(on ? theme.knob : (theme.flat ? .white : theme.isDark ? theme.outline : theme.surface))
                    .overlay { Circle().strokeBorder(theme.isDark ? Color.clear : theme.outline, lineWidth: outlineWidth) }
                    .frame(width: 19, height: 19)
                    .padding(3.5)
            }
            .frame(width: 46, height: 26)
    }
}

struct Tick: View {
    @Environment(\.theme) private var theme
    var on: Bool
    @State private var ticks = 0
    var body: some View {
        ZStack {
            Circle().fill(theme.off)
            Circle().fill(theme.doneFill).scaleEffect(on ? 1 : 0.01).opacity(on ? 1 : 0)
            Circle().strokeBorder(on ? theme.actionOutline : theme.outline, lineWidth: outlineWidth)
            CheckShape().trim(from: 0, to: on ? 1 : 0)
                .stroke(theme.onAction, style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                .frame(width: 11.5, height: 11.5)
                .opacity(on ? 1 : 0)
        }
        .frame(width: 23, height: 23)
        .hop(ticks, height: 3)
        .background { Burst(trigger: ticks, color: theme.flat ? theme.taken : theme.accentText, radius: 22) }
        .animation(.spring(duration: 0.4, bounce: 0.35), value: on)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .onChange(of: on) { _, now in if now { ticks += 1 } }
    }
}

/// A number you type. Tapping it clears it, and leaving it empty puts the old number back.
struct NumberField: View {
    @Environment(\.theme) private var theme
    @Binding var value: Double
    var decimals = false
    /// Shows 3⅓ instead of 3.333.
    var fractions = false
    @State private var text = ""
    @State private var before = 0.0
    @FocusState private var typing: Bool

    init(value: Binding<Double>, decimals: Bool = true, fractions: Bool = false) {
        _value = value
        self.fractions = fractions
        self.decimals = decimals
    }
    init(value: Binding<Int>) {
        _value = Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0) })
    }

    private func show(_ number: Double) -> String { number == 0 ? "" : fractions ? Amount.text(number) : number.formatted(.number.grouping(.never)) }

    var body: some View {
        TextField("", text: $text,
                  prompt: Text(typing ? "" : "0").foregroundStyle(theme.secondary.opacity(0.6)))
            .keyboardType(decimals ? .decimalPad : .numberPad)
            .focused($typing)
            .onAppear {
                before = value
                text = show(value)
            }
            .onChange(of: typing) { _, now in
                before = value
                text = now ? "" : show(value)
            }
            .onChange(of: text) { _, new in
                guard typing else { return }
                if new.isEmpty {
                    value = before
                } else if let number = Double(new.replacingOccurrences(of: ",", with: ".")), number >= 0 {
                    value = min(number, 99_999)
                }
            }
            .onChange(of: value) { _, new in
                guard !typing else { return }
                before = new
                text = show(new)
            }
    }
}

struct ProgressLine: View {
    @Environment(\.theme) private var theme
    var value: Double
    var color: Color
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                theme.surface
                color.frame(width: box.size.width * min(1, max(0, value)))
            }
            .clipShape(Capsule())
            .overlay { Capsule().strokeBorder(theme.outline, lineWidth: outlineWidth) }
        }
        .frame(height: 9)
        .animation(.spring(duration: 0.7, bounce: 0.25), value: value)
    }
}

struct Card<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .environment(\.theme, theme.insideHero)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.onHero)
            .background(theme.hero, in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(theme.heroOutline, lineWidth: outlineWidth) }
    }
}

struct PageTitle: View {
    @Environment(\.theme) private var theme
    var title: String
    var subtitle: String?
    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 24, weight: .bold)).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(theme.secondary) }
        }
        .frame(maxWidth: .infinity)
    }
}

struct SectionTitle: View {
    @Environment(\.theme) private var theme
    var title: String
    var detail: String?
    var body: some View {
        HStack {
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            if let detail { Text(detail).font(.subheadline).foregroundStyle(theme.secondary) }
        }
    }
}

struct Line: View {
    @Environment(\.theme) private var theme
    var body: some View { theme.divider.frame(height: 1) }
}

/// The scrolling page every tab uses, with room for the bar at the bottom.
struct Page<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) { content }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 120)
        }
        // The number pad has no Done key, so scrolling puts it away.
        .scrollDismissesKeyboard(.immediately)
        .scrollIndicators(.hidden)
        .background(theme.background)
    }
}

struct Field: View {
    @Environment(\.theme) private var theme
    var title: String
    var prompt: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(theme.secondary)
            TextField(title, text: $text, prompt: Text("e.g. " + prompt).foregroundStyle(theme.secondary.opacity(0.6)))
                .font(.body.weight(.semibold))
                .accessibilityLabel(title)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }
}

struct NumberRow: View {
    @Environment(\.theme) private var theme
    var title: String
    var unit = ""
    @Binding var value: Int
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            NumberField(value: $value)
                .multilineTextAlignment(.trailing)
                .font(.headline)
                .frame(width: 90)
                .accessibilityLabel(title)
            if !unit.isEmpty { Text(unit).foregroundStyle(theme.secondary) }
        }
        .frame(minHeight: 44)
    }
}

struct WeekdayPicker: View {
    @Environment(\.theme) private var theme
    @Binding var days: Set<Int>
    var body: some View {
        HStack {
            ForEach(1...7, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { days.remove(day) } else { days.insert(day) }
                } label: {
                    Text(Day.letters[day - 1])
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(on ? theme.onHighlight : theme.ink)
                        .frame(width: 36, height: 36)
                        .background(on ? theme.highlight : theme.surface, in: Circle())
                        .overlay { Circle().strokeBorder(theme.outline, lineWidth: outlineWidth) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Day.names[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
                if day < 7 { Spacer(minLength: 0) }
            }
        }
    }
}

/// A time that can also be "any time".
struct TimeRow: View {
    @Binding var minutes: Int?
    private var on: Binding<Bool> {
        Binding(get: { minutes != nil }, set: { minutes = $0 ? 9 * 60 : nil })
    }
    private var date: Binding<Date> {
        Binding(get: { Day.date(minutes: minutes ?? 540) }, set: { minutes = Day.minutes($0) })
    }
    var body: some View {
        VStack(spacing: 8) {
            Toggle("Set a time", isOn: on).font(.headline)
            if minutes != nil {
                DatePicker("Time", selection: date, displayedComponents: .hourAndMinute)
            }
        }
    }
}
