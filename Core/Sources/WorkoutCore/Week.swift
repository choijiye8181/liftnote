import Foundation

/// 일요일에 시작하는 한 주에 차례로 붙인 번호. 캘린더에서 7일씩 넘길 때 쓴다.
public struct Weeks {
    let calendar: Calendar
    private let origin: Date

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
        // 2001년 1월 7일은 일요일이다.
        origin = calendar.date(from: DateComponents(year: 2001, month: 1, day: 7))!
    }

    public func index(of date: Date) -> Int {
        let days = calendar.dateComponents([.day], from: origin, to: calendar.startOfDay(for: date)).day!
        return Int((Double(days) / 7).rounded(.down))
    }

    public func days(in index: Int) -> [Date] {
        (0..<7).map { calendar.date(byAdding: .day, value: index * 7 + $0, to: origin)! }
    }

    /// 그 주에 한 운동의 합계
    public func totals(_ logs: [WorkoutLog], in index: Int) -> Totals {
        let start = days(in: index)[0], end = days(in: index + 1)[0]
        return Totals(logs.filter { $0.date >= start && $0.date < end })
    }

    /// 요일은 그대로 두고 주만 옮긴 날
    public func move(_ date: Date, to index: Int) -> Date {
        calendar.date(byAdding: .day, value: (index - self.index(of: date)) * 7, to: date)!
    }
}
