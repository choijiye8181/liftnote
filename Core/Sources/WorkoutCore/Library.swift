import Foundation

public struct LoggedExercise: Codable, Equatable, Sendable {
    public var name: String
    public var sets: [WorkoutSet]

    public init(name: String, sets: [WorkoutSet]) {
        self.name = name
        self.sets = sets
    }
}

/// 끝난 운동 한 번의 기록
public struct WorkoutLog: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var date: Date
    public var name: String
    public var seconds: TimeInterval
    public var exercises: [LoggedExercise]
    /// 자유 운동의 기록인지. 이 표시가 없던 예전 파일도 읽을 수 있게 선택 항목으로 둔다.
    public var isFree: Bool?

    public init(date: Date, name: String, seconds: TimeInterval, exercises: [LoggedExercise]) {
        self.date = date
        self.name = name
        self.seconds = seconds
        self.exercises = exercises
    }

    public var volume: Double { exercises.reduce(0) { $0 + $1.sets.volume } }
    public var setCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
}

public struct Routine: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var exercises: [String]
    /// 매주 하는 요일(1 = 일요일 … 7 = 토요일). 요일이 없던 예전 파일도 읽을 수 있게 선택 항목으로 둔다.
    public var weekdays: [Int]?

    public init(name: String, exercises: [String]) {
        self.name = name
        self.exercises = exercises
    }
}

public enum BodyPart: String, Codable, CaseIterable, Sendable {
    case chest = "가슴", back = "등", legs = "하체", shoulders = "어깨", arms = "팔", core = "복근", other = "기타"
}

public struct CatalogExercise: Codable, Equatable, Sendable {
    public var name: String
    public var part: BodyPart
    /// 직접 만든 종목에 고른 기구 아이콘. 아이콘이 없던 예전 파일도 읽을 수 있게 선택 항목으로 둔다.
    public var icon: String?
    /// 직접 만든 종목에 고른 기록 방식. 없으면 무게와 횟수
    public var measure: Measure?

    public init(name: String, part: BodyPart, icon: String? = nil, measure: Measure? = nil) {
        self.name = name
        self.part = part
        self.icon = icon
        self.measure = measure
    }
}

/// 앱에 저장되는 모든 데이터. 백업 파일의 내용이기도 하다.
public struct Library: Codable, Equatable, Sendable {
    public var version = 1
    public var logs: [WorkoutLog] = []
    public var routines: [Routine]
    public var customExercises: [CatalogExercise] = []
    /// 종목 이름별 휴식 시간(초)
    public var restSeconds: [String: Int] = [:]
    public var reminderMinutes = 60
    /// 종목 이름별 메모. 메모가 없던 예전 저장·백업 파일도 읽을 수 있게 선택 항목으로 둔다.
    public var memos: [String: String]?
    /// 체중·인바디 기록. 메모와 같은 이유로 선택 항목이고, 체중만 적던 때의 이름을 그대로 쓴다.
    public var bodyWeights: [BodyRecord]?
    public var bodyCheckDays: Int?
    /// 반복 루틴을 쉬기로 한 날
    public var skippedDays: [Date]?
    /// 키(cm)
    public var height: Double?
    /// 날짜별로 미리 짜 둔 계획. 메모와 같은 이유로 선택 항목이다.
    public var plans: [WorkoutPlan]?

    public init() {
        routines = [
            Routine(name: "가슴 · 삼두", exercises: ["벤치프레스", "인클라인 벤치프레스", "덤벨 플라이", "트라이셉스 푸시다운"]),
            Routine(name: "등 · 이두", exercises: ["데드리프트", "랫풀다운", "바벨 로우", "바벨 컬"]),
            Routine(name: "하체 · 어깨", exercises: ["스쿼트", "레그프레스", "레그 컬", "오버헤드 프레스"]),
        ]
    }

    /// 직접 만든 종목과 이름이 같은 기본 종목이 나중에 생겨도 한 번만 보인다.
    public var catalog: [CatalogExercise] {
        CatalogExercise.builtIn + customExercises.filter { !CatalogExercise.builtInNames.contains($0.name) }
    }

    public func part(of name: String) -> BodyPart {
        CatalogExercise.builtInParts[name] ?? customExercises.first { $0.name == name }?.part ?? .other
    }

    public func isCustom(_ name: String) -> Bool { customExercises.contains { $0.name == name } }

    public func icon(for name: String) -> String? { customExercises.first { $0.name == name }?.icon }

    public func rest(for name: String) -> Int { restSeconds[name] ?? 90 }

