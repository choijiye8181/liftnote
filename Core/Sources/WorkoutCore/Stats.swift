import Foundation

extension WorkoutSet {
    /// Epley 공식으로 구한 예상 1회 최대 무게
    public var oneRepMax: Double { kg * (1 + Double(reps) / 30) }
}

extension Array where Element == WorkoutSet {
    /// 완료한 세트의 무게 × 횟수 합
    public var volume: Double { filter(\.done).plannedVolume }

    /// 완료 여부와 상관없이 적어 둔 모든 세트의 볼륨
    public var plannedVolume: Double { reduce(0) { $0 + $1.kg * Double($1.reps) } }
}

/// 이번 운동에서 넘어선 기록
public struct PersonalRecord: Equatable {
    /// 앞에 있는 것부터 보여준다. 맨몸은 횟수, 버티기와 유산소는 시간(초)과 거리(km)로 견준다.
    public enum Kind: Int, Equatable { case weight, oneRepMax, reps, seconds, km }
    public var exercise: String
    public var kind: Kind
    public var value: Double
}

extension Array where Element == PersonalRecord {
    /// 처음 나온 순서대로 종목마다 묶고, 묶음 안에서는 정한 순서로 둔다.
    public var byExercise: [(exercise: String, records: [PersonalRecord])] {
        var names: [String] = []
        for record in self where !names.contains(record.exercise) { names.append(record.exercise) }
        return names.map { name in
            (name, filter { $0.exercise == name }.sorted { $0.kind.rawValue < $1.kind.rawValue })
        }
    }
}

extension Library {
    /// 그 운동 이전의 기록보다 높아진 최고 기록. 처음 한 종목은 비교 대상이 없어 뺀다.
    public func records(in log: WorkoutLog) -> [PersonalRecord] {
        let earlier = logs.filter { $0.id != log.id && $0.date < log.date }.flatMap(\.exercises)
        var names: [String] = []
        for exercise in log.exercises where !names.contains(exercise.name) { names.append(exercise.name) }
        return names.flatMap { name -> [PersonalRecord] in
            let before = earlier.filter { $0.name == name }.flatMap(\.sets)
            let now = log.exercises.filter { $0.name == name }.flatMap(\.sets)
            let values: [(kind: PersonalRecord.Kind, of: (WorkoutSet) -> Double?)] = switch measure(of: name) {
            case .weight: [(.weight, { $0.reps > 0 ? $0.kg : nil }), (.oneRepMax, { $0.reps > 0 ? $0.oneRepMax : nil })]
            case .reps: [(.weight, { $0.reps > 0 ? $0.kg : nil }), (.reps, { $0.reps > 0 ? Double($0.reps) : nil })]
            case .hold: [(.seconds, { $0.seconds.map(Double.init) })]
            case .cardio: [(.seconds, { $0.seconds.map(Double.init) }), (.km, { $0.km.flatMap { $0 > 0 ? $0 : nil } })]
            }
            return values.compactMap { kind, value in
                guard let best = now.compactMap(value).max(), let old = before.compactMap(value).max(), best > old else { return nil }
                return PersonalRecord(exercise: name, kind: kind, value: best)
            }
        }
    }
}

/// 기록 화면과 분석 화면의 집계. 한 주는 캘린더와 같이 일요일에 시작한다.
public struct Stats {
    public struct Point: Equatable, Identifiable {
        public var date: Date
        public var oneRepMax: Double
        public var id: Date { date }
    }

    let library: Library
    let calendar: Calendar

    public init(_ library: Library, calendar: Calendar = .current) {
        self.library = library
        var calendar = calendar
        calendar.firstWeekday = 1
        self.calendar = calendar
    }

    public func logs(weeksAgo: Int, from now: Date) -> [WorkoutLog] {
        logs(in: calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: now).flatMap { calendar.dateInterval(of: .weekOfYear, for: $0) })
    }

    private func logs(in interval: DateInterval?) -> [WorkoutLog] {
        guard let interval else { return [] }
        return library.logs.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    public func logs(inMonthOf date: Date) -> [WorkoutLog] {
        logs(in: calendar.dateInterval(of: .month, for: date))
    }

    public func logs(on day: Date) -> [WorkoutLog] {
        logs(in: calendar.dateInterval(of: .day, for: day)).sorted { $0.date < $1.date }
    }

    /// 운동한 날마다의 예상 1RM. 오래된 것부터.
    public func oneRepMaxes(of name: String) -> [Point] {
        library.logs.sorted { $0.date < $1.date }.compactMap { log in
            let best = log.exercises.filter { $0.name == name }.flatMap(\.sets).map(\.oneRepMax).max()
            return best.flatMap { $0 > 0 ? Point(date: log.date, oneRepMax: $0) : nil }
        }
    }

    public func setsByPart(inMonthOf date: Date) -> [(part: BodyPart, sets: Int)] {
        var counts: [BodyPart: Int] = [:]
        for exercise in logs(inMonthOf: date).flatMap(\.exercises) {
            counts[library.part(of: exercise.name), default: 0] += exercise.sets.count
        }
        return BodyPart.allCases.compactMap { part in counts[part].map { (part, $0) } }
    }

    /// 달력 칸. 1일 앞의 빈칸은 nil이고, 일요일부터 시작한다.
    public func monthGrid(of date: Date) -> [Date?] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let days = calendar.range(of: .day, in: .month, for: date) else { return [] }
        let lead = calendar.component(.weekday, from: month.start) - 1
        return Array(repeating: nil, count: lead)
            + days.map { calendar.date(byAdding: .day, value: $0 - 1, to: month.start) }
    }
}

public func formatVolume(_ kg: Double) -> String {
    let digits = String(Int(kg.rounded()))
    var result = ""
    for (index, digit) in digits.enumerated() {
        if index > 0, (digits.count - index) % 3 == 0 { result.append(",") }
        result.append(digit)
    }
    return result + "kg"
}

/// 90 → "1:30", 3661 → "1:01:01"
public func formatClock(_ seconds: Int) -> String {
    let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
    let two = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
    return h > 0 ? "\(h):\(two(m)):\(two(s))" : "\(m):\(two(s))"
}

/// 3900 → "1시간 5분"
public func formatDuration(_ seconds: TimeInterval) -> String {
    let minutes = Int((seconds / 60).rounded())
    return minutes >= 60 ? "\(minutes / 60)시간 \(minutes % 60)분" : "\(minutes)분"
}
