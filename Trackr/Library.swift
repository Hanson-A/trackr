import PhotosUI
import SwiftUI

/// One exercise from the built-in library. The list is free-exercise-db (public domain) plus some added by
/// hand, and the drawings are adapted from Everkinetic (CC BY-SA 4.0).
struct LibraryExercise: Identifiable, Decodable, Hashable {
    var id: String
    var name: String
    var muscle: String
    var also: [String]
    var gear: String
    var kind: String
    var pics: Int
    var how: [String]
    var top: Bool?
    var aka: String?
    /// True when the pictures are drawings instead of photos.
    var art: Bool?
    /// Other things people call it.
    var tags: String?

    var words: String { Library.plain([name, aka ?? "", tags ?? "", muscle, gear].joined(separator: " ")) }
    func picture(_ index: Int) -> URL? {
        guard index < pics else { return nil }
        return Library.folder?.appending(path: "\(id)-\(index).jpg")
    }
}

enum Library {
    static let folder = Bundle.main.url(forResource: "Exercises", withExtension: nil)

    static let all: [LibraryExercise] = {
        guard let file = folder?.appending(path: "library.json"), let raw = try? Data(contentsOf: file),
              let list = try? JSONDecoder().decode([LibraryExercise].self, from: raw) else { return [] }
        return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()
    static let popular = all.filter { $0.top == true }
    static let muscles = Array(Set(all.map(\.muscle))).sorted()
    static let gear = Array(Set(all.map(\.gear))).sorted()

    private static let index: [String: LibraryExercise] = {
        var out: [String: LibraryExercise] = [:]
        for exercise in all { if let aka = exercise.aka { out[key(aka)] = exercise } }
        for exercise in all { out[key(exercise.name)] = exercise }
        return out
    }()
    /// "Chest-Supported" and "chest supported" should find the same thing.
    static func plain(_ text: String) -> String { text.lowercased().replacingOccurrences(of: "-", with: " ") }
    static func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }
    static func find(_ name: String) -> LibraryExercise? { index[key(name)] }
}

@MainActor private let thumbnails = NSCache<NSString, UIImage>()

/// Pictures you picked yourself. They replace the built-in one for that exercise.
@MainActor
final class OwnPictures: ObservableObject {
    static let shared = OwnPictures()
    @Published private(set) var version = 0
    private let folder = URL.documentsDirectory.appending(path: "pictures")

    private func file(_ name: String) -> URL {
        let safe = Library.key(name).map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        return folder.appending(path: safe + ".jpg")
    }
    func image(_ name: String) -> UIImage? { UIImage(contentsOfFile: file(name).path(percentEncoded: false)) }
    func set(_ image: UIImage?, for name: String) {
        if let image {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let scale = min(1, 1000 / max(image.size.width, image.size.height, 1))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let small = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            try? small.jpegData(compressionQuality: 0.88)?.write(to: file(name), options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: file(name))
        }
        thumbnails.removeObject(forKey: Library.key(name) as NSString)
        version += 1
    }
}

/// The round picture next to an exercise: yours, the drawing, or the muscle it works.
struct ExerciseThumb: View {
    @Environment(\.theme) private var theme
    var name: String
    var size: CGFloat = 46
    @ObservedObject private var own = OwnPictures.shared
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Circle().fill(.white)
            if let image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size)
            } else if let exercise = Library.find(name) {
                // No drawing of this one, so show where it works instead.
                BodyFigure(main: [exercise.muscle], also: Set(exercise.also), back: BodyFigure.isBack(exercise.muscle), drawing: true)
                    .padding(.vertical, size * 0.09)
            } else {
                Circle().fill(theme.highlight)
                Icon("dumbbell", size: size * 0.5).foregroundStyle(theme.onHighlight)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(theme.outline, lineWidth: outlineWidth) }
        .accessibilityHidden(true)
        .task(id: "\(name) \(own.version)") { await load() }
    }

    private func load() async {
        let key = Library.key(name) as NSString
        if let ready = thumbnails.object(forKey: key) { image = ready; return }
        let mine = own.image(name)
        let exercise = Library.find(name)
        guard mine != nil || exercise?.art == true else { image = nil; return }
        // The second drawing is the working position.
        let url = exercise?.picture(max(0, (exercise?.pics ?? 1) - 1))
        let made = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let full = mine ?? url.flatMap({ UIImage(contentsOfFile: $0.path(percentEncoded: false)) }) else { return nil }
            let k = 170 / max(1, min(full.size.width, full.size.height))
            return full.preparingThumbnail(of: CGSize(width: full.size.width * k, height: full.size.height * k))
        }.value
        guard let made, !Task.isCancelled else { return }
        thumbnails.setObject(made, forKey: key)
        image = made
    }
}