    /// 가장 최근에 그 종목을 한 세트. 자유 운동이 아니면 자유 운동의 기록은 건너뛰고, 그것밖에 없을 때만 쓴다.
    public func lastSets(of name: String, inFree: Bool = false) -> [WorkoutSet]? {
        lastLog(of: name, inFree: inFree)?.sets(of: name)
    }

    func lastLog(of name: String, inFree: Bool = false) -> WorkoutLog? {
        // 기록은 대개 날짜순이라 뒤에서부터 보면 나머지는 날짜만 견주고 넘어간다.
        var last: WorkoutLog?, lastFree: WorkoutLog?
        for log in logs.reversed() where last.map({ $0.date < log.date }) ?? true {
            guard log.exercises.contains(where: { $0.name == name }) else { continue }
            if inFree || log.isFree != true {
                last = log
            } else if lastFree.map({ $0.date < log.date }) ?? true {
                lastFree = log
            }
        }
        return last ?? lastFree
    }

    /// 지난번에 적은 것을 채운 새 종목
    public func newExercise(_ name: String) -> Exercise { newExercise(name, inFree: false) }

    /// 자유 운동에 넣을 때는 자유 운동의 기록까지 보고 가장 최근 것을 채운다.
    public func newExercise(_ name: String, inFree: Bool) -> Exercise {
        exercise(name, sets: lastSets(of: name, inFree: inFree) ?? [measure(of: name).firstSet])
    }

    /// 이 이름으로 가장 최근에 운동한 시간(초). 자유 운동은 이름이 같아도 세지 않는다.
    public func lastSeconds(of name: String) -> TimeInterval? {
        logs.filter { $0.name == name && $0.isFree != true }.max { $0.date < $1.date }?.seconds
    }

    public func newWorkout(name: String, exercises: [String]) -> Workout {
        var workout = Workout(name: name, exercises: exercises.map(newExercise))
        workout.filledFrom = commonLastLog(of: workout)
        return workout
    }

    /// 고른 종목이 저장한 루틴과 같으면 그 루틴 이름, 아니면 부위로 지은 이름. 예: "가슴 · 팔"
    public func planName(for exercises: [String]) -> String {
        if let routine = routines.first(where: { $0.exercises == exercises }) { return routine.name }
        var parts: [String] = []
        for part in exercises.map({ part(of: $0).rawValue }) where !parts.contains(part) { parts.append(part) }
        return parts.count > 3 ? "전신" : parts.joined(separator: " · ")
    }

    /// 기록에 남길 이름. 자유 운동은 완료한 종목의 부위로 짓는다.
    public func recordName(for workout: Workout) -> String {
        let done = workout.exercises.filter { $0.sets.contains(where: \.done) }.map(\.name)
        return workout.isFree == true && !done.isEmpty ? planName(for: done.withoutRepeats) : workout.name
    }

    public func memo(for name: String) -> String { memos?[name] ?? "" }

    /// 빈 글을 저장하면 메모를 지운다.
    public mutating func setMemo(_ text: String, for name: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var all = memos ?? [:]
        all[name] = text.isEmpty ? nil : text
        memos = all
    }

    /// 지난 기록의 종목·세트·무게를 그대로 가져온 새 운동
    public func newWorkout(repeating log: WorkoutLog) -> Workout {
        var workout = Workout(name: log.name, exercises: log.exercises.map { exercise($0.name, sets: $0.sets) })
        workout.filledFrom = log.id
        // 자유 운동을 다시 한 것도 자유 운동이다.
        workout.isFree = log.isFree
        return workout
    }

    /// 루틴을 저장한다. 이름을 바꿨으면 지난 기록과 계획도 새 이름을 따라가 `true`를 돌려준다.
    /// 이전 이름이나 새 이름을 다른 루틴이 쓰고 있으면 기록이 섞이지 않게 그대로 둔다.
    @discardableResult
    public mutating func save(_ routine: Routine) -> Bool {
        guard let index = routines.firstIndex(where: { $0.id == routine.id }) else {
            routines.append(routine)
            return false
        }
        let old = routines[index].name
        routines[index] = routine
        guard old != routine.name,
              !routines.contains(where: { $0.id != routine.id && [old, routine.name].contains($0.name) }) else { return false }
        for log in logs.indices where logs[log].name == old { logs[log].name = routine.name }
        for plan in (plans ?? []).indices where plans![plan].name == old { plans![plan].name = routine.name }
        return true
    }

    // MARK: 백업

    /// 다른 백업에는 있지만 여기에는 없고, 여기서 지운 적도 없는 운동의 수
    public func missingLogs(from other: Library, deleted: Set<UUID>) -> Int {
        Set(other.logs.map(\.id)).subtracting(logs.map(\.id)).subtracting(deleted).count
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decoded(from data: Data) throws -> Library {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Library.self, from: data)
    }
}
