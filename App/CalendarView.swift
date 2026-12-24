import SwiftUI
import WorkoutCore

/// 앱을 켜면 나오는 화면. 오늘이 든 한 주가 보이고, 여기서 운동을 계획하거나 지난 기록을 본다.
/// 위의 달력 버튼을 누르면 한 주 대신 한 달이 펼쳐진다.
struct CalendarView: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var month = Date()
    @State private var day = Date()
    @State private var showsMonth = UserDefaults.standard.string(forKey: "demo") == "month"
    @State private var deleting: WorkoutLog?
    @State private var isPicking = false
    @State private var isLoading = false
    /// 마지막으로 앱을 본 날. 날이 바뀌면 오늘로 돌아온다.
    @State private var seen = Date()
    @Environment(\.scenePhase) private var phase
    private let calendar = Calendar.current

    var body: some View {
        let stats = Stats(store.library)
        let logs = stats.logs(on: day)
        let plan = store.library.plan(on: day)
        let shown = showsMonth ? month : day
        let monthLogs = stats.logs(inMonthOf: shown)
        Page {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(korean(shown, "yyyy년 M월")).font(.title3.weight(.black))
                    Text("운동 \(monthLogs.count)회 · \(formatVolume(monthLogs.reduce(0) { $0 + $1.volume }))")
                        .font(.caption).foregroundStyle(Color.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if showsMonth {
                    iconButton("chevron.left", "이전 달") { stepMonth(-1) }
                    iconButton("chevron.right", "다음 달") { stepMonth(1) }
                }
                iconButton("calendar", showsMonth ? "한 주만 보기" : "전체 캘린더", isOn: showsMonth) {
                    month = day
                    withAnimation(.easeOut(duration: 0.2)) { showsMonth.toggle() }
                }
            }
            if showsMonth { monthGrid(stats) } else { weekStrip(stats) }
            HStack {
                Text(korean(day, "M월 d일 EEEE") + (isToday ? " · 오늘" : "")).font(.headline)
                Spacer()
                if !isToday {
                    Button("오늘로") { showToday() }
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.accentText)
                        .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                }
            }
            .frame(minHeight: 44)
            if let workout = store.workout {
                Button("진행 중인 운동으로 돌아가기 · \(workout.name)") { animate { store.returnToWorkout() } }
                    .buttonStyle(FilledButton.primary)
            } else if let plan {
                planCard(plan)
            } else if isToday || isAhead {
                Button("+ 운동 계획하기") { isPicking = true }.buttonStyle(FilledButton.primary)
                Button("루틴 불러오기") { isLoading = true }.buttonStyle(FilledButton.secondary)
            }
            if logs.isEmpty, plan == nil, !isToday, !isAhead {
                Text("이 날은 운동 기록이 없습니다.").font(.subheadline).foregroundStyle(Color.muted)
            }
            ForEach(logs) { log in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(log.name) · \(formatVolume(log.volume))").font(.headline)
                            Text("총 운동 시간 \(formatDuration(log.seconds))").font(.footnote).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        Button("삭제") { deleting = log }
                            .font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText)
                            .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                    }
                    ForEach(Array(log.exercises.enumerated()), id: \.offset) { _, exercise in
                        Text("\(exercise.name)  \(exercise.sets.summary)").font(.footnote)
                    }
                    Button("이 운동 다시 하기") { animate { store.prepare(repeating: log) } }
                        .buttonStyle(FilledButton.secondary)
                        .disabled(store.workout != nil)
                        .opacity(store.workout == nil ? 1 : 0.4)
                    if store.workout != nil {
                        Text("진행 중인 운동을 끝내거나 취소하면 다시 할 수 있습니다.")
                            .font(.caption).foregroundStyle(Color.muted)
                    }
                }
                .card()
            }
        }
        .sheet(isPresented: $isPicking) {
            ExercisePicker(showsRoutines: true) { names in
                animate { store.prepare(name: store.library.planName(for: names), exercises: names, for: isAhead ? day : nil) }
            }
        }
        .sheet(isPresented: $isLoading) {
            RoutinePicker { routine in
                animate { store.prepare(name: routine.name, exercises: routine.exercises, for: isAhead ? day : nil) }
            }
        }
        .onChange(of: phase) { _, new in
            guard new == .active else { return }
            if !calendar.isDateInToday(seen) { showToday() }
            seen = Date()
        }
        .onChange(of: store.summary?.id) { showToday() }
        .alert("이 기록을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { log in
            Button("삭제", role: .destructive) { store.updateLibrary { $0.logs.removeAll { $0.id == log.id } } }
            Button("취소", role: .cancel) {}
        } message: { Text("\($0.name) 기록은 되돌릴 수 없습니다.") }
    }

    private var isToday: Bool { calendar.isDateInToday(day) }

    /// 고른 날이 아직 오지 않았는지
    private var isAhead: Bool { calendar.startOfDay(for: day) > calendar.startOfDay(for: Date()) }

    private func planCard(_ plan: WorkoutPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isToday || isAhead ? "운동 계획" : "하지 않은 계획").font(.footnote).foregroundStyle(Color.accentText)
                    Text(plan.name).font(.headline)
                }
                Spacer()
                Button("삭제") { store.updateLibrary { $0.removePlan(on: plan.date) } }
                    .font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText)
                    .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                    .accessibilityLabel("계획 삭제")
            }
            ForEach(Array(plan.exercises.enumerated()), id: \.offset) { _, exercise in
                Text("\(exercise.name)  \(exercise.sets.summary)").font(.footnote)
            }
            Button(isAhead ? "계획 수정" : "이 계획으로 운동하기") { animate { store.open(plan) } }
                .buttonStyle(isAhead ? FilledButton.secondary : FilledButton.primary)
        }
        .card()
    }

    private func showToday() {
        day = Date()
        month = Date()
    }

    private func animate(_ change: () -> Void) {
        withAnimation(.easeOut(duration: 0.25), change)
    }

    private func dayCell(_ date: Date, hasLog: Bool) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: day)
        let hasPlan = store.library.plan(on: date) != nil
        return Button { day = date } label: {
            Text("\(calendar.component(.day, from: date))")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(hasLog ? .white : calendar.isDateInToday(date) ? Color.accentText : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(hasLog ? Color.accentBlue : Color.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .bottom) {
                    if hasPlan {
                        Circle().fill(hasLog ? Color.white : Color.accentText).frame(width: 5, height: 5).padding(.bottom, 5)
                    }
                }
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.ink : .clear, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(korean(date, "M월 d일") + (hasLog ? ", 운동함" : "") + (hasPlan ? ", 계획 있음" : ""))
    }

    private func monthGrid(_ stats: Stats) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
            ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) {
                Text($0).font(.caption).foregroundStyle(Color.muted)
            }
            ForEach(Array(stats.monthGrid(of: month).enumerated()), id: \.offset) { _, date in
                if let date { dayCell(date, hasLog: !stats.logs(on: date).isEmpty) } else { Color.clear }
            }
        }
    }

    /// 좌우로 밀어 7일씩 넘기는 한 주. 넘기면 같은 요일이 골라진다.
    private func weekStrip(_ stats: Stats) -> some View {
        let weeks = Weeks()
        let current = weeks.index(of: day)
        let today = weeks.index(of: Date())
        // 20년 앞뒤까지. 그보다 먼 날을 골랐으면 거기까지 늘린다.
        let range = min(today - 1040, current)...max(today + 1040, current)
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(range, id: \.self) { index in
                    HStack(spacing: 5) {
                        ForEach(weeks.days(in: index), id: \.self) { date in
                            VStack(spacing: 5) {
                                Text(korean(date, "E")).font(.caption).foregroundStyle(Color.muted)
                                dayCell(date, hasLog: !stats.logs(on: date).isEmpty)
                            }
                        }
                    }
                    .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(get: { current }, set: { if let index = $0 { day = weeks.move(day, to: index) } }))
    }

    private func stepMonth(_ step: Int) {
        month = calendar.date(byAdding: .month, value: step, to: month) ?? month
    }

    private func iconButton(_ icon: String, _ label: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 44, height: 44)
                .foregroundStyle(isOn ? Color.white : Color.ink)
                .background(isOn ? Color.accentBlue : Color.card, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