// MARK: The body with the trained muscles coloured in

struct BodyFigure: View {
    @Environment(\.theme) private var theme
    var main: Set<String>
    var also: Set<String> = []
    var back = false
    /// Grey and red like the exercise drawings, whatever the theme.
    var drawing = false

    static func isBack(_ muscle: String) -> Bool {
        ["Traps", "Upper back", "Lats", "Lower back", "Triceps", "Glutes", "Hamstrings", "Calves"].contains(muscle)
    }

    private struct Part {
        var muscle: String?
        var x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
        var turn: Double = 0
        var single = false
    }

    private static let shared: [Part] = [
        Part(x: 50, y: 13, w: 18, h: 23, single: true),
        Part(muscle: "Neck", x: 50, y: 27, w: 13, h: 13, single: true),
        Part(muscle: "Shoulders", x: 25, y: 46, w: 20, h: 21, turn: 25),
        Part(muscle: "Forearms", x: 11, y: 97, w: 12, h: 33, turn: 9),
        Part(x: 6.5, y: 119, w: 9, h: 14, turn: 8),
        Part(x: 36, y: 213, w: 15, h: 9, turn: -6)
    ]
    private static let front: [Part] = [
        Part(muscle: "Traps", x: 39, y: 35, w: 22, h: 9, turn: -22),
        Part(muscle: "Abductors", x: 30, y: 113, w: 13, h: 24, turn: 8),
        Part(muscle: "Abs", x: 36, y: 84, w: 14, h: 38, turn: -6),
        Part(muscle: "Abs", x: 50, y: 86, w: 22, h: 44, single: true),
        Part(muscle: "Chest", x: 39, y: 53, w: 24, h: 21, turn: -5),
        Part(muscle: "Biceps", x: 18, y: 70, w: 14.5, h: 31, turn: 9),
        Part(muscle: "Adductors", x: 45, y: 126, w: 12, h: 34, turn: -5),
        Part(muscle: "Quads", x: 35, y: 140, w: 21, h: 58, turn: 2),
        Part(muscle: "Calves", x: 35.5, y: 189, w: 15, h: 48)
    ]
    private static let rear: [Part] = [
        Part(muscle: "Lower back", x: 50, y: 95, w: 26, h: 27, single: true),
        Part(muscle: "Lats", x: 37, y: 78, w: 21, h: 38, turn: -9),
        Part(muscle: "Upper back", x: 40, y: 59, w: 21, h: 20, turn: -6),
        Part(muscle: "Traps", x: 43, y: 43, w: 16, h: 26, turn: -14),
        Part(muscle: "Triceps", x: 18, y: 70, w: 14.5, h: 31, turn: 9),
        Part(muscle: "Hamstrings", x: 36, y: 147, w: 21, h: 48, turn: 2),
        Part(muscle: "Glutes", x: 39, y: 115, w: 23, h: 24),
        Part(muscle: "Calves", x: 35.5, y: 189, w: 16, h: 47)
    ]

    var body: some View {
        Canvas { context, size in
            let k = min(size.width / 100, size.height / 220)
            context.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 220 * k) / 2)
            context.scaleBy(x: k, y: k)
            for part in Self.shared + (back ? Self.rear : Self.front) {
                for mirrored in part.single ? [false] : [false, true] {
                    let x = mirrored ? 100 - part.x : part.x
                    let turn = Angle.degrees(mirrored ? -part.turn : part.turn)
                    let box = CGRect(x: -part.w / 2, y: -part.h / 2, width: part.w, height: part.h)
                    let path = Path(roundedRect: box, cornerRadius: min(part.w, part.h) / 2, style: .continuous)
                        .applying(CGAffineTransform(rotationAngle: turn.radians))
                        .applying(CGAffineTransform(translationX: x, y: part.y))
                    context.fill(path, with: .color(color(part.muscle)))
                    context.stroke(path, with: .color(drawing ? .white : theme.background), lineWidth: 1.6)
                }
            }
        }
        .aspectRatio(100 / 220, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func color(_ muscle: String?) -> Color {
        let strong = drawing ? Color(hex: 0xF03A3A) : theme.isDark ? theme.action : theme.ink
        let plain = drawing ? Color(hex: 0xBCC3CD) : theme.notTaken
        guard let muscle else { return plain }
        if main.contains(muscle) { return strong }
        if also.contains(muscle) { return strong.opacity(0.5) }
        return plain
    }
}

// MARK: One exercise

