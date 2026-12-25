import Foundation

/// 한 종목을 그동안 어떻게 해 왔는지
public struct ExerciseHistory {
    public struct Session: Equatable, Identifiable {
        public var id: UUID
        public var date: Date
        public var sets: [WorkoutSet]
    }

    /// 날마다의 가장 좋은 값. 그래프에 쓴다.
    public struct Point: Equatable, Identifiable {
        public var date: Date
        public var value: Double
        public var id: Date { date }
    }

    public var measure: Measure
    /// 최근 것부터
    public var sessions: [Session]

    /// 한 번 운동한 날의 점수: 예상 1RM(kg), 최고 횟수, 가장 오래 버틴 시간(분), 유산소는 가장 먼 거리(km)나 시간(분)
    private func score(_ set: WorkoutSet) -> Double {
        switch measure {
        case .weight: set.oneRepMax
        case .reps: Double(set.reps)
        case .hold: Double(set.seconds ?? 0) / 60
        case .cardio: hasDistance ? set.km ?? 0 : Double(set.seconds ?? 0) / 60
        }
    }

    /// 거리를 한 번이라도 적었는지
    private var hasDistance: Bool { sessions.contains { $0.sets.contains { ($0.km ?? 0) > 0 } } }

    public var chartTitle: String {
        switch measure {
        case .weight: "예상 1RM (kg)"
        case .reps: "한 세트 최고 횟수"
        case .hold: "가장 오래 버틴 시간 (분)"
        case .cardio: hasDistance ? "가장 먼 거리 (km)" : "가장 긴 시간 (분)"
        }
    }

    /// 오래된 것부터. 값이 없는 날은 뺀다.
    public var points: [Point] {
        sessions.reversed().compactMap { session in
            let best = session.sets.map(score).max() ?? 0
            return best > 0 ? Point(date: session.date, value: best) : nil
        }
    }

    /// 마지막으로 한 날과 그 전 한 달 가운데 가장 이른 날의 차이. 견줄 날이 없으면 nil.
    public var monthChange: Double? {
        let points = points
        guard let last = points.last,
              let first = points.first(where: { last.date.timeIntervalSince($0.date) <= 31 * 86400 }), first.date < last.date else { return nil }
        return last.value - first.value
    }

    /// 위에 크게 보일 최고 기록
    public var bests: [(title: String, value: String)] {
        let sets = sessions.flatMap(\.sets)
        guard !sets.isEmpty else { return [] }
        let reps = sets.map(\.reps).max() ?? 0, seconds = sets.compactMap(\.seconds).max() ?? 0
        let kg = sets.map(\.kg).max() ?? 0
        switch measure {
        case .weight:
            let oneRepMax = ((sets.map(\.oneRepMax).max() ?? 0) * 10).rounded() / 10
            return [("최고 무게", "\(formatKg(kg))kg"), ("예상 1RM", "\(formatKg(oneRepMax))kg")] + change("kg")
        case .reps:
            return [("최고 횟수", "\(reps)회")] + (kg > 0 ? [("더한 무게", "\(formatKg(kg))kg")] : []) + change("회")
        case .hold:
            return [("최고 시간", formatClock(seconds))]
        case .cardio:
            return [("최장 시간", formatClock(seconds))]
                + (hasDistance ? [("최장 거리", "\(formatKg(sets.compactMap(\.km).max() ?? 0))km")] : [])
        }
    }

    private func change(_ unit: String) -> [(title: String, value: String)] {
        guard let value = monthChange.map({ ($0 * 10).rounded() / 10 }) else { return [] }
        return [("한 달 변화", (value > 0 ? "+" : value < 0 ? "−" : "") + formatKg(abs(value)) + unit)]
    }
}

extension Library {
    public func history(of name: String) -> ExerciseHistory {
        let sessions = logs.sorted { $0.date > $1.date }.compactMap { log -> ExerciseHistory.Session? in
            let sets = log.exercises.filter { $0.name == name }.flatMap(\.sets)
            return sets.isEmpty ? nil : .init(id: log.id, date: log.date, sets: sets)
        }
        return ExerciseHistory(measure: measure(of: name), sessions: sessions)
    }

