import SwiftUI

/// Beside every board: the way out, the score and what to do.
private struct Table<Board: View>: View {
    let score: String, best: String?, hint: String, isOver: Bool
    let onQuit: () -> Void, onAgain: () -> Void
    @ViewBuilder let board: Board

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                IconButton("Back", icon: "chevron.left", action: onQuit).padding(.leading, -8)
                PixelTime(text: score, pixel: 4)
                if let best { Text(best).font(.system(size: 12, weight: .medium)) }
                Text(hint).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                if isOver { Button("Play again", action: onAgain).buttonStyle(PillButton(prominent: true)).fixedSize() }
            }
            .frame(width: 112, alignment: .leading)
            board.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private func key(_ event: NSEvent) -> KeyEquivalent? {
    [123: .leftArrow, 124: .rightArrow, 125: .downArrow, 126: .upArrow, 49: .space, 36: .return, 48: .tab, 51: .delete, 53: .escape][event.keyCode]
}

// MARK: - 2048

struct MergeView: View {
    /// The game goes on after the notch has been closed.
    static var kept: MergeGame?
    @State private var game = kept ?? MergeGame()
    @AppStorage("best2048") private var best = 0
    let onEnd: () -> Void, onStart: () -> Void, onQuit: () -> Void
    private static let cell: CGFloat = 46, gap: CGFloat = 5
    private static let colors = ["4F6BA8", "4C84C4", "4FA3DB", "56C2E6", "62D6C6", "7BD98B", "B9D860", "F2D24B", "FFB454", "FF8F6B", "FF7BA5"]

    var body: some View {
        Table(score: "\(game.score)", best: best > 0 ? "Best \(best)" : nil, hint: game.isOver ? "No moves left" : "The arrow keys push all the tiles. Equal ones become one.", isOver: game.isOver, onQuit: onQuit, onAgain: again) {
            let side = Self.cell * 4 + Self.gap * 3
            ZStack(alignment: .topLeading) {
                ForEach(0..<16, id: \.self) { place in
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.09)).frame(width: Self.cell, height: Self.cell).offset(Self.offset(place))
                }
                ForEach(game.tiles.enumerated().compactMap { place, tile in tile.map { (place: place, tile: $0) } }, id: \.tile.id) { place, tile in
                    let step = tile.value.trailingZeroBitCount - 1
                    Text("\(tile.value)").font(.system(size: tile.value > 999 ? 15 : 19, weight: .bold)).foregroundStyle(step < 3 ? .white : .black.opacity(0.75))
                        .frame(width: Self.cell, height: Self.cell)
                        .background(Color(hex: Self.colors[min(step, Self.colors.count - 1)]), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .offset(Self.offset(place))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .opacity(game.isOver ? 0.5 : 1)
            .background { InputArea(onKey: press) }
        }
        .onAppear(perform: onStart)
        .onDisappear { Self.kept = game.isOver || game.score == 0 ? nil : game }
    }

    private static func offset(_ place: Int) -> CGSize { CGSize(width: CGFloat(place % 4) * (cell + gap), height: CGFloat(place / 4) * (cell + gap)) }

    private func press(_ event: NSEvent) -> Bool {
        guard let key = key(event) else { return false }
        if key == .escape { onQuit(); return true }
        if key == .space, game.isOver { again(); return true }
        guard let way = [.leftArrow: MergeGame.Way.left, .rightArrow: .right, .upArrow: .up, .downArrow: .down][key], !game.isOver else { return false }
        withAnimation(.snappy(duration: 0.14)) { game.move(way) }
        if game.isOver {
            best = max(best, game.score)
            onEnd()
        }
        return true
    }
    private func again() {
        game = MergeGame()
        onStart()
    }
}

// MARK: - Blocks

struct BlocksView: View {
    static var kept: BlocksGame?
    @State private var game = kept ?? BlocksGame()
    @State private var round = 0
    @AppStorage("bestBlocks") private var best = 0
    let onEnd: () -> Void, onStart: () -> Void, onQuit: () -> Void
    private static let cell: CGFloat = 13
    private static let colors = [Color.ice, Color(hex: "FFD166"), .lavender, Color(hex: "7BD98B"), Color(hex: "FF7BA5"), Color(hex: "5C9EF5"), Color(hex: "FF9A62")]

