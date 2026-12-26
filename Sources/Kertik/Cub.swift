import SwiftUI

/// How the cub is. It gets hungry and bored slowly, rests by itself, and nothing bad ever happens to it.
@MainActor final class CubStore: ObservableObject {
    /// From 0 to 100.
    struct Life: Codable, Equatable { var food = 80.0, mood = 70.0, energy = 60.0, treats = 7, born = Date(), seen = Date() }
    @Published private(set) var life: Life { didSet { defaults.set(try? JSONEncoder().encode(life), forKey: "cub") } }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        life = defaults.data(forKey: "cub").flatMap { try? JSONDecoder().decode(Life.self, from: $0) } ?? Life()
    }

    nonisolated static func later(_ life: Life, at now: Date) -> Life {
        let hours = max(0, now.timeIntervalSince(life.seen)) / 3600
        var new = life
        (new.food, new.mood, new.energy, new.seen) = (max(5, life.food - 4 * hours), max(5, life.mood - 2.5 * hours), min(100, life.energy + 12 * hours), now)
        return new
    }
    private func change(_ now: Date, _ how: (inout Life) -> Void) {
        var new = Self.later(life, at: now)
        how(&new)
        life = new
    }

    func refresh(now: Date = Date()) { change(now) { _ in } }
    func feed(now: Date = Date()) {
        guard life.treats > 0, life.food < 100 else { return }
        change(now) { ($0.food, $0.treats) = (min(100, $0.food + 25), $0.treats - 1) }
    }
    func play(now: Date = Date()) { change(now) { ($0.mood, $0.energy) = (min(100, $0.mood + 15), max(0, $0.energy - 10)) } }
    /// For a game played to its end, or a whole pomodoro.
    func earn(now: Date = Date()) { change(now) { $0.treats = min(20, $0.treats + 1) } }

    var isTired: Bool { life.energy < 10 }
    func day(at now: Date = Date()) -> Int { CountdownStore.days(to: now, from: life.born) + 1 }
    var wish: String { isTired ? "So sleepy…" : life.food < 30 ? "I am hungry" : life.mood < 45 ? "Play with me?" : "Hi there!" }
}

struct CubCare: View {
    @ObservedObject var cub: CubStore
    /// While it does something: what it says, where it is, and where the yarn is.
    @State private var words: String?
    @State private var mood = PetView.Mood.calm
    @State private var place: CGFloat = 0
    @State private var yarn: CGFloat?
    @State private var isBusy = false
    @State private var facesLeft = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let far: CGFloat = 150

    var body: some View {
        let life = cub.life
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Kertik").font(.system(size: 15, weight: .bold))
                Text("Day \(cub.day())").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("^[\(life.treats) treat](inflect: true)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).help("A finished game or pomodoro earns one more")
            }
            bar("Food", "fork.knife", life.food)
            bar("Mood", "heart.fill", life.mood)
            bar("Energy", "bolt.fill", life.energy)
            HStack(spacing: 6) {
                Button("Feed", action: feed).buttonStyle(PillButton()).disabled(life.treats == 0 || life.food > 99)
                Button("Throw yarn", action: throwYarn).buttonStyle(PillButton(prominent: true)).disabled(cub.isTired)
            }
            .disabled(isBusy).padding(.top, 2)
            Spacer(minLength: 0)
        }
        .overlay(alignment: .bottomLeading) {
            ZStack(alignment: .bottomLeading) {
                if let yarn { Yarn().frame(width: 14, height: 14).offset(x: yarn + 40) }
                PetView(mood: mood, pixel: 2, facesLeft: facesLeft).offset(x: place)
                Text(words ?? cub.wish).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black).lineLimit(1).fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 3).background(.white, in: Capsule())
                    // On the side with more room.
                    .offset(x: place > 60 ? place - 74 : place + 56, y: -20)
                    .opacity(yarn == nil || words != nil ? 1 : 0)
            }
            .offset(y: 9)
        }
        .onAppear { cub.refresh() }
        .onChange(of: cub.isTired, initial: true) { if !isBusy { rest() } }
    }

    private func bar(_ name: String, _ icon: String, _ value: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 9)).frame(width: 12)
            Text(name).font(.system(size: 11, weight: .medium)).frame(width: 42, alignment: .leading)
            GeometryReader { area in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(value < 30 ? AnyShapeStyle(Color.orange) : AnyShapeStyle(iceGradient)).frame(width: max(5, area.size.width * value / 100))
                }
            }
            .frame(height: 5)
            Text("\(Int(value))").font(.system(size: 11, weight: .medium).monospacedDigit()).frame(width: 24, alignment: .trailing)
        }
        .foregroundStyle(.white.opacity(0.9))
        .accessibilityElement(children: .combine)
    }

    private func rest() { mood = cub.isTired ? .sleep : .calm }

    private func feed() {
        cub.feed()
        Task {
            (isBusy, words, mood) = (true, "Yum!", .dance)
            try? await Task.sleep(for: .seconds(1.8))
            (isBusy, words) = (false, nil)
            rest()
        }
    }

    private func throwYarn() {
        Task {
            isBusy = true
            yarn = 0
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { yarn = Self.far }
            try? await Task.sleep(for: .seconds(0.35))
            mood = .run
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.9)) { place = Self.far }
            try? await Task.sleep(for: .seconds(0.9))
            cub.play()
            (mood, words) = (.dance, "Got it!")
            try? await Task.sleep(for: .seconds(1.6))
            (yarn, words) = (nil, nil)
            (mood, facesLeft) = (.run, true)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1)) { place = 0 }
            try? await Task.sleep(for: .seconds(1))
            (isBusy, facesLeft) = (false, false)
            rest()
        }
    }
}

private struct Yarn: View {
    var body: some View {
        Circle().fill(LinearGradient(colors: [Color(hex: "FF8CA8"), Color(hex: "D9527A")], startPoint: .top, endPoint: .bottom))
            .overlay { ForEach([-35.0, 0, 35], id: \.self) { Ellipse().stroke(.white.opacity(0.5), lineWidth: 1).scaleEffect(x: 0.45).rotationEffect(.degrees($0)) } }
            .clipShape(Circle())
    }
}
