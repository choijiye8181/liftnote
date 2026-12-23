import Charts
import SwiftUI
import WorkoutCore

struct StatsView: View {
    @EnvironmentObject private var store: WorkoutStore
    private enum Sheet: String, Identifiable {
        case weight, report
        var id: Self { self }
    }

    @State private var lift = "벤치프레스"
    @State private var sheet = Sheet(rawValue: UserDefaults.standard.string(forKey: "demo") ?? "")

    private struct Week: Identifiable {
        let label: String
        let volume: Double
        var id: String { label }
    }

    /// 대표 종목을 먼저, 그다음 기록이 있는 다른 종목
    private var lifts: [String] {
        let main = ["벤치프레스", "스쿼트", "데드리프트", "오버헤드 프레스"]
        return main + Set(store.library.logs.flatMap(\.exercises).map(\.name)).subtracting(main).sorted()
    }

    var body: some View {
        let stats = Stats(store.library)
        let points = stats.oneRepMaxes(of: lift)
        let best = points.map(\.oneRepMax).max()
        Page {
            Text("분석").font(.title.weight(.black))
            HStack(spacing: 10) {
                shortcut("체중", store.library.weights.last.map { "\(formatKg($0.kg))kg" } ?? "기록하기", .weight)
                shortcut("\(korean(Date(), "M월")) 리포트", "운동 \(stats.logs(inMonthOf: Date()).count)회", .report)
            }
            Chips(values: lifts, selection: $lift) { $0 }
            VStack(alignment: .leading, spacing: 6) {
                Text("예상 1RM (한 번 들 수 있는 최대 무게)").font(.caption).foregroundStyle(Color.muted)
                Text(best.map { String(format: "%.1fkg", $0) } ?? "기록 없음").font(.title.weight(.black))
                if points.count > 1 {
                    Chart(points) {
                        LineMark(x: .value("날짜", $0.date), y: .value("예상 1RM", $0.oneRepMax))
                            .foregroundStyle(Color.accentText)
                        PointMark(x: .value("날짜", $0.date), y: .value("예상 1RM", $0.oneRepMax))
                            .foregroundStyle(Color.accentText)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel(format: .dateTime.month(.defaultDigits).day()) } }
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
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .weight: WeightView()
            case .report: MonthReportView()
            }
        }
    }

    private func weekly(_ stats: Stats) -> some View {
        let weeks = zip([3, 2, 1, 0], ["3주 전", "2주 전", "지난주", "이번 주"]).map { ago, label in
            Week(label: label, volume: stats.logs(weeksAgo: ago, from: Date()).reduce(0) { $0 + $1.volume })
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("최근 4주 볼륨").font(.headline)
            Chart(weeks) { week in
                BarMark(x: .value("주", week.label), y: .value("볼륨", week.volume), width: .ratio(0.7))
                    .foregroundStyle(Color.accentText)
                    .cornerRadius(6)
                    .annotation { Text(String(format: "%.1ft", week.volume / 1000)).font(.caption2) }
            }
            .chartYAxis(.hidden)
            .frame(height: 150)
        }
        .card()
    }

    private func shortcut(_ title: String, _ value: String, _ target: Sheet) -> some View {
        Button { sheet = target } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.caption).foregroundStyle(Color.muted)
                    Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }
}
