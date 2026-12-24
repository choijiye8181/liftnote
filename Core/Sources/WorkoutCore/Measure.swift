import Foundation

/// 종목마다 세트에 적는 것
public enum Measure: String, Codable, CaseIterable, Sendable {
    /// 무게와 횟수
    case weight
    /// 맨몸 운동. 횟수만 적고, 원하면 무게를 더한다.
    case reps
    /// 버티는 운동. 시간만 적는다.
    case hold
    /// 유산소. 시간과 거리를 적는다.
    case cardio

    /// 처음 하는 종목의 첫 세트
    var firstSet: WorkoutSet {
        switch self {
        case .weight, .reps: WorkoutSet(kg: 0, reps: 0)
        case .hold: WorkoutSet(seconds: 60)
        case .cardio: WorkoutSet(seconds: 20 * 60, km: 0)
        }
    }

    /// 지난 세트를 이 종목이 적는 방식에 맞춰 옮긴다. 시간을 무게·횟수로 적던 예전 기록이면 처음 값에서 시작한다.
    func copy(_ set: WorkoutSet) -> WorkoutSet {
        switch self {
        case .weight, .reps: WorkoutSet(kg: set.kg, reps: set.reps)
        case .hold: WorkoutSet(seconds: set.seconds ?? firstSet.seconds!)
        case .cardio: WorkoutSet(seconds: set.seconds ?? firstSet.seconds!, km: set.km ?? 0)
        }
    }
}

extension CatalogExercise {
    /// 이름으로 정한 기본 종목의 방식. 나머지는 모두 무게와 횟수다.
    static let measures: [String: Measure] = {
        let reps = [
            "딥스", "푸시업", "인클라인 푸시업", "디클라인 푸시업", "니 푸시업", "다이아몬드 푸시업",
            "풀업", "와이드그립 풀업", "뉴트럴그립 풀업", "친업", "머슬업", "인버티드 로우", "백 익스텐션", "슈퍼맨",
            "맨몸 스쿼트", "점프 스쿼트", "피스톨 스쿼트", "노르딕 컬", "글루트 브릿지",
            "파이크 푸시업", "핸드스탠드 푸시업", "벤치 딥스",
            "크런치", "디클라인 크런치", "짐볼 크런치", "바이시클 크런치", "리버스 크런치", "싯업", "디클라인 싯업", "브이 업",
            "레그 레이즈", "행잉 레그 레이즈", "행잉 니 레이즈", "캡틴스 체어 니 레이즈", "토즈 투 바", "플러터 킥",
            "데드 버그", "버드 독", "러시안 트위스트", "AB 휠 롤아웃", "마운틴 클라이머",
            "버피", "박스 점프", "점핑 잭", "하이 니", "줄넘기",
        ]
        let holds = ["데드 행", "월 싯", "플랭크", "사이드 플랭크", "할로우 홀드"]
        let cardio = ["러닝머신", "러닝머신 경사 걷기", "실내 자전거", "에어 바이크", "일립티컬", "로잉 머신", "스텝밀", "스키 머신"]
        return Dictionary(uniqueKeysWithValues: reps.map { ($0, .reps) } + holds.map { ($0, .hold) } + cardio.map { ($0, .cardio) })
    }()
}

extension Library {
    public func measure(of name: String) -> Measure {
        CatalogExercise.measures[name] ?? customExercises.first { $0.name == name }?.measure ?? .weight
    }

    /// 적어 둔 세트로 새 운동에 넣을 종목을 만든다. 완료 표시는 뺀다.
    func exercise(_ name: String, sets: [WorkoutSet]) -> Exercise {
        let measure = measure(of: name)
        return Exercise(name: name, restSeconds: rest(for: name), sets: sets.map(measure.copy), measure: measure)
    }
}

extension WorkoutSet {
    /// 시간이 적혀 있으면 시간과 거리, 무게가 없으면 횟수만. 예: "82.5×10", "12회", "1:00", "20:00 · 3.2km"
    public var shortText: String { text(times: "×", unit: "") }

    /// 예: "82.5kg × 8회", "12회", "1:00", "20:00 · 3.2km"
    public var longText: String { text(times: "kg × ", unit: "회") }

    private func text(times: String, unit: String) -> String {
        if let seconds {
            return formatClock(seconds) + (km.flatMap { $0 > 0 ? " · \(formatKg($0))km" : nil } ?? "")
        }
        return kg == 0 ? "\(reps)회" : "\(formatKg(kg))\(times)\(reps)\(unit)"
    }
}

extension Array where Element == WorkoutSet {
    /// 가장 잘한 세트. 무게, 횟수, 거리, 시간 순으로 견준다.
    public var best: WorkoutSet? {
        self.max { ($0.kg, $0.reps, $0.km ?? 0, $0.seconds ?? 0) < ($1.kg, $1.reps, $1.km ?? 0, $1.seconds ?? 0) }
    }
}