struct ExerciseDetail: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var name: String
    @ObservedObject private var own = OwnPictures.shared
    @State private var chosen: PhotosPickerItem?
    private var exercise: LibraryExercise? { Library.find(name) }

    var body: some View {
        VStack(spacing: 0) {
            SheetBar(title: "Exercise") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    picture
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.title.bold())
                        if let exercise { Text(exercise.gear).foregroundStyle(theme.secondary) }
                    }
                    if let exercise { muscles(exercise) }
                    history
                    if let exercise, !exercise.how.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("How to do it").font(.title2.bold())
                            ForEach(Array(exercise.how.enumerated()), id: \.offset) { i, step in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text("\(i + 1)").font(.headline).frame(width: 22, alignment: .leading)
                                    Text(step)
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: raw) {
                    own.set(image, for: name)
                }
                chosen = nil
            }
        }
    }

    private var picture: some View {
        VStack(spacing: 10) {
            let mine = own.image(name)
            if let mine {
                Image(uiImage: mine).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 280)
                    .modifier(PictureFrame())
            } else if let exercise, exercise.pics > 0 {
                MovingPicture(exercise: exercise)
            }
            HStack(spacing: 10) {
                PhotosPicker(selection: $chosen, matching: .images) {
                    Text(mine == nil ? "Use my own picture" : "Change picture")
                }
                .buttonStyle(FlatButton(quiet: true, height: 42))
                if mine != nil {
                    Button("Remove") { own.set(nil, for: name) }
                        .buttonStyle(FlatButton(quiet: true, height: 42))
                        .frame(width: 110)
                }
            }
        }
    }

    private func muscles(_ exercise: LibraryExercise) -> some View {
        HStack(spacing: 24) {
            HStack(spacing: 8) {
                BodyFigure(main: [exercise.muscle], also: Set(exercise.also))
                BodyFigure(main: [exercise.muscle], also: Set(exercise.also), back: true)
            }
            .frame(height: 150)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Main muscle").font(.footnote).foregroundStyle(theme.secondary)
                    Text(exercise.muscle).font(.headline)
                }
                if !exercise.also.isEmpty {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Also works").font(.footnote).foregroundStyle(theme.secondary)
                        Text(exercise.also.joined(separator: ", ")).font(.headline)
                    }
                }
            }
        }
    }

    @ViewBuilder private var history: some View {
        let last = store.lastSets(name)
        if !last.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Last time").font(.title2.bold())
                Text(last.map { "\($0.weight.formatted()) lb x \($0.reps)" }.joined(separator: ", "))
            }
        }
    }
}

private struct PictureFrame: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(theme.outline, lineWidth: outlineWidth) }
    }
}

/// Swaps between the start and end position, like Hevy's moving pictures.
private struct MovingPicture: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var exercise: LibraryExercise

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.1)) { context in
            let end = !still && exercise.pics > 1 && Int(context.date.timeIntervalSinceReferenceDate / 1.1) % 2 == 1
            ZStack {
                picture(0)
                picture(1).opacity(end ? 1 : 0).animation(.easeInOut(duration: 0.35), value: end)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: exercise.art == true ? 280 : nil)
        .modifier(PictureFrame())
        .accessibilityHidden(true)
    }

    @ViewBuilder private func picture(_ i: Int) -> some View {
        if let url = exercise.picture(i), let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) {
            Image(uiImage: image).resizable().scaledToFit()
        }
    }
}

// MARK: The library

