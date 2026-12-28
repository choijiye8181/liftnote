import SwiftUI
import WorkoutCore

/// 무게·횟수를 넣는 숫자 키패드. 칸이 바뀔 때마다 새로 만들어진다.
struct KeypadView: View {
    let workout: Workout
    let field: SetField
    let move: (SetField?) -> Void
    let setValue: (Double) -> Void
    @State private var entry: NumberEntry

    init(workout: Workout, field: SetField, move: @escaping (SetField?) -> Void, setValue: @escaping (Double) -> Void) {
        self.workout = workout
        self.field = field
        self.move = move
        self.setValue = setValue
        _entry = State(initialValue: NumberEntry(workout.value(of: field), allowsDecimal: allowsDecimal(field.kind), isTime: field.kind == .seconds))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                icon("arrow.up", "위 세트") { move(workout.fieldVertically(from: field, by: -1)) }
                icon("arrow.down", "아래 세트") { move(workout.fieldVertically(from: field, by: 1)) }
                Text("\(workout.exercises[field.position.exercise].name) · \(field.position.set + 1)세트 \(field.kind.name)")
                    .font(.footnote).foregroundStyle(Color.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                Button { move(nil) } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.title2).frame(width: 52, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("키패드 닫기")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.control)
            HStack(spacing: 18) {
                Grid(horizontalSpacing: 7, verticalSpacing: 7) {
                    GridRow { digit(1); digit(2); digit(3) }
                    GridRow { digit(4); digit(5); digit(6) }
                    GridRow { digit(7); digit(8); digit(9) }
                    GridRow {
                        key(".", .dot).disabled(!allowsDecimal(field.kind)).opacity(allowsDecimal(field.kind) ? 1 : 0.4)
                        digit(0)
                        Button { press(.delete) } label: { Image(systemName: "delete.left") }.accessibilityLabel("지우기")
                    }
                }
                .containerRelativeFrame(.horizontal) { width, _ in (width - 38) * 0.68 }
                VStack(spacing: 7) {
                    HStack(spacing: 7) { key("−" + steps[0].name, .add(-steps[0].amount)); key("+" + steps[0].name, .add(steps[0].amount)) }
                    HStack(spacing: 7) { key("−" + steps[1].name, .add(-steps[1].amount)); key("+" + steps[1].name, .add(steps[1].amount)) }
                    Button("이전") { move(workout.field(from: field, by: -1)) }
                    Button("다음") { move(workout.field(from: field, by: 1)) }
                        .buttonStyle(KeyButton(background: .accentFill, foreground: .onAccent))
                }
            }
            .buttonStyle(KeyButton())
            .padding(10)
        }
        .background(Color.card.ignoresSafeArea(edges: .bottom))
    }

    /// 빼고 더하는 버튼의 양
    private var steps: [(name: String, amount: Double)] {
        switch field.kind {
        case .kg, .reps: [("1", 1), ("5", 5)]
        case .seconds: workout.exercises[field.position.exercise].measure == .cardio ? [("1분", 60), ("5분", 300)] : [("5초", 5), ("30초", 30)]
        case .km: [("0.1", 0.1), ("1", 1)]
        }
    }

    private func digit(_ n: Int) -> some View { key("\(n)", .digit(n)) }

    private func key(_ label: String, _ key: NumberEntry.Key) -> some View {
        Button(label) { press(key) }
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.headline).frame(width: 50, height: 42)
                .background(Color.muted.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func press(_ key: NumberEntry.Key) {
        entry.press(key)
        setValue(entry.value)
    }
}

private func allowsDecimal(_ kind: SetField.Kind) -> Bool { kind == .kg || kind == .km }

/// 키패드의 큰 숫자 버튼
private struct KeyButton: ButtonStyle {
    var background = Color.control
    var foreground = Color.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title2.weight(.bold).monospacedDigit())
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(background, in: RoundedRectangle(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

extension SetField {
    /// 다른 칸으로 옮기거나 세트를 지워 다른 세트가 그 자리에 오면 달라진다. 달라지면 키패드가 새 숫자로 다시 시작한다.
    func keypadID(in workout: Workout) -> String {
        let exercise = workout.exercises[position.exercise]
        return "\(exercise.id)-\(position.set)-\(exercise.sets.count)-\(kind)"
    }
}
