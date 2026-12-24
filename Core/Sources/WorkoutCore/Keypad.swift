import Foundation

/// 숫자 키패드에 입력 중인 칸 하나
public struct NumberEntry: Equatable {
    public enum Key: Hashable {
        case digit(Int), dot, delete, add(Double)
    }

    public private(set) var text: String
    /// 칸을 막 열었을 때는 첫 숫자가 기존 값을 대신한다.
    private var isFresh = true
    private let allowsDecimal: Bool
    /// 시간은 자릿수로 넣는다. 130은 1분 30초, 값은 초
    private let isTime: Bool

    public init(_ value: Double, allowsDecimal: Bool, isTime: Bool = false) {
        text = isTime ? Self.digits(value) : formatKg(value)
        self.allowsDecimal = allowsDecimal && !isTime
        self.isTime = isTime
    }

    public var value: Double {
        guard isTime else { return Double(text) ?? 0 }
        let digits = Int(text) ?? 0
        return Double(digits / 10000 * 3600 + digits / 100 % 100 * 60 + digits % 100)
    }

    private static func digits(_ seconds: Double) -> String {
        let seconds = Int(seconds)
        return String(seconds / 3600 * 10000 + seconds / 60 % 60 * 100 + seconds % 60)
    }

    public mutating func press(_ key: Key) {
        switch key {
        case .delete:
            text = String(text.dropLast())
        case .add(let amount):
            let sum = max(0, ((value + amount) * 100).rounded() / 100)
            text = isTime ? Self.digits(sum) : formatKg(sum)
        case .dot:
            guard allowsDecimal else { return }
            let base = isFresh ? "" : text
            guard !base.contains(".") else { return }
            text = (base.isEmpty ? "0" : base) + "."
        case .digit(let digit):
            let base = isFresh || text == "0" ? "" : text
            guard base.count < 6 else { return }
            text = base + String(digit)
        }
        isFresh = false
    }
}

/// 키패드가 가리키는 칸
public struct SetField: Equatable {
    public enum Kind { case kg, reps, seconds, km }

    public var position: Workout.Position
    public var kind: Kind

    public init(_ position: Workout.Position, _ kind: Kind) {
        self.position = position
        self.kind = kind
    }
}

extension Workout {
    private var positions: [Position] {
        exercises.enumerated().flatMap { index, exercise in
            exercise.sets.indices.map { Position(exercise: index, set: $0) }
        }
    }

    /// 이전·다음: 그 종목이 적는 칸을 차례로 지나 다음 세트로 간다. 끝을 넘으면 nil.
    public func field(from field: SetField, by step: Int) -> SetField? {
        let fields = positions.flatMap { position in exercises[position.exercise].kinds.map { SetField(position, $0) } }
        guard let index = fields.firstIndex(of: field), fields.indices.contains(index + step) else { return nil }
        return fields[index + step]
    }

    /// ↑↓: 같은 종류의 칸으로 한 세트 위아래. 그 칸이 없는 종목이면 첫 칸으로, 끝에서는 그대로.
    public func fieldVertically(from field: SetField, by step: Int) -> SetField {
        let all = positions
        guard let index = all.firstIndex(of: field.position), all.indices.contains(index + step) else { return field }
        let kinds = exercises[all[index + step].exercise].kinds
        return SetField(all[index + step], kinds.contains(field.kind) ? field.kind : kinds[0])
    }

    public func value(of field: SetField) -> Double {
        guard contains(field.position) else { return 0 }
        let set = exercises[field.position.exercise].sets[field.position.set]
        return switch field.kind {
        case .kg: set.kg
        case .reps: Double(set.reps)
        case .seconds: Double(set.seconds ?? 0)
        case .km: set.km ?? 0
        }
    }

    /// 크게 보기의 −·＋ 버튼. 0 아래로는 내려가지 않는다.
    public mutating func step(_ field: SetField, by amount: Double) {
        setValue(max(0, ((value(of: field) + amount) * 100).rounded() / 100), of: field)
    }

    public mutating func setValue(_ value: Double, of field: SetField) {
        guard contains(field.position) else { return }
        switch field.kind {
        case .kg: exercises[field.position.exercise].sets[field.position.set].kg = value
        case .reps: exercises[field.position.exercise].sets[field.position.set].reps = Int(value)
        case .seconds: exercises[field.position.exercise].sets[field.position.set].seconds = Int(value)
        case .km: exercises[field.position.exercise].sets[field.position.set].km = value
        }
    }
}