    var body: some View {
        Table(score: "\(game.score)", best: best > 0 ? "Best \(best)" : nil, hint: game.isOver ? "The blocks reached the top" : "← → move, ↑ turns, ↓ goes faster, space drops", isOver: game.isOver, onQuit: onQuit, onAgain: again) {
            HStack(alignment: .top, spacing: 18) {
                Canvas { canvas, _ in draw(canvas) }
                    .frame(width: Self.cell * CGFloat(BlocksGame.columns), height: Self.cell * CGFloat(BlocksGame.rows))
                    .background(.black.opacity(0.35)).border(.white.opacity(0.15)).opacity(game.isOver ? 0.5 : 1)
                    .background { InputArea(onKey: press) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Next").font(.system(size: 12, weight: .semibold))
                    Canvas { canvas, _ in for cell in BlocksGame.cells(of: .init(kind: game.next, x: 0, y: 0)) { block(canvas, cell.x, cell.y, Self.colors[game.next]) } }
                        .frame(width: Self.cell * 4, height: Self.cell * 2 + 2)
                    Text("Level \(game.level)").font(.system(size: 12, weight: .semibold)).padding(.top, 8)
                    Text("^[\(game.lines) line](inflect: true)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                }
                .frame(width: 80, alignment: .leading)
            }
        }
        .onAppear(perform: onStart)
        .onDisappear { Self.kept = game.isOver || game.score == 0 ? nil : game }
        .task(id: round) {
            while !Task.isCancelled, !game.isOver {
                try? await Task.sleep(for: .seconds(game.pace))
                if !Task.isCancelled { play { $0.step() } }
            }
        }
    }

    private func block(_ canvas: GraphicsContext, _ x: Int, _ y: Int, _ color: Color) {
        canvas.fill(Path(roundedRect: CGRect(x: CGFloat(x) * Self.cell + 0.5, y: CGFloat(y) * Self.cell + 0.5, width: Self.cell - 1, height: Self.cell - 1), cornerRadius: 3), with: .color(color))
    }
    private func draw(_ canvas: GraphicsContext) {
        for (n, kind) in game.cells.enumerated() where kind > 0 { block(canvas, n % BlocksGame.columns, n / BlocksGame.columns, Self.colors[kind - 1]) }
        for cell in BlocksGame.cells(of: game.shadow) { block(canvas, cell.x, cell.y, .white.opacity(0.15)) }
        for cell in BlocksGame.cells(of: game.piece) { block(canvas, cell.x, cell.y, Self.colors[game.piece.kind]) }
    }

    private func play(_ move: (inout BlocksGame) -> Void) {
        guard !game.isOver else { return }
        move(&game)
        if game.isOver {
            best = max(best, game.score)
            onEnd()
        }
    }
    private func press(_ event: NSEvent) -> Bool {
        switch key(event) {
        case .leftArrow: play { $0.move(-1) }
        case .rightArrow: play { $0.move(1) }
        case .upArrow: if !event.isARepeat { play { $0.turn() } }
        case .downArrow: play { $0.step() }
        case .space: if !event.isARepeat { game.isOver ? again() : play { $0.drop() } }
        case .escape: onQuit()
        default: return false
        }
        return true
    }
    private func again() {
        game = BlocksGame()
        round += 1
        onStart()
    }
}

// MARK: - Minesweeper

struct MinesView: View {
    static var kept: (game: MinesGame, seconds: TimeInterval)?
    @State private var game = kept?.game ?? MinesGame()
    @State private var start = kept.map { Date(timeIntervalSinceNow: -$0.seconds) }
    @State private var time = 0
    /// In seconds; 0 is never won.
    @AppStorage("bestMines") private var best = 0
    let onEnd: () -> Void, onStart: () -> Void, onQuit: () -> Void
    private static let cell: CGFloat = 22
    private static let colors = ["8CCCFF", "7BD98B", "FF8F6B", "B8A8FF", "FFD166", "62D6C6", "FF7BA5", "FFFFFF"].map(Color.init(hex:))

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = game.isOver ? time : start.map { Int(context.date.timeIntervalSince($0)) } ?? 0
            Table(score: clockText(Double(max(0, now))), best: best > 0 ? "Best \(clockText(Double(best)))" : nil,
                  hint: game.isWon ? "Every mine found" : game.isOver ? "That was a mine" : "\(MinesGame.count - game.flags.count) mines left. A right click or Control-click puts a flag.", isOver: game.isOver, onQuit: onQuit, onAgain: again) { board }
        }
        .onAppear(perform: onStart)
        .onDisappear { Self.kept = game.isOver ? nil : start.map { (game, Date().timeIntervalSince($0)) } }
    }

