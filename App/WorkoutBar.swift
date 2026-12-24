import SwiftUI
import WorkoutCore

/// 흐르는 운동 시간. 누르면 멈추거나 이어 간다.
struct ClockButton: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout

    var body: some View {
        Button { store.toggleClock() } label: {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 4) {
                    if !workout.isRunning { Image(systemName: "play.fill").font(.caption) }
                    Text(formatClock(Int(workout.elapsed(at: context.date)))).font(.title3.weight(.bold).monospacedDigit())
                }
                .foregroundStyle(workout.isRunning ? Color.ink : Color.warmText)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(workout.isRunning ? "운동 시간, 누르면 일시정지" : "운동 시간 멈춤, 누르면 계속")
    }
}

/// 화면 아래의 휴식 시간과 운동 시작·종료
struct WorkoutBar: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    /// 운동 화면 밖에서는 위쪽에 운동 시간이 없어 여기에 보인다.
    var showsClock = false
    @State private var isConfirmingEmpty = false

    var body: some View {
        Group {
            if let day = workout.plannedFor, workout.isAhead(of: Date()) {
                Button(korean(day, "M월 d일 계획 저장")) {
                    withAnimation(.easeOut(duration: 0.25)) { store.savePlan() }
                }
                .buttonStyle(FilledButton(height: 56))
                .disabled(workout.exercises.isEmpty)
                .opacity(workout.exercises.isEmpty ? 0.4 : 1)
            } else {
                HStack(spacing: 12) {
                    rest
                    if showsClock, workout.isStarted { ClockButton(workout: workout) }
                    if workout.isStarted { finish } else {
                        Button("운동 시작") { store.start() }.buttonStyle(FilledButton(height: 56)).frame(width: 104)
                    }
                }
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .glass(RoundedRectangle(cornerRadius: 28))
        .padding(.horizontal, 12)
        .alert("완료한 세트가 없습니다", isPresented: $isConfirmingEmpty) {
            Button("저장하지 않고 종료", role: .destructive) { store.discard() }
            Button("계속하기", role: .cancel) {}
        }
    }

    /// 팝업을 닫아도 여기서 계속 줄어든다. 누르면 팝업이 다시 열리고, 쉬고 있지 않으면 휴식을 시작한다.
    private var rest: some View {
        let isResting = workout.restEndsAt != nil
        return Button {
            if isResting { store.isRestOpen = true } else { store.startRest() }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("휴식").font(.footnote).foregroundStyle(Color.muted)
                    if isResting {
                        RestCountdown(workout: workout).font(.title.weight(.bold)).foregroundStyle(Color.accentText)
                    } else {
                        Text(formatClock(workout.next.map { workout.exercises[$0.exercise].restSeconds } ?? 90))
                            .font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(Color.muted)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                if let start = workout.restStartedAt, let end = workout.restEndsAt, start < end {
                    ProgressView(timerInterval: start...end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .tint(Color.accentText)
                        .id(end)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isResting ? "휴식 중, 누르면 크게 보기" : "휴식 시작")
        .accessibilityAction { if isResting { store.isRestOpen = true } else { store.startRest() } }
    }

    /// 모든 세트를 마치면 강조색으로 바뀐다.
    private var finish: some View {
        let isDone = workout.next == nil && workout.completedSets > 0
        return Button("종료") {
            if workout.completedSets == 0 { isConfirmingEmpty = true } else { store.requestFinish() }
        }
        .buttonStyle(FilledButton(background: isDone ? .accentFill : .control, foreground: isDone ? .onAccent : .ink, height: 56))
        .frame(width: 88)
        .accessibilityLabel("운동 종료")
    }
}
