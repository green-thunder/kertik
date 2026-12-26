import Foundation

// The rules of the games on a board. Like those in Games.swift they know nothing of drawing.

/// 2048: equal tiles that meet become one.
struct MergeGame {
    enum Way: CaseIterable { case left, right, up, down }
    /// `id` follows a tile as it moves.
    struct Tile: Equatable, Identifiable { let id: Int; var value: Int }

    /// Row by row from the top.
    private(set) var tiles: [Tile?]
    private(set) var score = 0
    private var made = 0

    init(_ values: [Int] = []) {
        tiles = Array(repeating: nil, count: 16)
        for (place, value) in values.enumerated() where value > 0 { put(value, at: place) }
        if values.isEmpty { for _ in 0..<2 { addOne() } }
    }

    private mutating func put(_ value: Int, at place: Int) {
        made += 1
        tiles[place] = Tile(id: made, value: value)
    }
    private mutating func addOne() {
        if let place = tiles.indices.filter({ tiles[$0] == nil }).randomElement() { put(.random(in: 0..<10) == 0 ? 4 : 2, at: place) }
    }

    /// Each row in the order its tiles arrive at the wall.
    private static func lines(_ way: Way) -> [[Int]] {
        (0..<4).map { line in
            let places = (0..<4).map { way == .left || way == .right ? line * 4 + $0 : $0 * 4 + line }
            return way == .left || way == .up ? places : places.reversed()
        }
    }

    private func moved(_ way: Way) -> (tiles: [Tile?], gain: Int) {
        var new = tiles, gain = 0
        for line in Self.lines(way) {
            var row: [Tile] = [], canMerge = false
            for tile in line.compactMap({ tiles[$0] }) {
                if canMerge, row.last?.value == tile.value {
                    row[row.count - 1] = Tile(id: tile.id, value: tile.value * 2)
                    gain += tile.value * 2
                    canMerge = false // once a move
                } else {
                    row.append(tile)
                    canMerge = true
                }
            }
            for (n, place) in line.enumerated() { new[place] = n < row.count ? row[n] : nil }
        }
        return (new, gain)
    }

    var isOver: Bool { Way.allCases.allSatisfy { moved($0).tiles == tiles } }

    /// A move that moves nothing does not count.
    mutating func move(_ way: Way) {
        let new = moved(way)
        guard new.tiles != tiles else { return }
        tiles = new.tiles
        score += new.gain
        addOne()
    }
}

/// Falling blocks: a full row goes.
struct BlocksGame {
    static let columns = 10, rows = 20
    /// Where the cells of each kind are, in a square of that size.
    private static let kinds: [(size: Int, cells: [(x: Int, y: Int)])] = [
        (4, [(0, 1), (1, 1), (2, 1), (3, 1)]), (2, [(0, 0), (1, 0), (0, 1), (1, 1)]), (3, [(1, 0), (0, 1), (1, 1), (2, 1)]),
        (3, [(1, 0), (2, 0), (0, 1), (1, 1)]), (3, [(0, 0), (1, 0), (1, 1), (2, 1)]), (3, [(0, 0), (0, 1), (1, 1), (2, 1)]), (3, [(2, 0), (0, 1), (1, 1), (2, 1)]),
    ]
    struct Piece { var kind: Int, turns = 0, x = 3, y = 0 }

    /// Row by row from the top: 0 is empty, otherwise the kind it came from, counted from 1.
    private(set) var cells = [Int](repeating: 0, count: columns * rows)
    private(set) var piece: Piece, next: Int, score = 0, lines = 0, isOver = false
    private var bag: [Int] = []

    init(cells: [Int]? = nil, kind: Int? = nil) {
        (piece, next) = (Piece(kind: 0), 0)
        if let cells { self.cells = cells }
        next = kind ?? draw()
        bring()
    }

    /// All seven come before any comes again.
    private mutating func draw() -> Int {
        if bag.isEmpty { bag = Self.kinds.indices.shuffled() }
        return bag.removeLast()
    }
    private mutating func bring() {
        piece = Piece(kind: next, x: (Self.columns - Self.kinds[next].size) / 2)
        next = draw()
        isOver = !fits(piece)
    }