/// The library. Give it `add` to pick exercises, or leave it out to just look around.
struct LibrarySheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var add: (([String]) -> Void)?
    @State private var search = ""
    @State private var muscle: String?
    @State private var gear: String?
    @State private var picked: [String] = []
    @State private var detail: Shown?

    private struct Shown: Identifiable { var id: String }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var filtering: Bool { !query.isEmpty || muscle != nil || gear != nil }

    private var results: [LibraryExercise] {
        let words = Library.plain(query).split(separator: " ").map(String.init)
        let list = Library.all.filter { exercise in
            (muscle == nil || exercise.muscle == muscle) && (gear == nil || exercise.gear == gear)
                && words.allSatisfy { exercise.words.contains($0) }
        }
        // Exercises with all the words in their name come first, then the common ones.
        func rank(_ exercise: LibraryExercise) -> Int {
            let name = Library.plain(exercise.name)
            return (words.allSatisfy { name.contains($0) } ? 0 : 2) + (exercise.top == true ? 0 : 1)
        }
        return (0..<4).flatMap { level in list.filter { rank($0) == level } }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetBar(title: add == nil ? "Exercise library" : "Add exercises") { dismiss() }
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Icon("search", size: 20)
                    TextField("Search exercises", text: $search,
                              prompt: Text("Search exercises").foregroundStyle(theme.secondary))
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                    if !search.isEmpty {
                        Button { search = "" } label: { Icon("close", size: 14).frame(width: 36, height: 44) }
                            .buttonStyle(Press())
                            .accessibilityLabel("Clear search")
                    }
                }
                .padding(.leading, 18)
                .padding(.trailing, 10)
                .frame(height: 50)
                .background(theme.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(theme.outline, lineWidth: outlineWidth) }
                HStack(spacing: 10) {
                    filter("All equipment", Library.gear, $gear)
                    filter("All muscles", Library.muscles, $muscle)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if filtering {
                        let found = results
                        custom(found)
                        if !found.isEmpty { heading("\(found.count) \(found.count == 1 ? "exercise" : "exercises")") }
                        ForEach(found) { row($0.name) }
                    } else {
                        let recent = store.recentExercises
                        if !recent.isEmpty {
                            heading("Recent")
                            ForEach(recent, id: \.self) { row($0) }
                        }
                        heading("Popular")
                        ForEach(Library.popular) { row($0.name) }
                        heading("Everything else")
                        ForEach(Library.all.filter { $0.top != true }) { row($0.name) }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let add, !picked.isEmpty {
                Button(picked.count == 1 ? "Add 1 exercise" : "Add \(picked.count) exercises") {
                    add(picked)
                    dismiss()
                }
                .buttonStyle(FlatButton())
                .contentTransition(.numericText())
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: picked)
        .sheet(item: $detail) { ExerciseDetail(name: $0.id).styled(store) }
    }

    private func filter(_ all: String, _ options: [String], _ value: Binding<String?>) -> some View {
        Menu {
            Picker(all, selection: value) {
                Text(all).tag(String?.none)
                ForEach(options, id: \.self) { Text($0).tag(String?.some($0)) }
            }
        } label: {
            Text(value.wrappedValue ?? all)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(value.wrappedValue == nil ? theme.ink : theme.onAction)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(value.wrappedValue == nil ? theme.quietButton : theme.action, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(theme.isDark ? Color.clear : theme.outline, lineWidth: outlineWidth)
                }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.medium)).foregroundStyle(theme.secondary)
            .padding(.top, 16).padding(.bottom, 4)
    }

    /// Anything the library doesn't have can still be added by name.
    @ViewBuilder private func custom(_ found: [LibraryExercise]) -> some View {
        if add != nil, !query.isEmpty, Library.find(query) == nil {
            Button { toggle(query) } label: {
                HStack(spacing: 14) {
                    Icon(picked.contains(query) ? "check" : "plus", size: 20).frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Create “\(query)”").font(.headline)
                        Text(found.isEmpty ? "It's not in the library" : "If it's not in the list below")
                            .font(.footnote).foregroundStyle(theme.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 66)
                .contentShape(Rectangle())
            }
            .buttonStyle(Press(scale: 0.97))
        }
    }

    private func toggle(_ name: String) {
        UISelectionFeedbackGenerator().selectionChanged()
        if let i = picked.firstIndex(of: name) { picked.remove(at: i) } else { picked.append(name) }
    }

    private func row(_ name: String) -> some View {
        let on = picked.contains(name)
        return HStack(spacing: 0) {
            Button {
                if add == nil { detail = Shown(id: name) } else { toggle(name) }
            } label: {
                HStack(spacing: 14) {
                    ExerciseThumb(name: name, size: 50)
                        .overlay {
                            if on {
                                Circle().fill(theme.action)
                                    .overlay { Icon("check", size: 22).foregroundStyle(theme.onAction) }
                                    .overlay { Circle().strokeBorder(theme.actionOutline, lineWidth: outlineWidth) }
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.headline).multilineTextAlignment(.leading)
                        Text(Library.find(name)?.muscle ?? "Your own").font(.footnote).foregroundStyle(theme.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 66)
                .contentShape(Rectangle())
            }
            .buttonStyle(Press(scale: 0.97))
            .accessibilityAddTraits(on ? .isSelected : [])
            if add != nil {
                Button { detail = Shown(id: name) } label: {
                    Icon("info", size: 20).foregroundStyle(theme.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityLabel("About \(name)")
            }
        }
    }
}

/// The close button and title on top of a sheet.
struct SheetBar: View {
    var title: String
    var close: () -> Void
    var body: some View {
        HStack {
            Button(action: close) {
                Icon("close", size: 20).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel("Close")
            Spacer()
            Text(title).font(.headline)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }
}
