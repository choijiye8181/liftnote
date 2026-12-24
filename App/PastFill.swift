import SwiftUI
import WorkoutCore

/// 어느 날의 기록으로 채웠는지 보여 주는 줄. 누르면 다른 날을 고른다. 고를 기록이 없으면 보이지 않는다.
struct PastFillRow: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    let change: () -> Void

    var body: some View {
        let logs = store.library.pastLogs(for: workout)
        if !logs.isEmpty {
            let index = logs.firstIndex { $0.id == workout.filledFrom }
            Button(action: change) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title(index, logs)).font(.subheadline.weight(.bold)).foregroundStyle(Color.accentText)
                        Text(subtitle(index, logs)).font(.caption).foregroundStyle(Color.ink)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("변경").font(.subheadline.weight(.bold)).foregroundStyle(Color.onAccent)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Color.accentFill, in: Capsule())
                        .fixedSize()
                }
                .padding(.leading, 14).padding(.trailing, 10)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Color.soft, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("지난 기록 변경, \(title(index, logs))")
            .accessibilityAddTraits(.isButton)
        }
    }

    private func title(_ index: Int?, _ logs: [WorkoutLog]) -> String {
        guard let index else { return "지난 기록으로 채우기" }
        return index == 0 ? "마지막 기록으로 채움" : "\(korean(logs[index].date, "M월 d일")) 기록으로 채움"
    }

    private func subtitle(_ index: Int?, _ logs: [WorkoutLog]) -> String {
        guard let index else { return "지난 날짜의 세트와 무게" }
        let date = logs[index].date
        return "\(korean(date, index == 0 ? "M월 d일 EEEE" : "EEEE")) · \(daysAgo(date))"
    }
}

/// 같은 루틴을 했던 날짜를 최근 20번까지 보여 주고, 고른 날의 세트와 무게로 채운다.
struct PastFillView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    let workout: Workout

    var body: some View {
        let logs = store.library.pastLogs(for: workout)
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                SheetTitle("지난 기록") { dismiss() }
                Text("\(workout.name) · 고른 날의 세트와 무게로 채워요." + (workout.completedSets > 0 ? " 완료한 세트는 그대로예요." : ""))
                    .font(.footnote).foregroundStyle(Color.muted)
            }
            .padding(.horizontal, 20)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(logs) { log in row(log, isLast: log.id == logs.first?.id) }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .padding(.top, 20)
        .foregroundStyle(Color.ink)
        .background(Color.page.ignoresSafeArea())
        .presentationDetents([.fraction(0.8), .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ log: WorkoutLog, isLast: Bool) -> some View {
        let isFilled = log.id == workout.filledFrom
        return Button {
            store.edit { store.library.refill(&$0, from: log) }
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(korean(log.date, "M월 d일 EEE")).font(.callout.weight(.black))
                    Text(daysAgo(log.date) + (isLast ? " · 마지막" : "")).font(.footnote)
                        .foregroundStyle(isLast ? Color.accentText : Color.muted)
                    Spacer(minLength: 0)
                    if isFilled { Image(systemName: "checkmark").font(.callout.weight(.bold)).foregroundStyle(Color.accentText) }
                }
                .frame(minHeight: 24)
                ForEach(Array(log.exercises.prefix(3).enumerated()), id: \.offset) { _, exercise in
                    HStack(spacing: 8) {
                        Text(exercise.name).foregroundStyle(Color.muted)
                        Spacer(minLength: 0)
                        Text(exercise.summary).fontWeight(.bold).monospacedDigit().layoutPriority(1)
                    }
                    .font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                }
                if log.exercises.count > 3 {
                    Text("외 \(log.exercises.count - 3)개").font(.footnote).foregroundStyle(Color.muted)
                }
            }
            .card(padding: 14)
            .overlay { if isFilled { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.accentText, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isFilled ? .isSelected : [])
    }
}