    /// 종목마다 마지막으로 한 날과 그때 가장 잘한 세트
    public func lastBests() -> [String: (date: Date, set: WorkoutSet)] {
        var result: [String: (date: Date, set: WorkoutSet)] = [:]
        for log in logs {
            for exercise in log.exercises {
                guard let best = exercise.sets.best, result[exercise.name].map({ $0.date < log.date }) ?? true else { continue }
                result[exercise.name] = (log.date, best)
            }
        }
        return result
    }

    /// 최근 90일 동안 자주 한 종목. 횟수가 같으면 최근에 한 것이 먼저다.
    public func frequentExercises(at now: Date, limit: Int = 6) -> [String] {
        var counts: [String: (count: Int, last: Date)] = [:]
        for log in logs where log.date <= now && now.timeIntervalSince(log.date) < 90 * 86400 {
            for name in Set(log.exercises.map(\.name)) {
                let old = counts[name]
                counts[name] = ((old?.count ?? 0) + 1, max(old?.last ?? log.date, log.date))
            }
        }
        return counts.sorted { ($1.value.count, $1.value.last, $0.key) < ($0.value.count, $0.value.last, $1.key) }
            .prefix(limit).map(\.key)
    }

    // MARK: 기록 고치기

    /// 고칠 수 있게 펼친 지난 기록. 모든 세트가 완료된 상태다.
    public func editable(_ log: WorkoutLog) -> Workout {
        Workout(name: log.name, exercises: log.exercises.map { logged in
            var exercise = exercise(logged.name, sets: logged.sets)
            // 적는 방식이 바뀌기 전의 기록은 적은 그대로 고친다. 새 방식에 맞추면 시간이나 횟수가 사라진다.
            let timed = logged.sets.filter { $0.seconds != nil }.count, hasDistance = logged.sets.contains { ($0.km ?? 0) > 0 }
            let written: Measure? = switch measure(of: logged.name) {
            case .weight, .reps: timed == 0 ? nil : hasDistance ? .cardio : .hold
            case .hold: timed < logged.sets.count ? .weight : hasDistance ? .cardio : nil
            case .cardio: timed < logged.sets.count ? .weight : nil
            }
            if let written {
                exercise.measure = written
                exercise.sets = logged.sets
            }
            return exercise
        })
    }

    /// 고친 내용을 저장한다. 세트가 남지 않은 종목은 빼고, 모두 비었으면 바꾸지 않고 false.
    @discardableResult
    public mutating func replace(_ id: UUID, with edited: Workout, seconds: TimeInterval) -> Bool {
        let exercises = Self.logged(edited)
        guard !exercises.isEmpty, let index = logs.firstIndex(where: { $0.id == id }) else { return false }
        logs[index].exercises = exercises
        logs[index].seconds = seconds
        return true
    }

    /// 앱을 켜지 않고 한 지난 운동을 그날의 기록으로 넣는다. 그날의 계획이 있었으면 한 것으로 보고 지운다.
    @discardableResult
    public mutating func add(_ edited: Workout, on day: Date, seconds: TimeInterval, calendar: Calendar = .current) -> Bool {
        let exercises = Self.logged(edited)
        guard !exercises.isEmpty, var date = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) else { return false }
        // 그래프는 시각으로 점을 구분하므로 같은 날에 또 넣으면 1분씩 늦춘다.
        while logs.contains(where: { $0.date == date }) { date += 60 }
        logs.append(WorkoutLog(date: date, name: edited.name, seconds: seconds, exercises: exercises))
        removePlan(on: day, calendar: calendar)
        return true
    }

    /// 적은 세트를 모두 한 것으로 본 기록
    private static func logged(_ edited: Workout) -> [LoggedExercise] {
        edited.exercises.filter { !$0.sets.isEmpty }.map { exercise in
            LoggedExercise(name: exercise.name, sets: exercise.sets.map { set in
                var set = set
                set.done = true
                return set
            })
        }
    }
}
