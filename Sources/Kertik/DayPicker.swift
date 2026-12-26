import SwiftUI

/// Where the days of a month lie in rows of a week.
struct MonthGrid {
    let first: Date, blanks: Int, count: Int

    init(_ month: Date, _ calendar: Calendar = .current) {
        first = calendar.dateInterval(of: .month, for: month)!.start
        blanks = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        count = calendar.range(of: .day, in: .month, for: first)!.count
    }

    /// Counted from 0.
    func day(_ n: Int, _ calendar: Calendar = .current) -> Date { calendar.date(byAdding: .day, value: n, to: first)! }
    /// Nil beside the month.
    func day(row: Int, column: Int, _ calendar: Calendar = .current) -> Date? {
        let n = row * 7 + column - blanks
        return 0..<7 ~= column && 0..<count ~= n ? day(n, calendar) : nil
    }
}

/// Two months to click a day in. The day under the pointer tells how far off it is.
/// Made once and hidden while not needed: making it took a fifth of a second.
struct DayPicker: View {
    let isShown: Bool, chosen: Date
    /// What is waited for already, by the start of its day.
    let events: [Date: String]
    let pick: (Date) -> Void
    @State private var month: Date
    @State private var pointed = Pointed()

    init(isShown: Bool, chosen: Date, events: [Date: String], pick: @escaping (Date) -> Void) {
        (self.isShown, self.chosen, self.events, self.pick) = (isShown, Calendar.current.startOfDay(for: chosen), events, pick)
        _month = State(initialValue: MonthGrid(chosen).first)
    }

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        HStack(spacing: 8) {
            Distance(pointed: pointed, today: today, chosen: chosen, events: events)
            HStack(alignment: .top, spacing: 18) {
                ForEach([month, move(1)], id: \.self) { MonthPage(grid: MonthGrid($0), today: today, chosen: chosen, events: events, pointed: pointed, pick: pick) }
            }
            .overlay(alignment: .top) {
                HStack {
                    IconButton("Month before", icon: "chevron.left") { month = move(-1) }
                    Spacer()
                    IconButton("Month after", icon: "chevron.right") { month = move(1) }
                }
                .buttonRepeatBehavior(.enabled)
                .padding(.horizontal, -4).offset(y: -4)
            }
            .padding(.horizontal, 12).padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).card()
        }
        .onChange(of: isShown) { if isShown { month = MonthGrid(chosen).first } }
    }

    private func move(_ months: Int) -> Date { Calendar.current.date(byAdding: .month, value: months, to: month)! }
}

/// Apart from the months, so that the pointer on its way does not draw them again.
private final class Pointed: ObservableObject { @Published var day: Date? }

/// One picture, not a button for every day: sixty of those took a tenth of a second to come up.
private struct MonthPage: View {
    private static let names: CGFloat = 14, row: CGFloat = 18
    let grid: MonthGrid, today: Date, chosen: Date, events: [Date: String]
    let pointed: Pointed, pick: (Date) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(grid.first.formatted(.dateTime.month(.wide).year())).font(.system(size: 12.5, weight: .semibold)).frame(height: 17)
            GeometryReader { area in
                Canvas { context, size in draw(in: &context, size.width / 7) }
                    .background { Spot(pointed: pointed, grid: grid, size: CGSize(width: area.size.width / 7, height: Self.row)).offset(y: Self.names) }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        let day: Date? = if case .active(let point) = phase { self.day(at: point, area.size.width) } else { nil }
                        if day != pointed.day { pointed.day = day }
                    }
                    .onTapGesture { point in day(at: point, area.size.width).map(pick) }
            }
            .frame(height: Self.names + 6 * Self.row)
            .accessibilityChildren {
                ForEach(0..<grid.count, id: \.self) { n in
                    let day = grid.day(n)
                    Button(day.formatted(date: .complete, time: .omitted)) { pick(day) }.accessibilityAddTraits(day == chosen ? .isSelected : [])
                }
            }
        }
    }

    private func day(at point: CGPoint, _ width: CGFloat) -> Date? {
        point.y < Self.names ? nil : grid.day(row: Int((point.y - Self.names) / Self.row), column: Int(point.x / width * 7))
    }

    private func draw(in context: inout GraphicsContext, _ width: CGFloat) {
        let calendar = Calendar.current, names = calendar.veryShortStandaloneWeekdaySymbols
        for column in 0..<7 {
            let x = (CGFloat(column) + 0.5) * width
            context.draw(Text(names[(calendar.firstWeekday - 1 + column) % 7]).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white.opacity(0.5)), at: CGPoint(x: x, y: Self.names / 2))
            for row in 0..<6 {
                guard let day = grid.day(row: row, column: column) else { continue }
                let place = CGRect(x: CGFloat(column) * width, y: Self.names + CGFloat(row) * Self.row, width: width, height: Self.row)
                if day == chosen { context.fill(Path(roundedRect: place, cornerRadius: 6, style: .continuous), with: .color(.white)) }
                let color: Color = day == chosen ? .black : day == today ? .ice : .white.opacity(day < today ? 0.4 : 0.9)
                context.draw(Text("\(row * 7 + column - grid.blanks + 1)").font(.system(size: 11.5, weight: day == chosen || day == today ? .bold : .medium).monospacedDigit()).foregroundStyle(color), at: CGPoint(x: place.midX, y: place.midY))
                if events[day] != nil { context.fill(Path(CGRect(x: (place.midX + 8).rounded(), y: place.minY + 3, width: 4, height: 4)), with: .color(.flag)) }
            }
        }
    }
}

/// The light behind the day under the pointer.
private struct Spot: View {
    @ObservedObject var pointed: Pointed
    let grid: MonthGrid, size: CGSize

    var body: some View {
        let n = pointed.day.map { grid.blanks + CountdownStore.days(to: $0, from: grid.first) } ?? -1
        if grid.blanks..<grid.blanks + grid.count ~= n {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.2)).frame(width: size.width, height: size.height)
                .offset(x: CGFloat(n % 7) * size.width, y: CGFloat(n / 7) * size.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct Distance: View {
    @ObservedObject var pointed: Pointed
    let today: Date, chosen: Date, events: [Date: String]

    var body: some View {
        let day = pointed.day ?? chosen, days = CountdownStore.days(to: day, from: today)
        VStack(alignment: .leading, spacing: 0) {
            if days == 0 { Text("Today").font(.system(size: 30, weight: .bold)).foregroundStyle(Color.ice).frame(height: 35) } else {
                PixelTime(text: "\(abs(days))", pixel: 5)
                Text((abs(days) == 1 ? "day" : "days") + (days < 0 ? " ago" : " to go")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).padding(.top, 6)
            }
            Spacer(minLength: 0)
            if let event = events[day] { Text(event).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.flag) }
            Text(day.formatted(.dateTime.weekday(.wide))).font(.system(size: 13, weight: .semibold))
            Text(day.formatted(date: .long, time: .omitted)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .padding(14).frame(width: 150, alignment: .leading).frame(maxHeight: .infinity).card(0.14)
        .accessibilityElement(children: .combine)
    }
}
