import Foundation

/// 하루에 하나씩 적는 체중
public struct BodyWeight: Codable, Equatable, Identifiable {
    public var date: Date
    public var kg: Double
    public var id: Date { date }

    public init(date: Date, kg: Double) {
        self.date = date
        self.kg = kg
    }
}

extension Library {
    /// 오래된 것부터
    public var weights: [BodyWeight] { bodyWeights ?? [] }

    /// 같은 날에 다시 적으면 바꾼다.
    public mutating func setWeight(_ kg: Double, on date: Date, calendar: Calendar = .current) {
        let others = weights.filter { !calendar.isDate($0.date, inSameDayAs: date) }
        bodyWeights = (others + [BodyWeight(date: date, kg: kg)]).sorted { $0.date < $1.date }
    }

    public mutating func removeWeight(_ weight: BodyWeight) {
        bodyWeights = weights.filter { $0 != weight }
    }
}

/// "72.5", "72,5" → 72.5. 사람의 체중으로 볼 수 없으면 nil.
public func parseWeight(_ text: String) -> Double? {
    let text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    guard let kg = Double(text), (20...300).contains(kg) else { return nil }
    return (kg * 10).rounded() / 10
}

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

        let weights = library.weights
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
