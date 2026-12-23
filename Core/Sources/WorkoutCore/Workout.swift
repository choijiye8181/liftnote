import Foundation

/// 한 세트의 무게·횟수·완료 여부
public struct WorkoutSet: Codable, Equatable {
    public var kg: Double
    public var reps: Int
    public var done: Bool

    public init(kg: Double, reps: Int, done: Bool = false) {
        self.kg = kg
        self.reps = reps
        self.done = done
    }
}

/// 운동 종목. 휴식 시간은 종목마다 다르다.
public struct Exercise: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var name: String
    public var restSeconds: Int
    public var sets: [WorkoutSet]

    public init(name: String, restSeconds: Int = 90, sets: [WorkoutSet]) {
        self.name = name
        self.restSeconds = restSeconds
        self.sets = sets
    }
}

/// 진행 중인 운동. 화면이나 iOS 기능에 의존하지 않는 순수 규칙만 둔다.
public struct Workout: Codable, Equatable {
    public struct Position: Equatable {
        public var exercise: Int
        public var set: Int

        public init(exercise: Int, set: Int) {
            self.exercise = exercise
            self.set = set
        }
    }

    public var name: String
    public var exercises: [Exercise]
    /// 캘린더에서 날짜를 정해 짠 계획이면 그 날짜
    public var plannedFor: Date?
    /// ‘운동 시작’을 누른 시각. 준비 중이면 nil.
    public private(set) var startedAt: Date?
    public private(set) var restStartedAt: Date?
    public private(set) var restEndsAt: Date?
    /// 마지막으로 세트를 완료했거나 운동을 이어 간 시각. 종료 알림의 기준이 된다.
    public private(set) var lastActivityAt: Date?
    /// 그때까지의 운동 시간. ‘마지막 세트 시간으로 종료’에 쓴다.
    public private(set) var elapsedAtLastActivity: TimeInterval = 0

    private var accumulated: TimeInterval = 0
    private var runningSince: Date?
    private var currentExercise: UUID?

    public init(name: String, exercises: [Exercise]) {
        self.name = name
        self.exercises = exercises
    }

    // MARK: 운동 시간

    public var isStarted: Bool { startedAt != nil }
    public var isRunning: Bool { runningSince != nil }

