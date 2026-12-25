import SwiftUI
import WorkoutCore

/// 캘린더의 ‘자유 운동 시작’. 운동을 고르지 않고 바로 시작한다.
struct FreeStartButton: View {
    let start: () -> Void

    var body: some View {
        Button(action: start) { FreeStartLabel().background(Color.soft, in: RoundedRectangle(cornerRadius: 20)).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel("자유 운동 시작")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { Place.freeButton = $0 }
    }
}

/// ‘자유 운동 시작’ 버튼의 그림과 글자
struct FreeStartLabel: View {
    /// 버튼이 커질 때는 이름이 따로 옮겨 간다.
    var hidesTitle = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "play.fill").font(.callout).foregroundStyle(Color.onAccent)
                .frame(width: 40, height: 40)
                .background(Color.accentFill, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text("자유 운동 시작").font(.headline.weight(.black)).opacity(hidesTitle ? 0 : 1)
                    .background { if !hidesTitle { Color.clear.modifier(FlyPoint(flyer: .title, isLarge: false)) } }
                Text("운동은 하면서 추가해요").font(.footnote)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.accentText)
        }
        .padding(.leading, 12).padding(.trailing, 16)
        .frame(maxWidth: .infinity, minHeight: 60)
    }
}

/// 할 세트가 없을 때 다음 운동을 고르는 카드. 자주 하는 운동은 한 번 눌러 바로 넣는다.
struct AddExerciseCard: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    let pick: () -> Void
    let add: (String) -> Void

    var body: some View {
        let done = Set(workout.exercises.map(\.name))
        let frequent = store.library.frequentExercises(at: Date(), limit: 5 + done.count).filter { !done.contains($0) }.prefix(5)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.exercises.isEmpty ? "지금 할 운동을 추가하세요" : "다음 운동을 추가하세요").font(.title3.weight(.black))
                Text("빈 기구부터 하나씩 추가하면 돼요.").font(.subheadline).foregroundStyle(Color.muted)
            }
            Button("+ 운동 추가", action: pick).buttonStyle(FilledButton.primary)
        }
        .card()
        if !frequent.isEmpty {
            let last = store.library.lastBests()
            VStack(alignment: .leading, spacing: 4) {
                Text("자주 하는 운동").font(.subheadline.weight(.bold))
                ForEach(Array(frequent), id: \.self) { name in
                    Button { add(name) } label: {
                        ExerciseRow(name: name, detail: last[name].map(ExerciseRow<EmptyView>.detail)) {
                            Image(systemName: "plus").font(.headline)
                                .frame(width: 44, height: 44)
                                .background(Color.control, in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(name) 바로 추가")
                }
            }
            .card()
        }
    }
}
