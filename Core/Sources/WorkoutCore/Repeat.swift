import Foundation

/// 그날 할 운동. 날짜를 정해 짠 계획이거나, 매주 그 요일에 하기로 한 루틴이다.
public struct ScheduledWorkout: Equatable, Identifiable {
    public var plan: WorkoutPlan
    public var isRepeat: Bool
    public var id: Date { plan.date }
}

extension Library {
    /// 요일(1 = 일요일 … 7 = 토요일)에 루틴을 매주 반복하거나 그만둔다. 한 요일에는 루틴을 하나만 둔다.
    public mutating func toggleWeekday(_ weekday: Int, for routine: UUID) {
        for index in routines.indices {
            var days = Set(routines[index].weekdays ?? [])
            if routines[index].id == routine, !days.contains(weekday) {
                days.insert(weekday)
            } else {
                days.remove(weekday)
            }
            routines[index].weekdays = days.isEmpty ? nil : days.sorted()
        }
    }

    /// 직접 짠 계획이 먼저다. 반복 루틴은 오늘부터 보이고, 그날 이미 운동했거나 쉬기로 했으면 보이지 않는다.
    public func scheduled(on day: Date, now: Date, calendar: Calendar = .current) -> ScheduledWorkout? {
        if let plan = plan(on: day, calendar: calendar) { return ScheduledWorkout(plan: plan, isRepeat: false) }
        return repeating(on: day, now: now, calendar: calendar)
    }

    /// 따로 짠 계획이 없으면 그날 하게 될 반복 루틴
    public func repeating(on day: Date, now: Date, calendar: Calendar = .current) -> ScheduledWorkout? {
        let weekday = calendar.component(.weekday, from: day)
        guard calendar.startOfDay(for: day) >= calendar.startOfDay(for: now),
              let routine = routines.first(where: { $0.weekdays?.contains(weekday) == true && !$0.exercises.isEmpty }),
              skippedDays?.contains(where: { calendar.isDate($0, inSameDayAs: day) }) != true,
              let date = calendar.dateInterval(of: .day, for: day),
              !logs.contains(where: { $0.date >= date.start && $0.date < date.end }) else { return nil }
        let exercises = routine.exercises.map { LoggedExercise(name: $0, sets: newExercise($0).sets) }
        return ScheduledWorkout(plan: WorkoutPlan(date: calendar.startOfDay(for: day), name: routine.name, exercises: exercises),
                                isRepeat: true)
    }

    /// 그날 할 운동을 이 루틴으로 바꾼다. 매주 반복하는 루틴은 그대로 두고 그날만 바뀐다.
    public mutating func changePlan(to routine: Routine, on day: Date, calendar: Calendar = .current) {
        setPlan(newWorkout(name: routine.name, exercises: routine.exercises), on: day, calendar: calendar)
    }

    /// 그날만 반복 루틴을 쉰다. 지난 날짜는 더 쓰지 않으므로 함께 정리한다.
    public mutating func skipRepeat(on day: Date, now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        skippedDays = (skippedDays ?? []).filter { $0 >= today && !calendar.isDate($0, inSameDayAs: day) }
            + [calendar.startOfDay(for: day)]
    }

    /// 캘린더 날짜 밑에 적을 짧은 이름. 가장 많이 들어간 부위, 네 부위 이상이면 "전신"
    public func shortName(for exercises: [String]) -> String {
        var counts: [(part: BodyPart, count: Int)] = []
        for part in exercises.map(part) {
            if let index = counts.firstIndex(where: { $0.part == part }) { counts[index].count += 1 } else { counts.append((part, 1)) }
        }
        if counts.count > 3 { return "전신" }
        let most = counts.map(\.count).max()
        return counts.first { $0.count == most }?.part.rawValue ?? ""
    }
}

/// 한 부위를 최근 7일 동안 얼마나 했고 며칠 쉬었는지
public struct PartStatus: Equatable, Identifiable {
    public var part: BodyPart
    public var sets: Int
    /// 마지막으로 한 뒤 지난 날. 한 적이 없으면 nil
    public var days: Int?
    public var id: BodyPart { part }