    public func elapsed(at now: Date) -> TimeInterval {
        accumulated + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// 멈추지 않았을 때, 지금까지의 운동 시간을 그대로 이어 셀 수 있는 가상의 시작 시각
    public var clockStart: Date? { runningSince?.addingTimeInterval(-accumulated) }

    public mutating func run(at now: Date) {
        if startedAt == nil { startedAt = now }
        if runningSince == nil { runningSince = now }
        markActive(at: now)
    }

    public mutating func pause(at now: Date) {
        accumulated = elapsed(at: now)
        runningSince = nil
    }

    public mutating func markActive(at now: Date) {
        lastActivityAt = now
        elapsedAtLastActivity = elapsed(at: now)
    }

    /// 운동 시간이 흐르는 동안 아무것도 하지 않은 시간. 멈춰 둔 동안은 nil.
    public func idle(at now: Date) -> TimeInterval? {
        guard isRunning, let lastActivityAt else { return nil }
        return now.timeIntervalSince(lastActivityAt)
    }

    // MARK: 세트

    /// 다음에 할 세트. 하던 종목을 먼저 끝내고, 그다음 남은 종목으로 넘어간다.
    public var next: Position? {
        if let index = exercises.firstIndex(where: { $0.id == currentExercise }),
           let set = exercises[index].sets.firstIndex(where: { !$0.done }) {
            return Position(exercise: index, set: set)
        }
        for (index, exercise) in exercises.enumerated() {
            if let set = exercise.sets.firstIndex(where: { !$0.done }) {
                return Position(exercise: index, set: set)
            }
        }
        return nil
    }

    public var completedSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter(\.done).count }
    }

    public var volume: Double { exercises.reduce(0) { $0 + $1.sets.volume } }

    public func contains(_ position: Position) -> Bool {
        exercises.indices.contains(position.exercise)
            && exercises[position.exercise].sets.indices.contains(position.set)
    }

    /// 세트를 완료하고 그 종목의 휴식을 시작한다. 마지막 세트 뒤에는 휴식하지 않는다.
    public mutating func complete(_ position: Position, at now: Date) {
        guard contains(position), !exercises[position.exercise].sets[position.set].done else { return }
        exercises[position.exercise].sets[position.set].done = true
        currentExercise = exercises[position.exercise].id
        run(at: now)
        if next == nil {
            skipRest()
        } else {
            startRest(seconds: exercises[position.exercise].restSeconds, at: now)
        }
    }

    public mutating func undo(_ position: Position) {
        guard contains(position) else { return }
        exercises[position.exercise].sets[position.set].done = false
    }

    /// 잠금화면의 완료 버튼. 휴식이 남았어도 다음 세트를 완료하지만,
    /// 휴식이 시작된 직후 3초는 버튼이 두 번 눌린 것으로 보고 무시한다.
    @discardableResult
    public mutating func completeNext(at now: Date) -> Bool {
        if isResting(at: now), let restStartedAt, now.timeIntervalSince(restStartedAt) < 3 { return false }
        guard let next else { return false }
        complete(next, at: now)
        return true
    }

    /// 다른 종목으로 바꾼다. 이미 완료한 세트가 있으면 그 세트는 남기고 새 종목을 바로 뒤에 넣는다.
    public mutating func replaceExercise(_ id: UUID, with new: Exercise) {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return }
        exercises[index].sets.removeAll { !$0.done }
        if exercises[index].sets.isEmpty { exercises[index] = new } else { exercises.insert(new, at: index + 1) }
    }

    public mutating func removeSet(_ position: Position) {
        guard contains(position) else { return }
        exercises[position.exercise].sets.remove(at: position.set)
    }

    /// 직전 세트의 무게와 횟수를 이어받는다.
    public mutating func addSet(to exercise: Int) {
        let last = exercises[exercise].sets.last
        exercises[exercise].sets.append(WorkoutSet(kg: last?.kg ?? 0, reps: last?.reps ?? 0))
    }

    // MARK: 휴식

    public func isResting(at now: Date) -> Bool {
        guard let restEndsAt else { return false }
        return restEndsAt > now
    }

    public mutating func startRest(seconds: Int, at now: Date) {
        restStartedAt = now
        restEndsAt = now.addingTimeInterval(TimeInterval(seconds))
    }

    public mutating func adjustRest(by seconds: Int, at now: Date) {
        guard isResting(at: now), let end = restEndsAt else { return }
        let newEnd = end.addingTimeInterval(TimeInterval(seconds))
        if newEnd <= now { skipRest() } else { restEndsAt = newEnd }
    }

    public mutating func skipRest() {
        restEndsAt = nil
        restStartedAt = nil
    }

    // MARK: 종료

    /// 완료한 세트만 남긴 기록. 완료한 세트가 없으면 nil.
    public func log(at now: Date, useLastActivity: Bool = false) -> WorkoutLog? {
        let done = exercises.compactMap { exercise -> LoggedExercise? in
            let sets = exercise.sets.filter(\.done)
            return sets.isEmpty ? nil : LoggedExercise(name: exercise.name, sets: sets)
        }
        guard !done.isEmpty else { return nil }
        return WorkoutLog(date: startedAt ?? now, name: name,
                          seconds: useLastActivity ? elapsedAtLastActivity : elapsed(at: now), exercises: done)
    }
}

/// 휴식 종료 10초 전과 3·2·1초 전에 울리는 비프음
public enum RestBeeps {
    public static let marks = [10, 3, 2, 1]

    /// 지금부터 각 비프음까지 남은 시간. 이미 지난 것은 뺀다.
    public static func delays(until end: Date, from now: Date) -> [(mark: Int, delay: TimeInterval)] {
        marks.compactMap { mark in
            let delay = end.timeIntervalSince(now) - TimeInterval(mark)
            return delay >= 0 ? (mark, delay) : nil
        }
    }
}

public func formatKg(_ kg: Double) -> String {
    kg == kg.rounded() ? String(Int(kg)) : String(kg)
}
