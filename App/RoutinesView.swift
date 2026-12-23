import SwiftUI
import WorkoutCore

struct RoutineLabel: View {
    let routine: Routine

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(routine.name).font(.headline)
            Text(routine.exercises.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Color.muted).multilineTextAlignment(.leading)
        }
    }
}

struct RoutinesView: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var deleting: Routine?
    @State private var editing = UserDefaults.standard.string(forKey: "demo") == "editor"
        ? Library().routines.first : nil

    var body: some View {
        Page {
            Text("내 루틴").font(.title.weight(.black))
            Button("+ 새 루틴 만들기") { editing = Routine(name: "", exercises: []) }.buttonStyle(FilledButton.primary)
            Text("운동 중에 ‘루틴으로 저장’을 눌러도 여기에 추가됩니다.").font(.footnote).foregroundStyle(Color.muted)
            ForEach(store.library.routines) { routine in
                VStack(alignment: .leading, spacing: 12) {
                    RoutineLabel(routine: routine)
                    HStack(spacing: 8) {
                        Button("시작") { withAnimation(.easeOut(duration: 0.25)) { store.prepare(name: routine.name, exercises: routine.exercises) } }
                            .buttonStyle(FilledButton(height: 44))
                            .disabled(store.workout != nil)
                            .opacity(store.workout == nil ? 1 : 0.4)
                        Button("수정") { editing = routine }.buttonStyle(FilledButton(background: .control, foreground: .ink, height: 44))
                        Button("삭제") { deleting = routine }.buttonStyle(FilledButton.removal)
                    }
                }
                .card()
            }
        }
        .sheet(item: $editing) { RoutineEditor(routine: $0) }
        .alert("루틴을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { routine in
            Button("삭제", role: .destructive) { store.updateLibrary { $0.routines.removeAll { $0.id == routine.id } } }
            Button("취소", role: .cancel) {}
        } message: { Text($0.name) }
    }
}

/// 루틴 만들기와 고치기
struct RoutineEditor: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State var routine: Routine
    @State private var isPicking = false

    private var isNew: Bool { !store.library.routines.contains { $0.id == routine.id } }
    private var name: String { routine.name.trimmingCharacters(in: .whitespaces) }
    private var canSave: Bool { !name.isEmpty && !routine.exercises.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
          Reorderable(names: routine.exercises, onMove: { routine.exercises.moveItem(from: $0, to: $1) }) { handle in
            Page {
                SheetTitle(isNew ? "새 루틴 만들기" : "루틴 수정") { dismiss() }
                TextField("루틴 이름 (예: 가슴 · 삼두)", text: $routine.name)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
                if routine.exercises.count > 1 {
                    Text("종목을 꾹 누른 채 끌면 순서를 바꿀 수 있어요.").font(.caption).foregroundStyle(Color.muted)
                }
                ForEach(Array(routine.exercises.enumerated()), id: \.element) { index, exercise in
                    HStack(spacing: 6) {
                        HStack(spacing: 10) {
                            Text("\(index + 1)").font(.footnote).foregroundStyle(Color.muted).frame(width: 20)
                            FigureView(exercise: exercise, size: 48, isAnimated: true)
                            Text(exercise).font(.callout.weight(.bold))
                            Spacer(minLength: 0)
                        }
                        .modifier(handle(index))
                        icon("xmark", "\(exercise) 빼기") { routine.exercises.remove(at: index) }
                            .foregroundStyle(Color.dangerText)
                    }
                    .card(padding: 10)
                }
                Button("+ 운동 추가") { isPicking = true }.buttonStyle(FilledButton.secondary)
            }
          }
            Button("저장", action: save)
                .buttonStyle(FilledButton.primary)
                .disabled(!canSave).opacity(canSave ? 1 : 0.4)
                .padding(20)
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .interactiveDismissDisabled()
        .sheet(isPresented: $isPicking) {
            ExercisePicker { names in
                // 루틴에는 같은 종목을 한 번만 넣는다.
                routine.exercises += names.filter { !routine.exercises.contains($0) }
            }
        }
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.footnote.weight(.bold)).frame(width: 40, height: 44)
                .background(Color.control, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func save() {
        var saved = routine
        saved.name = name
        store.updateLibrary { library in
            if let index = library.routines.firstIndex(where: { $0.id == saved.id }) {
                library.routines[index] = saved
            } else {
                library.routines.append(saved)
            }
        }
        dismiss()
    }
}

/// 캘린더에서 저장한 루틴을 골라 오늘 계획으로 가져온다.
struct RoutinePicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    let onPick: (Routine) -> Void

    var body: some View {
        Page {
            SheetTitle("루틴 불러오기") { dismiss() }
            if store.library.routines.isEmpty {
                Text("저장한 루틴이 없습니다. 루틴 메뉴에서 만들 수 있어요.").font(.subheadline).foregroundStyle(Color.muted)
            }
            ForEach(store.library.routines) { routine in
                Button {
                    onPick(routine)
                    dismiss()
                } label: { RoutineLabel(routine: routine).card() }
                    .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
    }
}
