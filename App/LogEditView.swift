import SwiftUI
import WorkoutCore

/// 지난 기록 고치기와, 앱을 켜지 않고 한 지난 운동 추가. 저장을 눌러야 바뀐다.
struct LogEditView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    private let day: Date
    /// 고치는 기록. 새로 추가할 때는 nil
    private let log: WorkoutLog?
    @State private var edited: Workout
    @State private var minutes: Int
    @State private var field: SetField?
    @State private var isPicking = false
    @State private var isLeaving = false
    /// 하나 남은 세트를 지우려는 종목
    @State private var deleting: Exercise?
    private let original: Workout
    private let originalMinutes: Int

    /// 그날 한 운동을 새로 적는다. 무게와 횟수는 지난번에 한 것으로 채워 둔다.
    init(adding workout: Workout, on day: Date) {
        self.day = day
        log = nil
        original = workout
        originalMinutes = 60
        _edited = State(initialValue: workout)
        _minutes = State(initialValue: 60)
    }

    init(log: WorkoutLog, library: Library) {
        day = log.date
        self.log = log
        original = library.editable(log)
        originalMinutes = Int((log.seconds / 60).rounded())
        _edited = State(initialValue: original)
        _minutes = State(initialValue: originalMinutes)
    }

    private var isChanged: Bool { log == nil || edited.exercises != original.exercises || minutes != originalMinutes }
    /// 새로 적는 운동은 종목을 넣고 뺄 때마다 이름이 따라 바뀐다.
    private var name: String {
        if let log { return log.name }
        let same = edited.exercises.map(\.name) == original.exercises.map(\.name)
        return same ? original.name : store.library.planName(for: edited.exercises.map(\.name))
    }
    private var isEmpty: Bool { edited.exercises.allSatisfy(\.sets.isEmpty) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                Page {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(log == nil ? "지난 운동 추가" : "기록 고치기").font(.title2.weight(.black))
                            Text("\(korean(day, "M월 d일 EEEE")) · \(name)").font(.footnote).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        Button("닫기") { if isChanged { isLeaving = true } else { dismiss() } }
                            .font(.callout.weight(.bold)).frame(minWidth: 44, minHeight: 44)
                    }
                    time
                    ForEach(Array(edited.exercises.enumerated()), id: \.element.id) { index, exercise in card(index, exercise) }
                    Button("+ 운동 추가") {
                        field = nil
                        isPicking = true
                    }
                    .buttonStyle(FilledButton.secondary)
                }
                .onChange(of: field) { _, new in
                    if let new { withAnimation { proxy.scrollTo(rowID(new.position), anchor: .center) } }
                }
            }
            if let field, edited.contains(field.position) {
                KeypadView(workout: edited, field: field, move: { self.field = $0 }, setValue: { edited.setValue($0, of: field) })
                    .id(field.keypadID(in: edited))
            } else {
                Button("저장", action: save)
                    .buttonStyle(FilledButton(height: 56))
                    .disabled(isEmpty || !isChanged).opacity(isEmpty || !isChanged ? 0.4 : 1)
                    .padding(.horizontal, 20).padding(.vertical, 12)
            }
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .interactiveDismissDisabled(isChanged)
        .sheet(isPresented: $isPicking) {
            ExercisePicker { names in edited.exercises += names.map(store.library.newExercise) }
        }
        .alert("종목을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { exercise in
            Button("삭제", role: .destructive) {
                field = nil
                edited.removeExercise(exercise.id)
            }
            Button("취소", role: .cancel) {}
        } message: { Text("마지막 세트를 지우면 \($0.name)도 목록에서 삭제됩니다.") }
        .alert(log == nil ? "적은 내용을 버릴까요?" : "고친 내용을 버릴까요?", isPresented: $isLeaving) {
            Button("버리기", role: .destructive) { dismiss() }
            Button(log == nil ? "계속 적기" : "계속 고치기", role: .cancel) {}
        }
    }

    private var time: some View {
        HStack(spacing: 8) {
            Text("운동 시간").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            timeButton("minus", "운동 시간 5분 빼기", -5)
            Text(formatDuration(TimeInterval(minutes * 60))).font(.headline.monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 80)
            timeButton("plus", "운동 시간 5분 더하기", 5)
        }
        .card(padding: 12)
    }

    private func timeButton(_ icon: String, _ label: String, _ amount: Int) -> some View {
        Button { minutes = max(1, minutes + amount) } label: {
            Image(systemName: icon).font(.headline).frame(width: 44, height: 44)
                .background(Color.control, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func card(_ index: Int, _ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                FigureView(exercise: exercise.name, size: 44)
                Text(exercise.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Button {
                    field = nil
                    edited.exercises.remove(at: index)
                } label: {
                    Image(systemName: "trash").foregroundStyle(Color.dangerText)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(exercise.name) 빼기")
            }
            HStack(spacing: 8) {
                Text("세트").frame(width: 28)
                ForEach(exercise.kinds, id: \.self) { Text($0.unit).frame(maxWidth: .infinity) }
                Color.clear.frame(width: 44, height: 1)
            }
            .font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.6)
            ForEach(exercise.sets.indices, id: \.self) { set in
                let position = Workout.Position(exercise: index, set: set)
                HStack(spacing: 8) {
                    Text("\(set + 1)").font(.callout.weight(.bold)).foregroundStyle(Color.muted).frame(width: 28)
                    ForEach(exercise.kinds, id: \.self) { SetCell(workout: edited, target: SetField(position, $0), field: $field) }
                    Button {
                        if exercise.sets.count == 1 {
                            deleting = exercise
                        } else {
                            // 숫자를 고치던 중이면 이어서 고친다.
                            field = field?.afterRemoving(position, from: edited)
                            edited.removeSet(position)
                        }
                    } label: {
                        Image(systemName: "minus.circle").foregroundStyle(Color.dangerText)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(set + 1)세트 삭제")
                }
                .id(rowID(position))
            }
            Button("+ 세트 추가") {
                field = nil
                edited.addSet(to: index)
            }
            .buttonStyle(FilledButton(background: .clear, foreground: .link, height: 44))
        }
        .card(padding: 14)
    }

    private func rowID(_ p: Workout.Position) -> String { "\(p.exercise)-\(p.set)" }

    private func save() {
        if let log {
            let seconds = minutes == originalMinutes ? log.seconds : TimeInterval(minutes * 60)
            store.updateLibrary { $0.replace(log.id, with: edited, seconds: seconds) }
        } else {
            var added = edited
            added.name = name
            store.updateLibrary { $0.add(added, on: day, seconds: TimeInterval(minutes * 60)) }
        }
        dismiss()
    }
}
