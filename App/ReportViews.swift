import SwiftUI
import WorkoutCore

struct MonthReportView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State private var month = Date()

    private var isCurrent: Bool { Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) }

    var body: some View {
        let report = Stats(store.library).report(forMonthOf: month)
        let (now, before) = (report.totals, report.previous)
        Page {
            SheetTitle("월간 리포트") { dismiss() }
            HStack {
                arrow("chevron.left", "이전 달", -1)
                Spacer()
                Text(korean(month, "yyyy년 M월")).font(.title3.weight(.black))
                Spacer()
                arrow("chevron.right", "다음 달", 1).disabled(isCurrent).opacity(isCurrent ? 0.3 : 1)
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    tile("운동 횟수", "\(now.workouts)회", "\(before.workouts)회")
                    tile("총 운동 시간", formatDuration(now.seconds), formatDuration(before.seconds))
                }
                GridRow {
                    tile("총 볼륨", formatVolume(now.volume), formatVolume(before.volume))
                    tile("완료 세트", "\(now.sets)세트", "\(before.sets)세트")
                }
            }
            if let weight = report.weight { weightCard(weight.start, weight.end) }
            if now.workouts == 0 {
                Text("이 달은 운동 기록이 없습니다.").font(.subheadline).foregroundStyle(Color.muted)
            } else {
                if !report.records.isEmpty { records(report.records) }
                bars("부위별 세트", report.parts.map { ($0.part.rawValue, $0.sets) }, labelWidth: 36)
                bars("많이 한 운동", report.topExercises.map { ($0.name, $0.sets) }, labelWidth: 130)
            }
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
    }

    private func tile(_ title: String, _ value: String, _ previous: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.title3.weight(.black)).lineLimit(1).minimumScaleFactor(0.6)
            Text("지난달 \(previous)").font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .card(padding: 14)
    }

    private func weightCard(_ start: Double, _ end: Double) -> some View {
        let change = ((end - start) * 10).rounded() / 10
        return HStack {
            Text("체중").font(.headline)
            Spacer()
            Text("\(formatKg(start)) → \(formatKg(end))kg").font(.callout.weight(.bold))
            Text(change == 0 ? "변화 없음" : (change > 0 ? "+" : "−") + formatKg(abs(change)))
                .font(.footnote.weight(.bold)).foregroundStyle(Color.link)
        }
        .card(padding: 14)
    }

    private func records(_ records: [PersonalRecord]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("이 달의 최고 기록", systemImage: "trophy.fill").font(.headline).foregroundStyle(Color.accentText)
            RecordRows(records: records)
        }
        .card(padding: 14)
    }

    private func bars(_ title: String, _ items: [(name: String, sets: Int)], labelWidth: CGFloat) -> some View {
        let most = max(items.map(\.sets).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            ForEach(items, id: \.name) { name, sets in
                HStack(spacing: 10) {
                    Text(name).lineLimit(1).minimumScaleFactor(0.7).frame(width: labelWidth, alignment: .leading)
                    GeometryReader { space in
                        Capsule().fill(Color.control)
                        Capsule().fill(Color.bar).frame(width: space.size.width * CGFloat(sets) / CGFloat(most))
                    }
                    .frame(height: 8)
                    Text("\(sets)세트").frame(width: 56, alignment: .trailing)
                }
                .font(.footnote)
            }
        }
        .card()
    }

    private func arrow(_ icon: String, _ label: String, _ step: Int) -> some View {
        Button { month = Calendar.current.date(byAdding: .month, value: step, to: month) ?? month } label: {
            Image(systemName: icon).frame(width: 44, height: 44)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 최고 기록을 종목마다 한 번씩, 그 종목의 기록을 한 묶음으로 보여준다.
struct RecordRows: View {
    let records: [PersonalRecord]

    var body: some View {
        ForEach(records.byExercise, id: \.exercise) { exercise, records in
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise).font(.subheadline.weight(.bold))
                Text(records.map(text).joined(separator: " · ")).font(.footnote).foregroundStyle(Color.muted)
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
        }
    }

    private func text(_ record: PersonalRecord) -> String {
        switch record.kind {
        case .weight: "최고 무게 \(formatKg(record.value))kg"
        case .oneRepMax: "예상 1RM \(String(format: "%.1f", record.value))kg"
        case .reps: "최고 횟수 \(Int(record.value))회"
        case .seconds: "최장 시간 \(formatClock(Int(record.value)))"
        case .km: "최장 거리 \(formatKg(record.value))km"
        }
    }
}