    static func cells(of piece: Piece) -> [(x: Int, y: Int)] {
        let (size, cells) = kinds[piece.kind]
        return cells.map { cell in
            let turned = (0..<piece.turns % 4).reduce(cell) { cell, _ in (size - 1 - cell.y, cell.x) }
            return (piece.x + turned.x, piece.y + turned.y)
        }
    }
    private func fits(_ piece: Piece) -> Bool {
        Self.cells(of: piece).allSatisfy { 0..<Self.columns ~= $0.x && 0..<Self.rows ~= $0.y && cells[$0.y * Self.columns + $0.x] == 0 }
    }
    private mutating func attempt(_ change: (inout Piece) -> Void) -> Bool {
        var new = piece
        change(&new)
        guard !isOver, fits(new) else { return false }
        piece = new
        return true
    }

    mutating func move(_ columns: Int) { _ = attempt { $0.x += columns } }
    mutating func turn() {
        // Beside a wall or another block it makes room for itself.
        for aside in [0, -1, 1, -2, 2] where attempt({ $0.turns += 1; $0.x += aside }) { return }
    }
    /// One row down. False once it has landed.
    @discardableResult mutating func step() -> Bool {
        guard !isOver, !attempt({ $0.y += 1 }) else { return !isOver }
        for cell in Self.cells(of: piece) { cells[cell.y * Self.columns + cell.x] = piece.kind + 1 }
        let left = (0..<Self.rows).map { Array(cells[$0 * Self.columns..<($0 + 1) * Self.columns]) }.filter { $0.contains(0) }, full = Self.rows - left.count
        cells = Array(repeating: 0, count: full * Self.columns) + left.joined()
        score += [0, 100, 300, 500, 800][full] * level
        lines += full
        bring()
        return false
    }
    mutating func drop() { while step() { score += 1 } }
    /// Where it would land.
    var shadow: Piece {
        var low = piece
        while true {
            var lower = low
            lower.y += 1
            guard fits(lower) else { return low }
            low = lower
        }
    }

    var level: Int { lines / 10 + 1 }
    /// Seconds for one row.
    var pace: Double { max(0.07, 0.75 * pow(0.82, Double(level - 1))) }
}

struct MinesGame {
    static let columns = 20, rows = 9, count = 26
    private(set) var mines: Set<Int>
    private(set) var open: Set<Int> = [], flags: Set<Int> = []
    private(set) var hit: Int?

    init(mines: Set<Int> = []) { self.mines = mines }

    var isWon: Bool { hit == nil && open.count == Self.columns * Self.rows - mines.count }
    var isOver: Bool { hit != nil || isWon }

    static func around(_ place: Int) -> [Int] {
        let (x, y) = (place % columns, place / columns)
        return (-1...1).flatMap { dy in (-1...1).map { (x + $0, y + dy) } }.filter { $0 != (x, y) && 0..<columns ~= $0.0 && 0..<rows ~= $0.1 }.map { $0.1 * columns + $0.0 }
    }
    func number(_ place: Int) -> Int { Self.around(place).filter(mines.contains).count }

    mutating func flag(_ place: Int) {
        if !isOver, !open.contains(place) { flags.formSymmetricDifference([place]) }
    }
    /// Opening a number that has all its flags opens the rest around it.
    mutating func dig(_ place: Int) {
        guard !isOver, !flags.contains(place) else { return }
        if mines.isEmpty { // The first is never a mine and has none beside it.
            mines = Set((0..<Self.columns * Self.rows).filter { $0 != place && !Self.around(place).contains($0) }.shuffled().prefix(Self.count))
        }
        let around = Self.around(place)
        var ahead = [place]
        if open.contains(place) {
            guard around.filter(flags.contains).count == number(place) else { return }
            ahead = around.filter { !flags.contains($0) }
        }
        while let next = ahead.popLast() {
            guard !open.contains(next), !flags.contains(next) else { continue }
            if mines.contains(next) {
                hit = next
                return
            }
            open.insert(next)
            if number(next) == 0 { ahead += Self.around(next) }
        }
    }
}

