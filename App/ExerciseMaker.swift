import SwiftUI
import WorkoutCore

extension Measure {
    var name: String {
        switch self {
        case .weight: "무게·횟수"
        case .reps: "맨몸"
        case .hold: "버티기"
        case .cardio: "유산소"
        }
    }
}

/// 내 운동 만들기와 고치기. 키보드가 아래를 가려도 닿도록 저장 버튼을 위에 둔다.
struct ExerciseMaker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    /// 고치는 종목. 새로 만들면 nil
    private let original: CatalogExercise?
    private let onSave: (String) -> Void
    @State private var name: String
    @State private var part: BodyPart
    @State private var icon: String
    @State private var measure: Measure
    @State private var error: String?
    @State private var isDeleting = false
    @FocusState private var isTyping: Bool

    init(name: String, onSave: @escaping (String) -> Void) {
        self.init(CatalogExercise(name: name, part: .chest), original: nil, onSave: onSave)
    }

    init(editing exercise: CatalogExercise) {
        self.init(exercise, original: exercise) { _ in }
    }

    private init(_ exercise: CatalogExercise, original: CatalogExercise?, onSave: @escaping (String) -> Void) {
        self.original = original
        self.onSave = onSave
        _name = State(initialValue: exercise.name)
        _part = State(initialValue: exercise.part)
        _icon = State(initialValue: exercise.icon ?? EquipmentIcon.standard)
        _measure = State(initialValue: exercise.measure ?? .weight)
    }

    var body: some View {
        Page {
            SheetTitle(original == nil ? "내 운동 만들기" : "내 운동 수정") { dismiss() }
            TextField("운동 이름 (예: 케이블 킥백)", text: $name)
                .focused($isTyping)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
            Chips(values: BodyPart.allCases, selection: $part, title: \.rawValue)
            VStack(alignment: .leading, spacing: 6) {
                Text("적는 것").font(.footnote).foregroundStyle(Color.muted)
                Chips(values: Measure.allCases, selection: $measure, title: \.name)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(Color.dangerText) }
            Button(original == nil ? "만들고 선택하기" : "저장", action: save).buttonStyle(FilledButton.primary)
            Text("아이콘").font(.headline).padding(.top, 6)
            IconGrid(selection: $icon)
            if original != nil { Button("이 운동 삭제") { isDeleting = true }.buttonStyle(FilledButton.removal).padding(.top, 10) }
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .scrollDismissesKeyboard(.interactively)
        .alert("이 운동을 삭제할까요?", isPresented: $isDeleting, presenting: original) { exercise in
            Button("삭제", role: .destructive) {
                dismiss()
                store.updateLibrary { $0.removeCustomExercise(exercise.name) }
            }
            Button("취소", role: .cancel) {}
        } message: { _ in Text("루틴과 계획에서도 빠집니다. 지난 기록은 남습니다.") }
        .task {
            guard original == nil else { return }
            // 화면이 다 올라온 뒤에 키보드를 연다.
            try? await Task.sleep(for: .seconds(0.4))
            isTyping = true
        }
    }

    private func save() {
        let name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty {
            error = "운동 이름을 입력하세요."
        } else if name != original?.name, store.library.catalog.contains(where: { $0.name == name }) {
            error = original == nil ? "이미 있는 운동입니다. 목록에서 검색하세요." : "같은 이름의 운동이 이미 있습니다."
        } else {
            isTyping = false
            let exercise = CatalogExercise(name: name, part: part, icon: icon, measure: measure)
            if let original {
                store.updateLibrary { $0.updateCustomExercise(original.name, to: exercise) }
                store.edit { $0.updateCustomExercise(original.name, to: exercise) }
            } else {
                store.updateLibrary { $0.customExercises.append(exercise) }
            }
            onSave(name)
            dismiss()
        }
    }
}
