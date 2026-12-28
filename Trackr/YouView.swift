import SwiftUI
import UniformTypeIdentifiers

struct YouView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var erasing = false
    @State private var opening = false
    @State private var opened: AppData? = nil
    @State private var unreadable = false

    var body: some View {
        Page {
            profile
            sections
            colours
            goals
            info
        }
        .confirmationDialog("Erase everything in the app?", isPresented: $erasing, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { store.data = AppData() }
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

    private var profile: some View {
        VStack(spacing: 10) {
            Text(store.settings.name.first.map { String($0).uppercased() } ?? "?")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(theme.onHighlight)
                .frame(width: 76, height: 76)
                .background(theme.highlight, in: Circle())
                .overlay {
                    Circle().strokeBorder(theme.isDark ? theme.highlight : theme.outline, lineWidth: outlineWidth)
                }
                .accessibilityHidden(true)
            TextField("Your name", text: $store.data.settings.name,
                      prompt: Text("Your name").foregroundStyle(theme.secondary))
                .font(.system(size: 30, weight: .bold))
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
        }
    }

    private func show(_ icon: String, _ title: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            HStack(spacing: 16) {
                Icon(icon).foregroundStyle(theme.listIcon)
                Text(title).font(.headline)
            }
        }
        .frame(minHeight: 54)
    }

    private var colours: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Colours")
            HStack(spacing: 32) {
                ForEach(ThemeID.allCases) { id in swatch(id) }
            }
        }
    }

    private func swatch(_ id: ThemeID) -> some View {
        let on = store.settings.theme == id
        let pair: (Color, Color)
        switch id {
        case .lemon: pair = (Theme.lemon.action, Theme.lemon.card)
        case .mono: pair = (.white, Theme.mono.ink)
        case .dark: pair = (Theme.dark.background, Theme.dark.action)
        }
        return Button { withAnimation { store.data.settings.theme = id } } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topLeading) {
                    dot(pair.0)
                    dot(pair.1).offset(x: 18, y: 18)
                }
                .frame(width: 52, height: 52, alignment: .topLeading)
                Text(id.label)
                    .font(on ? .subheadline.weight(.semibold) : .footnote)
                    .foregroundStyle(on ? theme.ink : theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func dot(_ color: Color) -> some View {
        Circle().fill(color)
            .overlay { Circle().strokeBorder(theme.ink, lineWidth: outlineWidth) }
            .frame(width: 34, height: 34)
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Daily goals").padding(.bottom, 4)
            if store.settings.showNutrition {
                NumberRow(title: "Calories", value: $store.data.settings.calorieGoal)
                Line()
                NumberRow(title: "Protein", unit: "g", value: $store.data.settings.proteinGoal)
                Line()
                NumberRow(title: "Carbs", unit: "g", value: $store.data.settings.carbsGoal)
                Line()
                NumberRow(title: "Fat", unit: "g", value: $store.data.settings.fatGoal)
                Line()
            }
            if store.settings.showWater {
                Stepper(value: $store.data.settings.waterGoal, in: 1...12) {
                    row("Water", "\(store.settings.waterGoal) cups")
                }
                .frame(minHeight: 48)
                Line()
            }
            if store.settings.showSteps {
                NumberRow(title: "Steps", value: $store.data.settings.stepGoal)
                Line()
            }
            if store.settings.showWorkouts {
                Stepper(value: $store.data.settings.restSeconds, in: 15...300, step: 15) {
                    row("Rest between sets", "\(store.settings.restSeconds) s")
                }
                .frame(minHeight: 48)
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Text(value).font(.headline)
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Everything you add stays on this phone. Deleting the app deletes it too.")
                .font(.footnote).foregroundStyle(theme.secondary)
            Text("Exercise data by [RepDB (repdb.co)](https://repdb.co)")
                .font(.footnote).foregroundStyle(theme.secondary)
            Text("Some exercise drawings adapted from [Everkinetic](https://github.com/everkinetic/data) via [open-exercise-muscles](https://github.com/ABaiMate/open-exercise-muscles), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Exercise list and photos from [free-exercise-db](https://github.com/yuhonas/free-exercise-db).")
                .font(.footnote).foregroundStyle(theme.secondary)
            ShareLink(item: store.backup, preview: SharePreview("Trackr backup")) {
                Label { Text("Export my data") } icon: { Icon("share", size: 18) }
            }
            .buttonStyle(FlatButton(quiet: true, height: 48))
            Button("Restore a backup") { opening = true }
                .buttonStyle(FlatButton(quiet: true, height: 48))
            Button("Erase everything", role: .destructive) { erasing = true }
                .frame(minHeight: 44)
        }
    }
}