    /// 일주일 넘게 쉰 부위
    public var isOverdue: Bool { (days ?? 0) >= 7 }
}

extension Stats {
    /// 오늘을 포함한 최근 7일. 세트가 많은 부위부터, 같으면 최근에 한 부위부터. ‘기타’는 한 적이 있을 때만 넣는다.
    public func partStatus(at now: Date) -> [PartStatus] {
        // 기록이 몇 년 쌓여도 느려지지 않게, 날짜는 그대로 견주고 달력 계산은 부위마다 한 번만 한다.
        let today = calendar.startOfDay(for: now)
        let week = calendar.date(byAdding: .day, value: -6, to: today)!, tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        var sets: [BodyPart: Int] = [:]
        var latest: [BodyPart: Date] = [:]
        for log in library.logs where log.date < tomorrow {
            for exercise in log.exercises where !exercise.sets.isEmpty {
                let part = library.part(of: exercise.name)
                if log.date >= week { sets[part, default: 0] += exercise.sets.count }
                if latest[part].map({ $0 < log.date }) ?? true { latest[part] = log.date }
            }
        }
        let last = latest.compactMapValues { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day }
        return BodyPart.allCases.enumerated()
            .filter { $0.element != .other || last[.other] != nil }
            .map { (order: $0.offset, status: PartStatus(part: $0.element, sets: sets[$0.element] ?? 0, days: last[$0.element])) }
            .sorted {
                ($1.status.sets, $0.status.days ?? .max, $0.order) < ($0.status.sets, $1.status.days ?? .max, $1.order)
            }
            .map(\.status)
    }

    /// 사흘 이상 쉰 부위를 오래된 것부터. 한 적 없는 부위는 뺀다.
    public func restedParts(at now: Date) -> [PartStatus] {
        partStatus(at: now).filter { $0.part != .other && ($0.days ?? 0) >= 3 }.sorted { $0.days! > $1.days! }
    }

    /// 닷새 이상 쉰 부위 가운데 이 종목들로 채울 수 있는 부위
    public func overdueParts(in exercises: [String], at now: Date) -> [BodyPart] {
        overdueParts(in: exercises, rested: restedParts(at: now))
    }

    private func overdueParts(in exercises: [String], rested: [PartStatus]) -> [BodyPart] {
        let parts = Set(exercises.map(library.part))
        return rested.filter { $0.days! >= 5 && parts.contains($0.part) }.map(\.part)
    }

    /// 오늘 권할 루틴과 그 이유. 오래 쉰 부위를 채우는 루틴이 먼저이고, 없으면 가장 오래 하지 않은 루틴이다.
    public func recommendation(at now: Date) -> (routine: Routine, reason: String)? {
        let rested = restedParts(at: now)
        if let routine = suggestedRoutine(rested: rested), let first = overdueParts(in: routine.exercises, rested: rested).first,
           let part = rested.first(where: { $0.part == first }) {
            return (routine, "\(part.part.rawValue) \(part.days!)일 쉼")
        }
        let last = library.routines.filter { !$0.exercises.isEmpty }.map { routine in
            (routine: routine, date: library.logs.filter { $0.name == routine.name && $0.date <= now }.map(\.date).max())
        }
        if let new = last.first(where: { $0.date == nil }) { return (new.routine, "아직 안 해 본 루틴") }
        return last.min { $0.date! < $1.date! }.map { oldest in
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: oldest.date!), to: calendar.startOfDay(for: now)).day ?? 0
            return (oldest.routine, days == 0 ? "오늘 함" : days == 1 ? "어제 함" : "\(days)일 전에 함")
        }
    }

    /// 오래 쉰 부위를 가장 많이 채우는 루틴
    public func suggestedRoutine(at now: Date) -> Routine? { suggestedRoutine(rested: restedParts(at: now)) }

    private func suggestedRoutine(rested: [PartStatus]) -> Routine? {
        library.routines.map { ($0, overdueParts(in: $0.exercises, rested: rested).count) }
            .filter { $0.1 > 0 }
            .reduce(nil as (Routine, Int)?) { best, item in best.map { $0.1 >= item.1 } == true ? best : item }?.0
    }
}