    private var board: some View {
        Canvas { canvas, _ in
            for place in 0..<MinesGame.columns * MinesGame.rows {
                let rect = CGRect(x: CGFloat(place % MinesGame.columns) * Self.cell, y: CGFloat(place / MinesGame.columns) * Self.cell, width: Self.cell, height: Self.cell).insetBy(dx: 1, dy: 1)
                let isOpen = game.open.contains(place), isMine = game.isOver && game.mines.contains(place)
                canvas.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(game.hit == place ? .red : .white.opacity(isOpen ? 0.06 : 0.24)))
                let number = isOpen ? game.number(place) : 0
                let mark: Text? = game.flags.contains(place) ? Text(Image(systemName: "flag.fill")).font(.system(size: 11)).foregroundStyle(.orange)
                    : isMine ? Text(Image(systemName: "burst.fill")).font(.system(size: 11)).foregroundStyle(.white)
                    : number > 0 ? Text("\(number)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Self.colors[number - 1]) : nil
                if let mark { canvas.draw(mark, at: CGPoint(x: rect.midX, y: rect.midY)) }
            }
        }
        .frame(width: Self.cell * CGFloat(MinesGame.columns), height: Self.cell * CGFloat(MinesGame.rows))
        .overlay {
            InputArea(onKey: { event in
                guard key(event) == .escape || key(event) == .space && game.isOver else { return false }
                key(event) == .escape ? onQuit() : again()
                return true
            }, onClick: { point, isRight in
                let (x, y) = (Int(point.x / Self.cell), Int(point.y / Self.cell))
                guard 0..<MinesGame.columns ~= x, 0..<MinesGame.rows ~= y, !game.isOver else { return }
                let place = y * MinesGame.columns + x
                if isRight { return game.flag(place) }
                if start == nil { start = Date() }
                game.dig(place)
                guard game.isOver else { return }
                time = Int(Date().timeIntervalSince(start!))
                if game.isWon { best = best == 0 ? max(time, 1) : min(best, max(time, 1)) }
                onEnd()
            })
        }
    }
    private func again() {
        (game, start) = (MinesGame(), nil)
        onStart()
    }
}

// MARK: - Typing

struct TypingView: View {
    @State private var test = TypingTest()
    @State private var isOver = false
    @State private var isForeign = false
    @AppStorage("bestTyping") private var best = 0
    let onEnd: () -> Void, onStart: () -> Void, onQuit: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconButton("Back", icon: "chevron.left", action: onQuit).padding(.leading, -8)
                    PixelTime(text: "\(Int(test.left(at: context.date).rounded(.up)))", pixel: 3)
                    Text("\(test.pace(at: context.date)) words a minute").font(.system(size: 13, weight: .semibold)).padding(.leading, 6)
                    Spacer()
                    if best > 0 { Text("Best \(best)").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7)) }
                }
                VStack(alignment: .leading, spacing: 5) {
                    let place = test.place
                    ForEach(place.line..<min(place.line + 3, test.lines.count), id: \.self) { line($0, before: place.before, isCurrent: $0 == place.line) }
                }
                .font(.system(size: 16)).fontDesign(.monospaced).opacity(isOver ? 0.4 : 1)
                HStack {
                    Text(isOver ? "Time is up" : isForeign ? "Switch the keyboard to English letters" : test.start == nil ? "Just type. Tab starts again" : "Tab starts again").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    if isOver { Button("Again", action: again).buttonStyle(PillButton(prominent: true)) }
                }
            }
            .onChange(of: test.left(at: context.date) == 0) { _, isUp in
                guard isUp, !isOver else { return }
                isOver = true
                best = max(best, test.pace(at: Date()))
                onEnd()
            }
        }
        .background { InputArea(onKey: press) }
        .onAppear(perform: onStart)
    }

    private func line(_ n: Int, before: Int, isCurrent: Bool) -> Text {
        let letters = test.lines[n]
        guard isCurrent else { return Text(String(letters)).foregroundStyle(.white.opacity(0.5)) }
        let done = test.typed.count - before
        return letters.enumerated().reduce(Text(verbatim: "")) { text, next in
            let (at, letter) = next, isRight = at >= done || test.typed[before + at] == letter
            // A wrong space would not be seen without its line.
            let piece = Text(String(letter)).foregroundStyle(!isRight ? Color(hex: "FF7BA5") : at < done ? .white : .white.opacity(0.5))
            return text + (at == done ? piece.underline(color: .ice) : isRight ? piece : piece.underline())
        }
    }

    private func press(_ event: NSEvent) -> Bool {
        switch key(event) {
        case .escape: onQuit()
        case .tab: again()
        case .delete: test.erase(at: Date())
        default:
            guard event.modifierFlags.isDisjoint(with: [.command, .control]), let letter = event.characters?.first, letter.isLetter || letter == " " else { return false }
            isForeign = !letter.isASCII
            if !isForeign { test.type(letter, at: Date()) }
        }
        return true
    }
    private func again() {
        (test, isOver) = (TypingTest(), false)
        onStart()
    }
}

// MARK: - Darts

