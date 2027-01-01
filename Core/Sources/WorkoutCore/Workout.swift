import Foundation

/// 한 세트의 무게·횟수·완료 여부. 버티기와 유산소는 시간과 거리를 적는다.
public struct WorkoutSet: Codable, Equatable, Sendable {
    public var kg: Double
    public var reps: Int
    public var done: Bool
    /// 시간(초)과 거리. 없던 예전 파일도 읽을 수 있게 선택 항목으로 둔다.
    public var seconds: Int?
    public var km: Double?

    public init(kg: Double, reps: Int, done: Bool = false) {
        self.kg = kg
        self.reps = reps
        self.done = done
    }

    public init(seconds: Int, km: Double? = nil, done: Bool = false) {
        self.init(kg: 0, reps: 0, done: done)
        self.seconds = seconds
        self.km = km
    }
}

/// 운동 종목. 휴식 시간은 종목마다 다르다.
public struct Exercise: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var name: String
    public var restSeconds: Int
    public var sets: [WorkoutSet]
    /// 세트에 적는 것. 하던 운동을 예전 버전에서 이어받으면 nil이고, 무게와 횟수로 본다.
    public var measure: Measure?
    /// 맨몸 운동에 무게를 더해 적을지
    public var addsWeight: Bool?

    public init(name: String, restSeconds: Int = 90, sets: [WorkoutSet], measure: Measure? = nil) {
        self.name = name
        self.restSeconds = restSeconds
        self.sets = sets
        self.measure = measure
    }

    /// 세트마다 적는 칸
    public var kinds: [SetField.Kind] {
        switch measure ?? .weight {
        case .weight: [.kg, .reps]
        case .reps: addsWeight == true || sets.contains { $0.kg > 0 } ? [.kg, .reps] : [.reps]
        case .hold: [.seconds]
        case .cardio: [.seconds, .km]
        }
    }

    /// 맨몸 운동의 무게 칸을 켜거나 끈다. 끄면 적어 둔 무게를 지운다.
    public mutating func setAddsWeight(_ on: Bool) {
        addsWeight = on
        if !on { for index in sets.indices { sets[index].kg = 0 } }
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
    /// 세트를 채워 온 지난 기록. 종목마다 다른 날에서 가져왔으면 nil
    public var filledFrom: UUID?
    /// 고르지 않고 시작해 하나씩 추가하는 운동이면 true. 없던 예전 저장도 읽을 수 있게 선택 항목으로 둔다.
    public var isFree: Bool?
    /// 목록에 펼쳐 둔 종목. 손대지 않았으면 nil
    var opened: Set<UUID>?
    /// 잠금화면에서 마지막으로 완료한 종목. 앱을 열어 보여 주고 나면 nil
    public var completedOutside: UUID?
    /// ‘운동 시작’을 누른 시각. 준비 중이면 nil.
    public private(set) var startedAt: Date?
    public private(set) var restStartedAt: Date?
    public private(set) var restEndsAt: Date?
    /// 지금 휴식이 어느 종목의 휴식인지. 할 세트 없이 쉬면 nil
    public private(set) var restFor: UUID?
    /// 버티기 시간을 재는 중이면 그 시작과 끝
    public private(set) var holdStartedAt: Date?
    public private(set) var holdEndsAt: Date?
    private var holdExercise: UUID?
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

    // MARK: 자유 운동

    /// 자유 운동의 이름. 쉬는 시간 설정도 이 이름으로 적어 둔다.
    public static let freeName = "자유 운동"

    public static func free() -> Workout {
        var workout = Workout(name: freeName, exercises: [])
        workout.isFree = true
        return workout
    }

    /// 시작했지만 할 세트가 없어 다음 운동을 추가하기를 기다리는 중인지
    public var isWaiting: Bool { isStarted && next == nil && (isFree == true || exercises.isEmpty) }

    /// 할 세트가 남지 않아 휴식도 필요 없는지. 자유 운동은 다음 운동을 더 추가할 수 있어 계속 쉰다.
    private var needsNoRest: Bool { next == nil && isFree != true }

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

    /// 운동 시간을 멈춘다. 재던 버티기도 그만 재서, 시간이 다 되며 운동 시간이 저절로 다시 흐르는 일이 없게 한다.
    public mutating func pause(at now: Date) {
        stopHold()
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

    /// 다음에 할 세트. 하던 종목을 먼저 끝내고 그 아래 종목으로 내려간다. 맨 아래까지 마쳤으면 위에 남겨 둔 종목으로 간다.
    public var next: Position? {
        let current = exercises.firstIndex { $0.id == currentExercise } ?? 0
        for index in Array(exercises.indices.dropFirst(current)) + Array(exercises.indices.prefix(current)) {
            if let set = exercises[index].sets.firstIndex(where: { !$0.done }) {
                return Position(exercise: index, set: set)
            }
        }
        return nil
    }

    /// 이 종목을 이어서 한다. 시작 전이거나, 버티는 시간을 재고 있거나, 이미 다 마친 종목이면 그대로 둔다. 바뀌었으면 true
    @discardableResult
    public mutating func aim(at id: UUID) -> Bool {
        guard isStarted, holdEndsAt == nil, next.map({ exercises[$0.exercise].id }) != id,
              exercises.contains(where: { $0.id == id && $0.sets.contains { !$0.done } }) else { return false }
        currentExercise = id
        return true
    }

    public var completedSets: Int {
        exercises.reduce(0) { $0 + $1.sets.filter(\.done).count }
    }

    public var volume: Double { exercises.reduce(0) { $0 + $1.sets.volume } }

    public func contains(_ position: Position) -> Bool {
        exercises.indices.contains(position.exercise)
            && exercises[position.exercise].sets.indices.contains(position.set)
    }

    /// 세트를 완료하고 그 종목의 휴식을 시작한다. 마지막 세트 뒤에는 자유 운동일 때만 휴식한다.
    public mutating func complete(_ position: Position, at now: Date) {
        guard contains(position), !exercises[position.exercise].sets[position.set].done else { return }
        // 재던 시간을 다 채우지 못했으면 버틴 만큼만 적는다.
        if position == held, let holdStartedAt, let target = exercises[position.exercise].sets[position.set].seconds {
            exercises[position.exercise].sets[position.set].seconds = min(target, max(1, Int(now.timeIntervalSince(holdStartedAt).rounded())))
        }
        stopHold()
        let open = openIDs
        completedOutside = nil
        exercises[position.exercise].sets[position.set].done = true
        currentExercise = exercises[position.exercise].id
        closeIfFinished(exercises[position.exercise], openBefore: open)
        run(at: now)
        if needsNoRest {
            skipRest()
        } else {
            startRest(seconds: exercises[position.exercise].restSeconds, for: exercises[position.exercise].id, at: now)
        }
    }

    /// 완료 표시를 지운다. 방금 완료한 세트였으면 그때 시작한 휴식도 끝낸다.
    public mutating func undo(_ position: Position) {
        guard contains(position) else { return }
        stopHold()
        let exercise = exercises[position.exercise]
        if exercise.id == currentExercise, position.set == exercise.sets.lastIndex(where: \.done) { skipRest() }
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

    /// 잠금화면에서 완료한다. 앱을 열면 그 종목이 펼쳐져 있게 한다.
    @discardableResult
    public mutating func completeOutside(at now: Date) -> Bool {
        guard let next else { return false }
        let id = exercises[next.exercise].id
        guard completeNext(at: now) else { return false }
        showCompleted(id)
        return true
    }

    /// 다른 종목으로 바꾼다. 이미 완료한 세트가 있으면 그 세트는 남기고 새 종목을 바로 뒤에 넣는다.
    public mutating func replaceExercise(_ id: UUID, with new: Exercise) {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return }
        stopHold()
        // 하던 종목을 바꾸면 앞에서 건너뛴 종목이 아니라 새 종목을 이어서 한다.
        if currentExercise == id { currentExercise = new.id }
        opened = openIDs.subtracting([id]).union([new.id])
        exercises[index].sets.removeAll { !$0.done }
        if exercises[index].sets.isEmpty { exercises[index] = new } else { exercises.insert(new, at: index + 1) }
    }

    public mutating func removeSet(_ position: Position) {
        guard contains(position) else { return }
        stopHold()
        exercises[position.exercise].sets.remove(at: position.set)
        if needsNoRest { skipRest() }
    }

    /// 종목을 뺀다. 할 세트가 남지 않으면 휴식도 끝낸다.
    public mutating func removeExercise(_ id: UUID) {
        stopHold()
        // 하던 종목을 빼면 앞에서 건너뛴 종목이 아니라 그 아래 종목을 이어서 한다.
        if currentExercise == id, let index = exercises.firstIndex(where: { $0.id == id }) {
            currentExercise = exercises.indices.contains(index + 1) ? exercises[index + 1].id : nil
        }
        exercises.removeAll { $0.id == id }
        if needsNoRest { skipRest() }
    }

    /// 직전 세트에 적은 것을 이어받는다.
    public mutating func addSet(to exercise: Int) {
        let measure = exercises[exercise].measure ?? .weight
        exercises[exercise].sets.append(exercises[exercise].sets.last.map(measure.copy) ?? measure.firstSet)
    }

    // MARK: 버티기

    /// 다음 세트가 버티기이고 아직 재고 있지 않은지
    public var canStartHold: Bool {
        guard holdEndsAt == nil, let next, exercises[next.exercise].measure == .hold else { return false }
        return (exercises[next.exercise].sets[next.set].seconds ?? 0) > 0
    }

    /// 버티기 시간을 재고 있는 세트
    public var held: Position? {
        guard holdEndsAt != nil, let next, exercises[next.exercise].id == holdExercise else { return nil }
        return next
    }

    /// 다음 세트의 버티기 시간을 재기 시작한다. 남은 휴식은 끝난다.
    public mutating func startHold(at now: Date) {
        guard canStartHold, let next, let seconds = exercises[next.exercise].sets[next.set].seconds else { return }
        skipRest()
        currentExercise = exercises[next.exercise].id
        run(at: now)
        holdExercise = currentExercise
        holdStartedAt = now
        holdEndsAt = now.addingTimeInterval(TimeInterval(seconds))
    }

    /// 세트를 완료하지 않고 그만 잰다.
    public mutating func stopHold() {
        holdExercise = nil
        holdStartedAt = nil
        holdEndsAt = nil
    }

    /// 시간을 다 채웠으면 그 시각에 세트를 완료한다.
    public mutating func finishHold(at now: Date) {
        guard let holdEndsAt, holdEndsAt <= now else { return }
        if let held { complete(held, at: holdEndsAt) } else { stopHold() }
    }

    // MARK: 휴식

    public func isResting(at now: Date) -> Bool {
        guard let restEndsAt else { return false }
        return restEndsAt > now
    }

    public mutating func startRest(seconds: Int, for exercise: UUID? = nil, at now: Date) {
        restFor = exercise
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
        restFor = nil
    }

    // MARK: 종료

    /// 종료를 되돌릴 때 이어 갈 운동. 종료한 때의 운동 시간에서 멈춰 있어, 다시 시작할 때까지 흐른 시간은 세지 않는다.
    public func stopped(at now: Date, useLastActivity: Bool = false) -> Workout {
        var workout = self
        workout.accumulated = useLastActivity ? elapsedAtLastActivity : elapsed(at: now)
        workout.runningSince = nil
        workout.stopHold()
        workout.skipRest()
        return workout
    }

    /// 완료한 세트만 남긴 기록. 완료한 세트가 없으면 nil.
    public func log(at now: Date, useLastActivity: Bool = false) -> WorkoutLog? {
        let done = exercises.compactMap { exercise -> LoggedExercise? in
            let sets = exercise.sets.filter(\.done)
            return sets.isEmpty ? nil : LoggedExercise(name: exercise.name, sets: sets)
        }
        guard !done.isEmpty else { return nil }
        var log = WorkoutLog(date: startedAt ?? now, name: name,
                             seconds: useLastActivity ? elapsedAtLastActivity : elapsed(at: now), exercises: done)
        log.isFree = isFree
        return log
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
