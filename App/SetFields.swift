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
                // 고치고 있는 칸은 한눈에 보이게 형광색으로 채운다.
                .foregroundStyle(field == target ? Color.onLive : .ink)
                .background(field == target ? Color.live : .page, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(target.position.set + 1)세트 \(target.kind.name) \(text)")
        .accessibilityAddTraits(field == target ? .isSelected : [])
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
