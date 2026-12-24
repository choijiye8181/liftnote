import Foundation

/// 한 달치 합계
public struct MonthTotals: Equatable {
    public var workouts = 0
    public var seconds: TimeInterval = 0
    public var volume = 0.0
    public var sets = 0

    init(_ logs: [WorkoutLog]) {
        workouts = logs.count
        seconds = logs.reduce(0) { $0 + $1.seconds }
        volume = logs.reduce(0) { $0 + $1.volume }
        sets = logs.reduce(0) { $0 + $1.setCount }
    }
}

public struct MonthReport {
    public var totals: MonthTotals
    public var previous: MonthTotals
    public var parts: [(part: BodyPart, sets: Int)]
    /// 세트를 많이 한 종목부터 다섯 개
    public var topExercises: [(name: String, sets: Int)]
    /// 이 달에 세운 최고 기록. 같은 종목에서 여러 번 넘었으면 가장 높은 것만 남긴다.
    public var records: [PersonalRecord]
    /// 이 달의 체중 변화. 지난달까지의 마지막 체중에서, 없으면 이 달 첫 체중에서 시작한다.
    public var weight: (start: Double, end: Double)?
}

extension Stats {
    public func report(forMonthOf date: Date) -> MonthReport {
        let logs = self.logs(inMonthOf: date).sorted { $0.date < $1.date }
        let before = calendar.date(byAdding: .month, value: -1, to: date).map { self.logs(inMonthOf: $0) } ?? []

        var sets: [String: Int] = [:]
        for exercise in logs.flatMap(\.exercises) { sets[exercise.name, default: 0] += exercise.sets.count }
        let top = sets.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(5)

        var records: [PersonalRecord] = []
        for record in logs.flatMap(library.records) {
            records.removeAll { $0.exercise == record.exercise && $0.kind == record.kind }
            records.append(record)
        }

        let weights = library.bodies
        let inMonth = weights.filter { calendar.isDate($0.date, equalTo: date, toGranularity: .month) }
        var weight: (start: Double, end: Double)?
        if let first = inMonth.first, let last = inMonth.last {
            let earlier = weights.last { $0.date < first.date }
            weight = ((earlier ?? first).kg, last.kg)
        }

        return MonthReport(
            totals: MonthTotals(logs), previous: MonthTotals(before),
            parts: setsByPart(inMonthOf: date), topExercises: top.map { ($0.key, $0.value) },
            records: records, weight: weight)
    }
}
