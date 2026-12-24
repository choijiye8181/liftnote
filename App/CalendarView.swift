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
        let scheduled = store.library.scheduled(on: day, now: Date())
        let shown = showsMonth ? month : day
        let monthLogs = stats.logs(inMonthOf: shown)
        Page(hasBar: true) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(korean(shown, isThisYear(shown) ? "M월" : "yyyy년 M월")).font(.title.weight(.black))
                    if showsMonth {
                        Text("운동 \(monthLogs.count)회 · \(formatVolume(monthLogs.reduce(0) { $0 + $1.volume }))")
                            .font(.caption).foregroundStyle(Color.muted)
                    }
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
            if !isToday {
                HStack {
                    Text(korean(day, "M월 d일 EEEE")).font(.headline)
                    Spacer()
                    Button("오늘로") { showToday() }
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.link)
                        .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                }
            }
            if let workout = store.workout {
                Button("진행 중인 운동으로 돌아가기 · \(workout.name)") { animate { store.returnToWorkout() } }
                    .buttonStyle(FilledButton.primary)
            } else if let scheduled {
                planCard(scheduled)
            } else if isToday || isAhead {
                Button("+ 운동 계획하기") { isPicking = true }.buttonStyle(FilledButton.primary)
                Button("루틴 불러오기") { isLoading = true }.buttonStyle(FilledButton.secondary)
            }
            if logs.isEmpty, scheduled == nil, !isToday, !isAhead {
                Text("이 날은 운동 기록이 없습니다.").font(.subheadline).foregroundStyle(Color.muted)
            }
            ForEach(logs) { log in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(log.name).font(.headline)
                            Text("\(formatDuration(log.seconds)) · \(formatVolume(log.volume))").font(.footnote).foregroundStyle(Color.muted)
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
            if isToday, store.workout == nil {
                rested(stats)
                if logs.isEmpty, let last = store.library.logs.filter({ $0.date < Date() }).max(by: { $0.date < $1.date }) { lastWorkout(last) }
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

    private func isThisYear(_ date: Date) -> Bool { calendar.isDate(date, equalTo: Date(), toGranularity: .year) }

    private func planCard(_ scheduled: ScheduledWorkout) -> some View {
        let plan = scheduled.plan
        let when = isToday ? "오늘 · " : isAhead ? "" : "하지 않은 "
        let minutes = store.library.logs.filter { $0.name == plan.name }.max { $0.date < $1.date }?.seconds
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(when + (scheduled.isRepeat ? "매주 \(korean(plan.date, "EEEE"))" : isToday || isAhead ? "운동 계획" : "계획"))
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.link)
                    Text(plan.name).font(.title2.weight(.black))
                }
                Spacer(minLength: 0)
                Menu {
                    if !isAhead {
                        Button("시작 전에 고치기", systemImage: "pencil") { animate { store.open(plan) } }
                    }
                    if scheduled.isRepeat {
                        Button("이 날만 쉬기", systemImage: "moon.zzz") { store.updateLibrary { $0.skipRepeat(on: plan.date, now: Date()) } }
                    } else {
                        Button("계획 삭제", systemImage: "trash", role: .destructive) { store.updateLibrary { $0.removePlan(on: plan.date) } }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44, alignment: .topTrailing).contentShape(Rectangle())
                }
                .accessibilityLabel("계획 더 보기")
            }
            HStack(spacing: 8) {
                ForEach(Array(plan.exercises.prefix(4).enumerated()), id: \.offset) { _, exercise in
                    FigureView(exercise: exercise.name, size: 66)
                }
                if plan.exercises.count > 4 { Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(plan.exercises.map(\.name).joined(separator: ", "))
            Text(["\(plan.exercises.count)종목", "\(plan.exercises.reduce(0) { $0 + $1.sets.count })세트",
                  minutes.map { "지난번 \(formatDuration($0))" }].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Color.muted)
            if isAhead {
                Button("계획 수정") { animate { store.open(plan) } }.buttonStyle(FilledButton.secondary)
            } else {
                Button("운동 시작") { animate { store.start(plan) } }.buttonStyle(FilledButton(height: 54))
            }
            if isToday {
                Button("다른 운동 고르기") { isPicking = true }
                    .buttonStyle(FilledButton(background: .clear, foreground: .link, height: 44))
            }
        }
        .card()
    }

    @ViewBuilder private func rested(_ stats: Stats) -> some View {
        let parts = stats.restedParts(at: Date()).prefix(3)
        if !parts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("오래 쉰 부위").font(.subheadline.weight(.bold))
                HStack(spacing: 8) {
                    ForEach(parts) { status in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status.part.rawValue).font(.caption)
                            Text("\(status.days ?? 0)일").font(.headline.weight(.black))
                        }
                        .foregroundStyle(status.isOverdue ? Color.warmText : Color.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(status.isOverdue ? Color.warm : Color.page, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .card()
        }
    }

    /// 가장 최근 운동. 누르면 그 날의 기록을 본다.
    private func lastWorkout(_ log: WorkoutLog) -> some View {
        Button { day = log.date } label: {
            HStack(spacing: 12) {
                if let first = log.exercises.first { FigureView(exercise: first.name, size: 44) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(daysAgo(log.date)) · \(log.name)").font(.subheadline.weight(.bold)).lineLimit(1)
                    Text("\(formatDuration(log.seconds)) · \(formatVolume(log.volume))").font(.caption).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
    }

    private func showToday() {
        day = Date()
        month = Date()
    }

    private func animate(_ change: () -> Void) {
        withAnimation(.easeOut(duration: 0.25), change)
    }

    /// 한 달 달력의 하루
    private func dayCell(_ date: Date, hasLog: Bool) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: day)
        let hasPlan = !hasLog && store.library.scheduled(on: date, now: Date()) != nil
        return Button { day = date } label: {
            Text("\(calendar.component(.day, from: date))")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(hasLog ? .white : calendar.isDateInToday(date) ? Color.link : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(hasLog ? Color.selected : Color.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .bottom) {
                    if hasPlan { Circle().fill(Color.link).frame(width: 5, height: 5).padding(.bottom, 5) }
                }
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.ink : .clear, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayLabel(date, hasLog: hasLog, hasPlan: hasPlan))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 한 주의 하루. 한 운동은 ✓와 부위, 할 운동은 부위를 아래에 적는다.
    private func dayColumn(_ date: Date, logs: [WorkoutLog]) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: day)
        let plan = logs.isEmpty ? store.library.scheduled(on: date, now: Date())?.plan : nil
        let names = logs.isEmpty ? plan?.exercises.map(\.name) ?? [] : logs.flatMap(\.exercises).map(\.name)
        return Button { day = date } label: {
            VStack(spacing: 5) {
                Text(korean(date, "E")).font(.caption).opacity(0.8)
                Text("\(calendar.component(.day, from: date))").font(.title3.weight(.bold))
                    .foregroundStyle(selected ? .white : calendar.isDateInToday(date) ? Color.link : Color.ink)
                HStack(spacing: 1) {
                    if !logs.isEmpty { Image(systemName: "checkmark").font(.system(size: 9, weight: .black)) }
                    Text(store.library.shortName(for: names)).font(.caption2.weight(.bold))
                }
                .foregroundStyle(selected ? .white : logs.isEmpty ? Color.muted : Color.link)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(height: 14)
            }
            .foregroundStyle(selected ? .white : Color.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(selected ? Color.selected : .clear, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayLabel(date, hasLog: !logs.isEmpty, hasPlan: plan != nil))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func dayLabel(_ date: Date, hasLog: Bool, hasPlan: Bool) -> String {
        korean(date, "M월 d일") + (hasLog ? ", 운동함" : "") + (hasPlan ? ", 계획 있음" : "")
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
                    HStack(spacing: 2) {
                        ForEach(weeks.days(in: index), id: \.self) { dayColumn($0, logs: stats.logs(on: $0)) }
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
                .background(isOn ? Color.selected : .clear, in: Circle())
                .contentShape(Circle())
                .glass(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
