import SwiftUI
import WorkoutCore

extension SetField.Kind {
    /// 소리 내어 읽을 때와 키패드에 쓰는 이름
    var name: String {
        switch self {
        case .kg: "무게"
        case .reps: "횟수"
        case .seconds: "시간"
        case .km: "거리"
        }
    }

    /// 표의 제목과 숫자 뒤에 붙는 단위
    var unit: String {
        switch self {
        case .kg: "kg"
        case .reps: "회"
        case .seconds: "시간"
        case .km: "km"
        }
    }

    func text(_ value: Double) -> String { self == .seconds ? formatClock(Int(value)) : formatKg(value) }

    /// −·＋ 버튼을 한 번 누를 때 바뀌는 양
    func step(for measure: Measure?) -> Double {
        switch self {
        case .kg: 2.5
        case .reps: 1
        case .seconds: measure == .cardio ? 60 : 5
        case .km: 0.1
        }
    }

    /// 버튼을 소리 내어 읽을 때의 양. 예: "2.5", "5초", "1분"
    func stepName(for measure: Measure?) -> String {
        self == .seconds ? (measure == .cardio ? "1분" : "5초") : formatKg(step(for: measure))
    }
}

/// 누르면 숫자 키패드가 열리는 칸
struct SetCell: View {
    let workout: Workout
    let target: SetField
    @Binding var field: SetField?

    var body: some View {
        let text = target.kind.text(workout.value(of: target))
        Button { field = target } label: {
            Text(text)
                .font(.callout.weight(.bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.page, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(field == target ? Color.accentText : .clear, lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(target.position.set + 1)세트 \(target.kind.name) \(text)")
    }
}

/// 버티는 동안 칸이 왼쪽부터 차오른다.
struct HoldCell: View {
    let start: Date
    let end: Date
    var height: CGFloat = 44
    var font = Font.callout

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            let total = end.timeIntervalSince(start)
            let passed = min(total, max(0, context.date.timeIntervalSince(start)))
            Text("\(formatClock(Int(passed))) / \(formatClock(Int(total)))")
                .font(font.weight(.bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: height)
                .background {
                    GeometryReader { space in
                        Color.page
                        Color.accentFill.opacity(0.4).frame(width: total > 0 ? space.size.width * passed / total : 0)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
        }
        .accessibilityLabel("버티는 중")
    }
}

/// 세트의 한 칸을 −·＋로 고치는 단추. 휴식 팝업에서 다음 세트를 바로 고칠 때 쓴다.
struct SetStepper: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    let target: SetField

    var body: some View {
        let measure = workout.exercises[target.position.exercise].measure
        let step = target.kind.step(for: measure), name = target.kind.stepName(for: measure)
        HStack(spacing: 2) {
            button("minus", "\(target.kind.name) \(name) 빼기", -step)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(target.kind.text(workout.value(of: target))).font(.title3.weight(.black).monospacedDigit())
                if target.kind != .seconds { Text(target.kind.unit).font(.footnote).foregroundStyle(Color.muted) }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            button("plus", "\(target.kind.name) \(name) 더하기", step)
        }
        .padding(3)
        .frame(minWidth: 140, idealWidth: 140, maxWidth: .infinity)
        .background(Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 17))
    }

    private func button(_ icon: String, _ label: String, _ amount: Double) -> some View {
        Button { store.edit { $0.step(target, by: amount) } } label: {
            Image(systemName: icon).font(.headline)
                .frame(width: 46, height: 50)
                .background(Color.ink.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
