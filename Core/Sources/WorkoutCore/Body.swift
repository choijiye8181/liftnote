import Foundation

/// 하루에 하나씩 적는 체중과 인바디 결과. 체중만 적던 예전 저장·백업 파일도 읽을 수 있게 나머지는 선택 항목이다.
public struct BodyRecord: Codable, Equatable, Identifiable, Sendable {
    public var date: Date
    public var kg: Double
    /// 골격근량(kg)
    public var muscle: Double?
    /// 체지방률(%)
    public var fatPercent: Double?
    /// 내장지방 레벨
    public var visceralFat: Double?
    public var id: Date { date }

    public init(date: Date, kg: Double, muscle: Double? = nil, fatPercent: Double? = nil, visceralFat: Double? = nil) {
        self.date = date
        self.kg = kg
        self.muscle = muscle
        self.fatPercent = fatPercent
        self.visceralFat = visceralFat
    }

    /// 체중만 적은 것이 아니라 인바디 결과가 들어 있는지
    public var isMeasured: Bool { muscle != nil || fatPercent != nil || visceralFat != nil }
}

public enum BodyMetric: String, CaseIterable {
    case weight = "체중", muscle = "골격근량", fatPercent = "체지방률", fatMass = "체지방량", visceralFat = "내장지방"

    /// 직접 적는 항목. 체지방량은 체중과 체지방률로 구한다.
    public static let inputs: [BodyMetric] = [.weight, .muscle, .fatPercent, .visceralFat]

    public var unit: String {
        switch self {
        case .weight, .muscle, .fatMass: "kg"
        case .fatPercent: "%"
        case .visceralFat: "레벨"
        }
    }

    /// 잘못 누른 숫자를 거르기 위한 범위
    public var range: ClosedRange<Double> {
        switch self {
        case .weight: 20...300
        case .muscle, .fatMass: 5...150
        case .fatPercent: 1...75
        case .visceralFat: 1...30
        }
    }

    public func value(in record: BodyRecord) -> Double? {
        switch self {
        case .weight: record.kg
        case .muscle: record.muscle
        case .fatPercent: record.fatPercent
        case .fatMass: record.fatPercent.map { (record.kg * $0 / 10).rounded() / 10 }
        case .visceralFat: record.visceralFat
        }
    }

    public func parse(_ text: String) -> Double? { parseBodyNumber(text, in: range) }
}

/// 키로 받아들이는 범위(cm)
public let heightRange: ClosedRange<Double> = 100...230

/// "72.5", "72,5" → 72.5. 범위를 벗어나면 nil.
public func parseBodyNumber(_ text: String, in range: ClosedRange<Double>) -> Double? {
    let text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    guard let value = Double(text), range.contains(value) else { return nil }
    return (value * 10).rounded() / 10
}

/// 체질량지수. 체중(kg) ÷ 키(m)의 제곱
public func bodyMassIndex(kg: Double, height: Double) -> Double {
    (kg / (height * height / 10000) * 10).rounded() / 10
}

extension Library {
    /// 오래된 것부터
    public var bodies: [BodyRecord] { bodyWeights ?? [] }

    /// 같은 날에 다시 적으면 바꾼다. 비워 둔 항목은 그날 먼저 적은 값을 남긴다.
    public mutating func setBody(_ record: BodyRecord, calendar: Calendar = .current) {
        var record = record
        if let earlier = bodies.first(where: { calendar.isDate($0.date, inSameDayAs: record.date) }) {
            record.muscle = record.muscle ?? earlier.muscle
            record.fatPercent = record.fatPercent ?? earlier.fatPercent
            record.visceralFat = record.visceralFat ?? earlier.visceralFat
        }
        let others = bodies.filter { !calendar.isDate($0.date, inSameDayAs: record.date) }
        bodyWeights = (others + [record]).sorted { $0.date < $1.date }
    }

    public mutating func removeBody(_ record: BodyRecord) {
        bodyWeights = bodies.filter { $0 != record }
    }

    /// 그 항목의 가장 최근 값과, 바로 전 값에서 달라진 만큼
    public func latest(_ metric: BodyMetric) -> (value: Double, change: Double?)? {
        let values = bodies.compactMap(metric.value)
        guard let last = values.last else { return nil }
        return (last, values.dropLast().last.map { ((last - $0) * 10).rounded() / 10 })
    }

    /// 골격근량과 체지방률을 함께 잰 가장 최근 기록으로 나눈 몸 구성(kg)
    public var composition: (muscle: Double, fat: Double, rest: Double)? {
        guard let record = bodies.last(where: { $0.muscle != nil && $0.fatPercent != nil }),
              let muscle = record.muscle, let fat = BodyMetric.fatMass.value(in: record) else { return nil }
        let rest = ((record.kg - muscle - fat) * 10).rounded() / 10
        return rest >= 0 ? (muscle, fat, rest) : nil
    }

    // MARK: 측정 주기

    /// 인바디를 다시 잴 간격(일). 0이면 알리지 않는다.
    public var bodyInterval: Int {
        get { bodyCheckDays ?? 28 }
        set { bodyCheckDays = newValue }
    }

    /// 다시 잴 날의 시작. 체중만 적은 날은 세지 않고, 인바디를 잰 적이 없으면 nil이다.
    public func bodyCheckDay(calendar: Calendar = .current) -> Date? {
        guard bodyInterval > 0, let last = bodies.last(where: \.isMeasured) else { return nil }
        return calendar.date(byAdding: .day, value: bodyInterval, to: calendar.startOfDay(for: last.date))
    }

    /// 다음에 알릴 시각(오전 9시). 잴 날을 넘겼으면 같은 간격으로 뒤에 오는 날이다.
    public func nextBodyAlert(after now: Date, calendar: Calendar = .current) -> Date? {
        guard var day = bodyCheckDay(calendar: calendar) else { return nil }
        while true {
            guard let alert = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) else { return nil }
            if alert > now { return alert }
            guard let next = calendar.date(byAdding: .day, value: bodyInterval, to: day) else { return nil }
            day = next
        }
    }
}
