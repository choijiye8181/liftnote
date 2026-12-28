import Charts
import SwiftUI
import WorkoutCore

/// 운동하다가 연 창에서 그 종목에 할 수 있는 일. 누르면 창이 닫힌다.
struct ExerciseAction: Identifiable {
    let title: String
    let icon: String
    var isRemoval = false
    let run: () -> Void
    var id: String { title }
}

/// 한 종목을 그동안 어떻게 해 왔는지. 운동하다가 종목 그림이나 이름을 누르면 열린다.
struct ExerciseHistoryView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    let name: String
    var actions: [ExerciseAction] = []
    @State private var memoName: String?
    @State private var isSettingRest = false

    var body: some View {
        let history = store.library.history(of: name)
        let memo = store.library.memo(for: name)
        Page {
            HStack(spacing: 12) {
                FigureView(exercise: name, size: 56, isAnimated: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.title3.weight(.black)).lineLimit(2).minimumScaleFactor(0.7)
                    Text(subtitle(history)).font(.footnote).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Button("닫기") { dismiss() }.font(.callout.weight(.bold)).frame(minWidth: 44, minHeight: 44)
            }
            HStack(spacing: 10) {
                setting("휴식 시간", formatClock(store.library.rest(for: name))) { isSettingRest = true }
                setting("메모", memo.isEmpty ? "없음" : memo) { memoName = name }
            }
            .fixedSize(horizontal: false, vertical: true)
            if !actions.isEmpty { buttons }
            if history.sessions.isEmpty {
                Text("아직 기록이 없습니다. 운동을 마치면 여기에 쌓여요.").font(.subheadline).foregroundStyle(Color.muted)
            } else {
                bests(history)
                if history.points.count > 1 { chart(history) }
                sessions(history)
            }
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .modifier(MemoAlert(name: $memoName))
        .sheet(isPresented: $isSettingRest) { RestSettingView(name: name).presentationDetents([.height(340)]) }
    }

    private var buttons: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: actions.count == 3 ? 3 : 2), spacing: 10) {
            ForEach(actions) { action in
                Button {
                    action.run()
                    dismiss()
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: action.icon).font(.title3.weight(.semibold)).frame(height: 24)
                        Text(action.title).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(action.isRemoval ? Color.dangerText : Color.link)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 74)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func subtitle(_ history: ExerciseHistory) -> String {
        let part = store.library.part(of: name).rawValue
        return history.sessions.first.map { "\(part) · 마지막으로 \(daysAgo($0.date)) · \(history.sessions.count)번 함" } ?? part
    }

    /// 누르면 고치는 칸
    private func setting(_ title: String, _ value: String, edit: @escaping () -> Void) -> some View {
        Button(action: edit) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.caption).foregroundStyle(Color.muted)
                    Text(value).font(.subheadline.weight(.bold)).lineLimit(3).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "pencil").foregroundStyle(Color.link)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(value) 고치기")
    }

    private func bests(_ history: ExerciseHistory) -> some View {
        HStack(spacing: 10) {
            ForEach(history.bests, id: \.title) { best in
                VStack(alignment: .leading, spacing: 0) {
                    Text(best.title).font(.caption).foregroundStyle(Color.muted)
                    Text(best.value).font(.title3.weight(.black).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                }
                .card(padding: 14)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func chart(_ history: ExerciseHistory) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(history.chartTitle).font(.subheadline.weight(.bold))
            Chart(history.points) {
                LineMark(x: .value("날짜", $0.date), y: .value(history.chartTitle, $0.value)).foregroundStyle(Color.link)
                PointMark(x: .value("날짜", $0.date), y: .value(history.chartTitle, $0.value)).foregroundStyle(Color.link)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .dateAxis()
            .frame(height: 130)
        }
        .card()
    }

    private func sessions(_ history: ExerciseHistory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("지난 기록").font(.subheadline.weight(.bold)).padding(.bottom, 4)
            ForEach(Array(history.sessions.prefix(20).enumerated()), id: \.element.id) { index, session in
                if index > 0 { Color.control.frame(height: 1) }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(korean(session.date, "M월 d일 E")).font(.subheadline.weight(.bold))
                        Text(session.sets.summary).font(.footnote.monospacedDigit()).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 8)
                    if session.sets.plannedVolume > 0 {
                        Text(formatVolume(session.sets.plannedVolume)).font(.footnote.weight(.bold).monospacedDigit())
                    }
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}
