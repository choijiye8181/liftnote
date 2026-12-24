import Charts
import SwiftUI
import WorkoutCore

/// 분석 화면에 보이는 최근 체중·골격근량·체지방률과 지난번에서 달라진 만큼
struct BodySummary: View {
    let library: Library

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("체중 · 인바디").font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
            }
            if library.bodies.isEmpty {
                Text("체중, 골격근량, 체지방률을 기록해 보세요.").font(.subheadline).foregroundStyle(Color.muted)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    ForEach([BodyMetric.weight, .muscle, .fatPercent], id: \.self, content: column)
                }
            }
            BodyCheckNotice(library: library)
        }
        .card()
        .contentShape(Rectangle())
    }

    private func column(_ metric: BodyMetric) -> some View {
        let latest = library.latest(metric)
        return VStack(alignment: .leading, spacing: 2) {
            Text(metric.rawValue).font(.caption).foregroundStyle(Color.muted)
            Text(latest.map { formatKg($0.value) + metric.unit } ?? "-").font(.title3.weight(.black))
            if let change = latest?.change { Text(changeText(change)).font(.caption).foregroundStyle(Color.accentText) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 다음에 인바디를 잴 날
private struct BodyCheckNotice: View {
    let library: Library

    var body: some View {
        if let day = library.bodyCheckDay() {
            if day <= Date() {
                Text("인바디를 다시 잴 때가 됐어요").font(.footnote.weight(.bold)).foregroundStyle(Color.accentText)
            } else {
                Text("다음 인바디 \(korean(day, "M월 d일"))").font(.footnote).foregroundStyle(Color.muted)
            }
        }
    }
}

private func changeText(_ change: Double) -> String {
    change == 0 ? "변화 없음" : (change > 0 ? "+" : "−") + formatKg(abs(change))
}

/// 체중과 인바디 결과 적기, 항목별 변화 그래프, 측정 주기, 지난 기록
struct BodyView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State private var texts: [BodyMetric: String] = [:]
    @State private var height = ""
    @State private var date = Date()
    @State private var error: String?
    @State private var metric = BodyMetric.weight

    var body: some View {
        Page {
            SheetTitle("체중 · 인바디") { dismiss() }
            form
            chart
            interval
            LazyVStack(spacing: 8) {
                ForEach(store.library.bodies.reversed(), content: row)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
    }

    private var form: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                field("키", "cm", placeholder: store.library.height, text: $height)
                ForEach(BodyMetric.inputs, id: \.self) { metric in
                    field(metric.rawValue, metric.unit, placeholder: store.library.latest(metric)?.value,
                          text: Binding(get: { texts[metric] ?? "" }, set: { texts[metric] = $0 }))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("BMI (자동 계산)").font(.caption).foregroundStyle(Color.muted)
                    Text(index.map(formatKg) ?? "-").font(.title3.weight(.black)).frame(minHeight: 48)
                        .padding(.horizontal, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            DatePicker("날짜", selection: $date, in: ...Date(), displayedComponents: .date)
                .environment(\.locale, Locale(identifier: "ko_KR"))
            Button("저장", action: save).buttonStyle(FilledButton.primary)
            if let error { Text(error).font(.footnote).foregroundStyle(Color.dangerText) }
            Text("키나 체중만 적어도 됩니다. 같은 날에 다시 저장하면 바뀝니다.").font(.caption).foregroundStyle(Color.muted)
        }
        .card()
    }

    /// 적고 있는 값으로, 비어 있으면 저장된 값으로 구한 BMI
    private var index: Double? {
        guard let height = parseBodyNumber(height, in: heightRange) ?? store.library.height,
              let kg = BodyMetric.weight.parse(texts[.weight] ?? "") ?? store.library.latest(.weight)?.value else { return nil }
        return bodyMassIndex(kg: kg, height: height)
    }

    private func field(_ title: String, _ unit: String, placeholder: Double?, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            HStack(spacing: 6) {
                TextField(placeholder.map(formatKg) ?? "-", text: text)
                    .keyboardType(.decimalPad)
                    .font(.title3.weight(.black))
                    .frame(minHeight: 48)
                    .accessibilityLabel(title)
                Text(unit).font(.footnote).foregroundStyle(Color.muted)
            }
            .padding(.horizontal, 12)
            .background(Color.page, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var chart: some View {
        let points = store.library.bodies.compactMap { record in metric.value(in: record).map { (date: record.date, value: $0) } }
        let latest = store.library.latest(metric)
        return VStack(alignment: .leading, spacing: 10) {
            Chips(values: BodyMetric.allCases, selection: $metric) { $0.rawValue }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(latest.map { formatKg($0.value) + metric.unit } ?? "기록 없음").font(.title2.weight(.black))
                if let change = latest?.change {
                    Text("지난번보다 \(changeText(change))").font(.footnote).foregroundStyle(Color.accentText)
                }
            }
            if points.count > 1 {
                Chart(points, id: \.date) {
                    LineMark(x: .value("날짜", $0.date), y: .value(metric.rawValue, $0.value)).foregroundStyle(Color.accentText)
                    PointMark(x: .value("날짜", $0.date), y: .value(metric.rawValue, $0.value)).foregroundStyle(Color.accentText)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .dateAxis()
                .frame(height: 160)
            } else {
                Text("두 번 이상 기록하면 변화 그래프가 나옵니다.").font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .card()
    }

    private var interval: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("인바디 측정 알림").font(.subheadline)
                Spacer()
                Picker("인바디 측정 알림", selection: Binding(
                    get: { store.library.bodyInterval },
                    set: { days in
                        store.updateLibrary { $0.bodyInterval = days }
                        if days > 0 { Task { await store.askForNotifications() } }
                    }
                )) {
                    ForEach([0, 7, 14, 28], id: \.self) { Text($0 == 0 ? "안 함" : "\($0 / 7)주마다").tag($0) }
                }
            }
            BodyCheckNotice(library: store.library)
        }
        .card(padding: 12)
    }

    private func row(_ record: BodyRecord) -> some View {
        let details = [BodyMetric.muscle, .fatPercent, .fatMass, .visceralFat].compactMap { metric in
            metric.value(in: record).map { "\(metric.rawValue) \(formatKg($0))\(metric == .visceralFat ? "" : metric.unit)" }
        }
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(korean(record.date, "yyyy년 M월 d일")).font(.subheadline)
                    Spacer()
                    Text("\(formatKg(record.kg))kg").font(.callout.weight(.bold))
                }
                if !details.isEmpty {
                    Text(details.joined(separator: " · ")).font(.caption).foregroundStyle(Color.muted)
                }
            }
            Button("삭제") { store.updateLibrary { $0.removeBody(record) } }
                .font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText)
                .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                .accessibilityLabel("\(korean(record.date, "M월 d일")) 기록 삭제")
        }
        .card(padding: 10)
    }

    private func save() {
        let typedHeight = height.trimmingCharacters(in: .whitespaces)
        let newHeight = parseBodyNumber(typedHeight, in: heightRange)
        if !typedHeight.isEmpty, newHeight == nil {
            error = "키는 100에서 230 사이의 숫자(cm)로 입력하세요."
            return
        }
        var values: [BodyMetric: Double] = [:]
        for metric in BodyMetric.inputs {
            let text = (texts[metric] ?? "").trimmingCharacters(in: .whitespaces)
            if text.isEmpty { continue }
            guard let value = metric.parse(text) else {
                let range = metric.range
                error = "\(metric.rawValue)은 \(formatKg(range.lowerBound))에서 \(formatKg(range.upperBound)) 사이의 숫자로 입력하세요."
                return
            }
            values[metric] = value
        }
        // 키만 적었으면 키만 저장한다.
        if values.isEmpty, let newHeight {
            store.updateLibrary { $0.height = newHeight }
            clear()
            return
        }
        guard let kg = values[.weight] else {
            error = "체중을 입력하세요."
            return
        }
        if let muscle = values[.muscle], muscle >= kg {
            error = "골격근량이 체중보다 큽니다. 숫자를 확인해 주세요."
            return
        }
        let record = BodyRecord(date: date, kg: kg, muscle: values[.muscle], fatPercent: values[.fatPercent],
                                visceralFat: values[.visceralFat])
        store.updateLibrary {
            $0.setBody(record)
            if let newHeight { $0.height = newHeight }
        }
        if record.isMeasured, store.library.bodyInterval > 0 { Task { await store.askForNotifications() } }
        clear()
    }

    private func clear() {
        texts = [:]
        height = ""
        error = nil
        hideKeyboard()
    }
}
