import Foundation

/// 숫자 키패드에 입력 중인 칸 하나
public struct NumberEntry: Equatable {
    public enum Key: Hashable {
        case digit(Int), dot, delete, add(Int)
    }

    public private(set) var text: String
    /// 칸을 막 열었을 때는 첫 숫자가 기존 값을 대신한다.
    private var isFresh = true
    private let allowsDecimal: Bool

    public init(_ value: Double, allowsDecimal: Bool) {
        text = formatKg(value)
        self.allowsDecimal = allowsDecimal
    }

    public var value: Double { Double(text) ?? 0 }

    public mutating func press(_ key: Key) {
        switch key {
        case .delete:
            text = String(text.dropLast())
        case .add(let amount):
            text = formatKg(max(0, ((value + Double(amount)) * 100).rounded() / 100))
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
    public enum Kind { case kg, reps }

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

    /// 이전·다음: 무게 → 횟수 → 다음 세트 순서. 끝을 넘으면 nil.
    public func field(from field: SetField, by step: Int) -> SetField? {
        let fields = positions.flatMap { [SetField($0, .kg), SetField($0, .reps)] }
        guard let index = fields.firstIndex(of: field), fields.indices.contains(index + step) else { return nil }
        return fields[index + step]
    }

    /// ↑↓: 같은 종류의 칸으로 한 세트 위아래. 끝에서는 그대로.
    public func fieldVertically(from field: SetField, by step: Int) -> SetField {
        let all = positions
        guard let index = all.firstIndex(of: field.position), all.indices.contains(index + step) else { return field }
        return SetField(all[index + step], field.kind)
    }

    public func value(of field: SetField) -> Double {
        guard contains(field.position) else { return 0 }
        let set = exercises[field.position.exercise].sets[field.position.set]
        return field.kind == .kg ? set.kg : Double(set.reps)
    }

    /// 크게 보기의 −·＋ 버튼. 0 아래로는 내려가지 않는다.
    public mutating func step(_ field: SetField, by amount: Double) {
        setValue(max(0, value(of: field) + amount), of: field)
    }

    public mutating func setValue(_ value: Double, of field: SetField) {
        guard contains(field.position) else { return }
        switch field.kind {
        case .kg: exercises[field.position.exercise].sets[field.position.set].kg = value
        case .reps: exercises[field.position.exercise].sets[field.position.set].reps = Int(value)
        }
    }
}