struct DartsView: View {
    @State private var game = DartsGame(now: Date())
    @AppStorage("bestDarts") private var best = 0
    let onEnd: () -> Void, onStart: () -> Void, onQuit: () -> Void
    private static let radius: CGFloat = 68

    var body: some View {
        Table(score: "\(game.score)", best: best > 0 ? "Best \(best)" : nil, hint: game.isOver ? "" : "Space or a click stops what moves", isOver: game.isOver, onQuit: onQuit, onAgain: again) {
            HStack(spacing: 30) {
                HStack(spacing: 24) {
                    target
                    strength
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text((0..<DartsGame.darts).map { $0 < DartsGame.darts - game.thrown.count ? "▲" : "△" }.joined(separator: " ")).foregroundStyle(Color.ice)
                        .accessibilityLabel("\(DartsGame.darts - game.thrown.count) darts left")
                    Text(words).font(.system(size: 15, weight: .bold))
                    if !game.isOver {
                        ForEach(["Left or right", "Up or down", "Power, stop in the green"].enumerated().map { $0 }, id: \.offset) { n, step in
                            Text(step).font(.system(size: 12, weight: n == game.aim.count ? .bold : .regular)).foregroundStyle(.white.opacity(n == game.aim.count ? 1 : 0.55))
                        }
                    }
                }
                .frame(width: 170, alignment: .leading)
            }
        }
        .background {
            InputArea(onKey: { event in
                switch key(event) {
                case .space: if !event.isARepeat { game.isOver ? again() : stop() }
                case .escape: onQuit()
                default: return false
                }
                return true
            }, onClick: { _, _ in stop() })
        }
        .onAppear {
            game = DartsGame(now: Date())
            onStart()
        }
    }

    private var words: String {
        if game.isOver { return "Monday had enough" }
        guard let last = game.thrown.last else { return "Rough Monday?" }
        return [50: "Right on the nose, 50", 25: "Ouch, 25", 10: "Close, 10", 5: "Just about, 5"][last.points] ?? "Missed"
    }

    /// Only what moves is drawn anew with every frame.
    private func moving(_ content: @escaping (Double) -> some View) -> some View {
        TimelineView(.animation(paused: game.isOver)) { content(game.swing(at: $0.date)) }
    }

    private var target: some View {
        let r = Self.radius
        return ZStack {
            ForEach(Array(DartsGame.rings.reversed().enumerated()), id: \.offset) { n, ring in
                Circle().fill([Color(hex: "2A3C78"), Color(hex: "DCE8FF"), Color(hex: "4C84C4"), Color(hex: "FF7BA5")][n]).frame(width: r * 2 * ring.reach, height: r * 2 * ring.reach)
            }
            Text("⏰").font(.system(size: 34)).opacity(0.9)
            Text("Monday").font(.system(size: 11, weight: .bold)).foregroundStyle(.black).padding(.horizontal, 7).padding(.vertical, 2)
                .background(Color(hex: "FFD166"), in: RoundedRectangle(cornerRadius: 4)).rotationEffect(.degrees(-4)).offset(y: r * 0.72)
            ForEach(Array(game.thrown.enumerated()), id: \.offset) { _, dart in
                Circle().fill(.black).overlay(Circle().stroke(.white, lineWidth: 1.5)).frame(width: 8, height: 8).offset(x: dart.x * r, y: -dart.y * r)
            }
            if !game.isOver {
                moving { Rectangle().fill(Color.orange).frame(width: 2, height: r * 2 + 8).offset(x: (game.aim.first ?? $0) * r) }
                if game.aim.count > 0 { moving { Rectangle().fill(Color.orange).frame(width: r * 2 + 8, height: 2).offset(y: -(game.aim.count > 1 ? game.aim[1] : $0) * r) } }
            }
        }
        .frame(width: r * 2 + 8, height: r * 2 + 8)
        .accessibilityHidden(true)
    }

    private var strength: some View {
        let height = Self.radius * 2, green = DartsGame.green
        return ZStack(alignment: .bottom) {
            Capsule().fill(.white.opacity(0.15))
            Rectangle().fill(Color(hex: "7BD98B")).frame(height: height * (green.upperBound - green.lowerBound)).offset(y: -height * green.lowerBound)
            moving { Rectangle().fill(.white).frame(height: 3).offset(y: game.aim.count == 2 ? -(height - 3) * DartsGame.power($0) : 0) }
        }
        .frame(width: 14, height: height).clipShape(Capsule())
    }

    private func stop() {
        guard !game.isOver else { return }
        game.stop(at: Date())
        if game.isOver {
            best = max(best, game.score)
            onEnd()
        }
    }
    private func again() {
        game = DartsGame(now: Date())
        onStart()
    }
}
