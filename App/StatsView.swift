import Charts
import SwiftUI
import WorkoutCore

struct StatsView: View {
    @EnvironmentObject private var store: WorkoutStore
    private enum Section: String, CaseIterable {
        case summary = "요약", strength = "근력", body = "몸"
    }

    @State private var section: Section = {
        switch UserDefaults.standard.string(forKey: "demo") {
        case "strength": .strength
        case "body", "record": .body
        default: .summary
        }
    }()
    @State private var isReportOpen = UserDefaults.standard.string(forKey: "demo") == "report"
    @State private var isRecording = UserDefaults.standard.string(forKey: "demo") == "record"

    var body: some View {
        Page(hasBar: true) {
            HStack {
                Text("분석").font(.title.weight(.black))
                Spacer()
                if section == .body {
                    Button("+ 기록") { isRecording = true }
                        .buttonStyle(FilledButton(height: 44)).frame(width: 84)
                        .accessibilityLabel("인바디 기록하기")
                }
            }
            .frame(minHeight: 44)
            Segments(values: Section.allCases, selection: $section) { $0.rawValue }
            switch section {
            case .summary: summary
            case .strength: StrengthStats()
            case .body: BodyStats { isRecording = true }
            }
        }
        .sheet(isPresented: $isReportOpen) { MonthReportView() }
        .sheet(isPresented: $isRecording) { BodyForm() }
    }

    @ViewBuilder private var summary: some View {
        let stats = Stats(store.library)
        let month = stats.logs(inMonthOf: Date())
        Button { section = .body } label: { BodySummary(library: store.library) }.buttonStyle(.plain)
        PartSetsCard(parts: stats.partStatus(at: Date()))
        if store.workout == nil { suggestion(stats) }
        Button { isReportOpen = true } label: {
            LinkCard(title: "\(korean(Date(), "M월")) 리포트",
                     value: "운동 \(month.count)회 · \(formatDuration(month.reduce(0) { $0 + $1.seconds }))")
        }
        .buttonStyle(.plain)
    }

    /// 오늘 할 운동이나 저장한 루틴 가운데 오래 쉰 부위를 채우는 것
    @ViewBuilder private func suggestion(_ stats: Stats) -> some View {
        let now = Date()
        let plan = store.library.scheduled(on: now, now: now)?.plan
        let planned = stats.overdueParts(in: plan?.exercises.map(\.name) ?? [], at: now)
        if let plan, !planned.isEmpty {
            suggestionCard("오늘 \(plan.name)", planned, button: "계획 보기") { store.tab = .calendar }
        } else if plan == nil, let routine = stats.suggestedRoutine(at: now) {
            suggestionCard(routine.name, stats.overdueParts(in: routine.exercises, at: now), button: "루틴 열기") {
                store.prepare(name: routine.name, exercises: routine.exercises)
            }
        }
    }

    private func suggestionCard(_ name: String, _ parts: [BodyPart], button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(name) 루틴이면").font(.caption).foregroundStyle(Color.muted).lineLimit(1)
                Text("오래 쉰 \(parts.map(\.rawValue).joined(separator: " · "))까지 채워요").font(.subheadline.weight(.bold))
            }
            Spacer(minLength: 0)
            Button(button) { withAnimation(.easeOut(duration: 0.25), action) }
                .buttonStyle(FilledButton(height: 44)).frame(width: 92)
        }
        .card(padding: 14)
    }
}

/// 부위별로 최근 7일 동안 한 세트와 마지막으로 한 날
private struct PartSetsCard: View {
    let parts: [PartStatus]

    var body: some View {
        let most = max(parts.map(\.sets).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("부위별 세트").font(.headline)
                Spacer()
                Text("최근 7일 \(parts.reduce(0) { $0 + $1.sets })세트").font(.footnote.weight(.bold)).foregroundStyle(Color.link)
            }
            ForEach(parts) { status in
                HStack(spacing: 10) {
                    Text(status.part.rawValue).frame(width: 34, alignment: .leading)
                    GeometryReader { space in
                        Capsule().fill(Color.control)
                        Capsule().fill(Color.bar).frame(width: space.size.width * CGFloat(status.sets) / CGFloat(most))
                    }
                    .frame(height: 10)
                    Text("\(status.sets)세트").frame(width: 50, alignment: .trailing)
                    Text(status.days.map(daysAgo) ?? "기록 없음")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(status.isOverdue ? Color.warmText : Color.muted)
                        .frame(width: 62, height: 26)
                        .background(status.isOverdue ? Color.warm : Color.page, in: RoundedRectangle(cornerRadius: 9))
                }
                .font(.footnote.weight(.bold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}

/// 종목별 예상 1RM과 추천 무게, 주간 볼륨
private struct StrengthStats: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var lift = "벤치프레스"

    private struct Week: Identifiable {
        let label: String
        let volume: Double
        var id: String { label }
    }

    /// 대표 종목을 먼저, 그다음 기록이 있는 다른 종목
    private var lifts: [String] {
        let main = ["벤치프레스", "스쿼트", "데드리프트", "오버헤드 프레스"]
        return main + Set(store.library.logs.flatMap(\.exercises).filter { $0.sets.contains { $0.oneRepMax > 0 } }.map(\.name)).subtracting(main).sorted()
    }

    var body: some View {
        let stats = Stats(store.library)
        let points = stats.oneRepMaxes(of: lift)
        let best = points.map(\.oneRepMax).max()
        Chips(values: lifts, selection: $lift) { $0 }
        VStack(alignment: .leading, spacing: 6) {
            Text("예상 1RM (한 번 들 수 있는 최대 무게)").font(.caption).foregroundStyle(Color.muted)
            Text(best.map { String(format: "%.1fkg", $0) } ?? "기록 없음").font(.title.weight(.black))
            if points.count > 1 {
                Chart(points) {
                    LineMark(x: .value("날짜", $0.date), y: .value("예상 1RM", $0.oneRepMax)).foregroundStyle(Color.link)
                    PointMark(x: .value("날짜", $0.date), y: .value("예상 1RM", $0.oneRepMax)).foregroundStyle(Color.link)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .dateAxis()
                .frame(height: 130)
            }
        }
        .card()
        VStack(alignment: .leading, spacing: 8) {
            Text("훈련 강도별 추천 무게").font(.headline)
            ForEach([("최대 근력 90%", 0.9), ("근력 80%", 0.8), ("근비대 70%", 0.7), ("근지구력 60%", 0.6)], id: \.0) { label, ratio in
                HStack {
                    Text(label)
                    Spacer()
                    Text(best.map { formatKg(($0 * ratio / 2.5).rounded() * 2.5) + "kg" } ?? "-").fontWeight(.bold)
                }
                .font(.subheadline)
            }
        }
        .card()
        weekly(stats)
    }

    private func weekly(_ stats: Stats) -> some View {
        let weeks = zip([3, 2, 1, 0], ["3주 전", "2주 전", "지난주", "이번 주"]).map { ago, label in
            Week(label: label, volume: stats.logs(weeksAgo: ago, from: Date()).reduce(0) { $0 + $1.volume })
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("최근 4주 볼륨").font(.headline)
            Chart(weeks) { week in
                BarMark(x: .value("주", week.label), y: .value("볼륨", week.volume), width: .ratio(0.7))
                    .foregroundStyle(Color.link)
                    .cornerRadius(6)
                    .annotation { Text(String(format: "%.1ft", week.volume / 1000)).font(.caption2) }
            }
            .chartYAxis(.hidden)
            .frame(height: 150)
        }
        .card()
    }
}