/// Half a minute of common words.
struct TypingTest {
    static let seconds = 30.0, width = 58 // letters to a line
    private static let words = """
        about after again air all along also always and animal another answer any around ask away back because before begin below between big book both boy but \
        call came can carry change children city close come could country cut day did different does done down each earth eat end enough even every eye face family \
        far father few find first follow food form found friend from give good great group grow hand hard have head hear help here high him home house idea into \
        just keep kind know land large last late learn leave left letter life light like line list little live long look made make many may mean might mile more \
        most mother mountain move much must name near need never new next night number often old once only open other our over own page paper part people place plant \
        play point read really right river run said same saw school second see sentence set she should show side small snow some song soon sound spell start state \
        still stop story study such take talk tell than that their them then there these thing think those thought three time together too tree turn two under until \
        walk want watch water way well went were what when where while white why will with without word work world would write year you young
        """.split(separator: " ").map(String.init)

    let lines: [[Character]]
    private(set) var typed: [Character] = []
    private(set) var start: Date?

    init(words: [String] = (0..<130).map { _ in Self.words.randomElement()! }) {
        var lines = [""]
        for word in words {
            if lines[lines.count - 1].count + word.count + 1 > Self.width { lines.append("") }
            lines[lines.count - 1] += word + " "
        }
        self.lines = lines.map(Array.init)
    }

    /// The line the next letter is in, and how many letters came before that line.
    var place: (line: Int, before: Int) {
        var before = 0
        for (n, line) in lines.enumerated() {
            if typed.count < before + line.count { return (n, before) }
            before += line.count
        }
        return (lines.count - 1, before - lines.last!.count)
    }
    func left(at now: Date) -> Double { max(0, Self.seconds - (start.map { now.timeIntervalSince($0) } ?? 0)) }
    /// Five right letters make a word.
    func pace(at now: Date) -> Int {
        guard let start else { return 0 }
        let right = zip(typed, lines.joined()).reduce(0) { $0 + ($1.0 == $1.1 ? 1 : 0) }
        // The first seconds say little, and nothing divided by nothing says less.
        return Int((Double(right) / 5 / (min(max(now.timeIntervalSince(start), 2), Self.seconds) / 60)).rounded())
    }
    mutating func type(_ letter: Character, at now: Date) {
        guard left(at: now) > 0, typed.count < lines.reduce(0, { $0 + $1.count }) else { return }
        if start == nil { start = now }
        typed.append(letter)
    }
    mutating func erase(at now: Date) { if left(at: now) > 0, !typed.isEmpty { typed.removeLast() } }
}

/// Five darts. Each is aimed by stopping three things that move: across, up and down, and the strength of the throw.
struct DartsGame {
    struct Dart { let x: Double, y: Double, points: Int }
    static let darts = 5, green = 0.6...0.8
    /// The rings, from the middle out, with 1 for the edge.
    static let rings: [(reach: Double, points: Int)] = [(0.16, 50), (0.42, 25), (0.72, 10), (1, 5)]

    private(set) var thrown: [Dart] = []
    /// What has been stopped for the dart in hand, from -1 to 1.
    private(set) var aim: [Double] = []
    private(set) var since: Date

    init(now: Date) { since = now }
    var score: Int { thrown.reduce(0) { $0 + $1.points } }
    var isOver: Bool { thrown.count == Self.darts }

    /// Where the moving thing is, from -1 to 1 and back. Every dart is a little faster.
    func swing(at now: Date) -> Double {
        let trip = max(0, now.timeIntervalSince(since)) * (0.55 + 0.1 * Double(thrown.count)) * (aim.count == 2 ? 1.5 : 1), part = trip.truncatingRemainder(dividingBy: 1)
        return 1 - abs(part * 4 - 2)
    }
    mutating func stop(at now: Date) {
        guard !isOver else { return }
        aim.append(swing(at: now))
        since = now
        guard aim.count == 3 else { return }
        // Too weak falls short, too strong flies high.
        let power = Self.power(aim[2]), off = power < Self.green.lowerBound ? power - Self.green.lowerBound : max(0, power - Self.green.upperBound)
        let (x, y) = (aim[0], aim[1] + off * 1.5), reach = (x * x + y * y).squareRoot()
        thrown.append(Dart(x: x, y: y, points: Self.rings.first { reach <= $0.reach }?.points ?? 0))
        aim = []
    }
    static func power(_ swing: Double) -> Double { (swing + 1) / 2 }
}
