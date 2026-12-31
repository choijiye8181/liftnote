import SwiftUI
import WorkoutCore

/// 한 세트씩 큰 숫자와 큰 버튼으로 보여주는 운동 화면(설정에서 켠다)
struct BigWorkoutView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    @Binding var field: SetField?
    let back: () -> Void
    let showList: () -> Void
    /// 직접 고른 세트. 세트를 완료하면 다시 다음 세트를 따라간다.
    @State private var picked: Workout.Position?
    @State private var memoName: String?
    @State private var historyOf: Exercise?
    @State private var isPicking = false
    /// 화면이 짧은지(디스플레이 확대). 세트 완료 버튼이 아래 바에 가려지지 않게 조금씩 줄인다.
    @State private var isCompact = false

    private var position: Workout.Position? { picked.flatMap { workout.contains($0) ? $0 : nil } ?? workout.next }

    var body: some View {
        VStack(spacing: 0) {
        WorkoutHeader(workout: workout, back: back)
        Page(hasBar: true, top: 12) {
            if let position {
                set(position)
            } else if workout.isWaiting {
                AddExerciseCard(workout: workout, pick: { isPicking = true }) { store.addExercises([$0]) }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("모든 세트를 마쳤어요").font(.title2.weight(.black))
                    Text("운동 종료를 누르면 오늘 운동 요약이 나와요.")
                        .font(.subheadline).foregroundStyle(Color.muted)
                }
                .card()
            }
            Button("전체 목록 보기") {
                field = nil
                showList()
            }
            .buttonStyle(FilledButton(background: .clear, foreground: .link, height: 44))
        }
        }
        // 키패드가 떠서 잠깐 짧아진 것은 세지 않는다.
        .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { if field == nil { isCompact = $0 } }
        .onChange(of: field) { _, new in if let new { pick(new.position) } }
        .onChange(of: workout.completedSets) { old, new in if new > old { picked = nil } }
        // 세트를 지우거나 종목 순서가 바뀌면 위치가 다른 세트를 가리키므로 놓는다.
        .onChange(of: workout.exercises.map { [$0.name, "\($0.sets.count)"] }) { picked = nil }
        .modifier(MemoAlert(name: $memoName))
        .sheet(isPresented: $isPicking) {
            ExercisePicker(taken: Set(workout.exercises.map(\.name)), showsRoutines: true) { store.addExercises($0) }
        }
        .sheet(item: $historyOf) { ExerciseHistoryView(name: $0.name) }
    }

    /// 직접 고른 세트를 보인다. 아래 바와 잠금화면도 그 종목을 가리킨다.
    private func pick(_ position: Workout.Position) {
        guard workout.contains(position) else { return }
        picked = position
        store.aim(at: workout.exercises[position.exercise].id)
    }

    @ViewBuilder private func set(_ position: Workout.Position) -> some View {
        let exercise = workout.exercises[position.exercise]
        let isDone = exercise.sets[position.set].done
        let last = store.library.previousSets(of: exercise.name, in: workout)
        let memo = store.library.memo(for: exercise.name)
        let isNext = position == workout.next
        HStack(spacing: 16) {
            Button {
                field = nil
                historyOf = exercise
            } label: { FigureView(exercise: exercise.name, size: isCompact ? 76 : 104) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(exercise.name) 지난 기록")
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.name).font((isCompact ? Font.headline : .title2).weight(.black)).lineLimit(2).minimumScaleFactor(0.7)
                Text("\(exercise.sets.count)세트 중 \(position.set + 1)번째").font(.headline).foregroundStyle(Color.accentText)
                if let last, last.indices.contains(position.set) {
                    Text("지난번 \(last[position.set].longText)")
                        .font(.subheadline).foregroundStyle(Color.muted)
                }
            }
            Spacer(minLength: 0)
        }
        if !memo.isEmpty {
            MemoRow(name: exercise.name, memo: memo, background: .card) {
                field = nil
                memoName = exercise.name
            }
        }
        VStack(spacing: 0) {
            if workout.held == position, let start = workout.holdStartedAt, let end = workout.holdEndsAt {
                HoldCell(start: start, end: end, height: isCompact ? 68 : 92, font: .largeTitle)
            } else {
                ForEach(exercise.kinds, id: \.self) { kind in
                    if kind != exercise.kinds.first { Color.control.frame(height: 1) }
                    stepper(SetField(position, kind), exercise.measure)
                }
            }
        }
        .card(padding: isCompact ? 8 : 12)
        sets(position, exercise)
        Button(isDone ? "완료 취소" : isNext && workout.canStartHold ? "버티기 시작" : "세트 완료") {
            field = nil
            if isNext { store.advance() } else { store.toggle(position) }
        }
        .buttonStyle(FilledButton(background: isDone ? .control : .accentFill, foreground: isDone ? .ink : .onAccent, height: isCompact ? 56 : 72, font: .title3))
        if let upcoming = upcoming(after: position) { nextCard(upcoming) }
    }

    private func stepper(_ target: SetField, _ measure: Measure?) -> some View {
        let label = target.kind.name, step = target.kind.step(for: measure), amount = target.kind.stepName(for: measure)
        return HStack(spacing: 8) {
            stepButton("minus", "\(label) \(amount) 빼기") { store.edit { $0.step(target, by: -step) } }
            Button { field = target } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(target.kind.text(workout.value(of: target))).font(.system(size: isCompact ? 46 : 52, weight: .black)).monospacedDigit()
                    if target.kind != .seconds { Text(target.kind.unit).font(.title3.weight(.bold)).foregroundStyle(field == target ? Color.onLive : .muted) }
                }
                .foregroundStyle(field == target ? Color.onLive : .ink)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: isCompact ? 68 : 92)
                .background(field == target ? Color.live : .clear, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(target.position.set + 1)세트 \(label) \(target.kind.text(workout.value(of: target)))")
            stepButton("plus", "\(label) \(amount) 더하기") { store.edit { $0.step(target, by: step) } }
        }
        .padding(.vertical, isCompact ? 0 : 4)
    }

    private func stepButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            // 열린 키패드는 자기가 받은 숫자로 다시 써 버리므로 먼저 닫는다.
            field = nil
            action()
        } label: {
            Image(systemName: icon).font(.title2.weight(.bold))
                .frame(width: 60, height: 60)
                .background(Color.control, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// 이 종목의 세트들. 누르면 그 세트를 보고 고친다. 좁은 화면에는 세 개쯤만 보이므로 지금 세트를 따라간다.
    private func sets(_ position: Workout.Position, _ exercise: Exercise) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(exercise.sets.indices, id: \.self) { index in
                        let set = exercise.sets[index]
                        let isShown = index == position.set
                        Button {
                            field = nil
                            pick(.init(exercise: position.exercise, set: index))
                        } label: {
                            chip(set.shortText, isDone: set.done)
                                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isShown ? Color.accentText : .clear, lineWidth: 2) }
                        }
                        .accessibilityLabel("\(index + 1)세트 보기" + (set.done ? ", 완료" : ""))
                        .accessibilityAddTraits(isShown ? .isSelected : [])
                    }
                    Button {
                        store.edit { $0.addSet(to: position.exercise) }
                        // 늘어난 만큼 옆으로 옮겨 이어서 누를 수 있게 한다.
                        Task { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("세트 추가", anchor: .trailing) } }
                    } label: { chip("+ 세트", isDone: false) }
                        .accessibilityLabel("세트 추가")
                        .id("세트 추가")
                }
                .buttonStyle(.plain)
            }
            .onAppear { proxy.scrollTo(position.set, anchor: .center) }
            .onChange(of: position) { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(position.set, anchor: .center) } }
        }
    }

    private func chip(_ text: String, isDone: Bool) -> some View {
        Text(text).font(.subheadline.weight(.bold)).foregroundStyle(isDone ? Color.accentText : Color.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(isDone ? Color.soft : Color.card, in: RoundedRectangle(cornerRadius: 12))
    }

    /// 이 종목 다음에 할 종목의 첫 세트
    private func upcoming(after position: Workout.Position) -> Workout.Position? {
        let order = Array(workout.exercises.indices.dropFirst(position.exercise + 1)) + Array(workout.exercises.indices.prefix(position.exercise))
        for index in order {
            if let set = workout.exercises[index].sets.firstIndex(where: { !$0.done }) { return .init(exercise: index, set: set) }
        }
        return nil
    }

    private func nextCard(_ next: Workout.Position) -> some View {
        let exercise = workout.exercises[next.exercise]
        let set = exercise.sets[next.set]
        return Button {
            field = nil
            pick(next)
        } label: {
            HStack(spacing: 12) {
                FigureView(exercise: exercise.name, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("다음 종목 · \(set.longText)").font(.caption).foregroundStyle(Color.muted)
                    Text(exercise.name).font(.callout.weight(.bold))
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
            }
            .card(padding: 10)
        }
        .buttonStyle(.plain)
    }
}
