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
            if let change = latest?.change { Text(changeText(change)).font(.caption).foregroundStyle(Color.link) }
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
                HStack {
                    Text("다음 인바디 \(korean(day, "M월 d일"))")
                    Spacer()
                    Text("\(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: day).day ?? 0)일 남음").fontWeight(.bold)
                }
                .font(.footnote).foregroundStyle(Color.muted)
            }
        }
    }
}

private func changeText(_ change: Double) -> String {
    change == 0 ? "변화 없음" : (change > 0 ? "+" : "−") + formatKg(abs(change))
}

/// 인바디를 다시 잴 간격. 분석과 설정에서 함께 쓴다.
struct BodyIntervalPicker: View {
    @EnvironmentObject private var store: WorkoutStore

    var body: some View {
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
}

/// 분석의 ‘몸’: 항목별 변화 그래프, 몸 구성, 다음 측정일과 지난 기록
struct BodyStats: View {
    private enum Span: String, CaseIterable {
        case month = "1개월", quarter = "3개월", all = "전체"

        var days: Int? {
            switch self {
            case .month: 30
            case .quarter: 91
            case .all: nil
            }
        }
    }

    @EnvironmentObject private var store: WorkoutStore
    let record: () -> Void
    @State private var metric = BodyMetric.weight
    @State private var span = Span.quarter
    @State private var isHistoryOpen = false

    var body: some View {
        if store.library.bodies.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("체중, 골격근량, 체지방률을 기록하면 변화가 그래프로 나와요.").font(.subheadline).foregroundStyle(Color.muted)
                Button("첫 기록하기", action: record).buttonStyle(FilledButton.primary)
            }
            .card()
        } else {
            HStack(spacing: 8) {
                ForEach([BodyMetric.weight, .muscle, .fatPercent], id: \.self, content: tile)
            }
            chart
            composition
            Button { isHistoryOpen = true } label: {
                LinkCard(title: "지난 기록 \(store.library.bodies.count)개 · 측정 알림",
                         value: store.library.bodyCheckDay().map { "다음 인바디 \(korean($0, "M월 d일"))" } ?? "지난 기록 보기", titleFirst: false)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $isHistoryOpen) { BodyHistory() }
        }
    }

    private func tile(_ metric: BodyMetric) -> some View {
        let latest = store.library.latest(metric)
        let isOn = metric == self.metric
        return Button { self.metric = metric } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(metric.rawValue).font(.caption)
                Text(latest.map { formatKg($0.value) + metric.unit } ?? "-").font(.title3.weight(.black))
                Text(latest?.change.map(changeText) ?? " ").font(.caption.weight(.bold))
                    .foregroundStyle(isOn ? Color.white : Color.link)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(isOn ? Color.white : Color.ink)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isOn ? Color.selected : Color.card, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var chart: some View {
        let start = span.days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) } ?? .distantPast
        let points = store.library.bodies.compactMap { record in metric.value(in: record).map { (date: record.date, value: $0) } }
            .filter { $0.date >= start }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                Menu {
                    Picker("항목", selection: $metric) { ForEach(BodyMetric.allCases, id: \.self) { Text($0.rawValue) } }
                } label: {
                    HStack(spacing: 4) {
                        Text("\(metric.rawValue) 변화").font(.headline)
                        Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Color.muted)
                    }
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("\(metric.rawValue) 변화, 다른 항목 고르기")
                Spacer(minLength: 4)
                ForEach(Span.allCases, id: \.self) { value in
                    Button { span = value } label: {
                        Text(value.rawValue).font(.footnote.weight(.bold))
                            .foregroundStyle(span == value ? Color.accentText : Color.muted)
                            .padding(.horizontal, 9).frame(minHeight: 34)
                            .background(span == value ? Color.soft : .clear, in: RoundedRectangle(cornerRadius: 10))
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(span == value ? .isSelected : [])
                }
            }
            if points.count > 1, let first = points.first, let last = points.last {
                Chart(points, id: \.date) {
                    LineMark(x: .value("날짜", $0.date), y: .value(metric.rawValue, $0.value)).foregroundStyle(Color.link)
                    PointMark(x: .value("날짜", $0.date), y: .value(metric.rawValue, $0.value)).foregroundStyle(Color.link)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .dateAxis()
                .frame(height: 150)
                Text(changeSentence(from: first.date, by: ((last.value - first.value) * 10).rounded() / 10))
                    .font(.footnote.weight(.bold)).foregroundStyle(Color.link)
            } else {
                Text(span == .all ? "두 번 이상 기록하면 변화 그래프가 나옵니다." : "이 기간에는 기록이 두 번 이상 없어요. 전체를 눌러 보세요.")
                    .font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .card()
    }

    private func changeSentence(from date: Date, by change: Double) -> String {
        let since = korean(date, "M월 d일")
        return change == 0 ? "\(since)과 같아요" : "\(since)보다 \(formatKg(abs(change)))\(metric.unit) \(change > 0 ? "늘었어요" : "줄었어요")"
    }

    @ViewBuilder private var composition: some View {
        let library = store.library
        let index = library.height.flatMap { height in library.latest(.weight).map { bodyMassIndex(kg: $0.value, height: height) } }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("몸 구성").font(.headline)
                Spacer()
                if let index, let height = library.height {
                    Text("BMI \(formatKg(index)) · 키 \(formatKg(height))cm").font(.footnote).foregroundStyle(Color.muted)
                }
            }
            if let parts = library.composition {
                let items = [("골격근", parts.muscle, Color.bar), ("체지방", parts.fat, Color.fat), ("그 외", parts.rest, Color.muted.opacity(0.45))]
                let total = parts.muscle + parts.fat + parts.rest
                GeometryReader { space in
                    HStack(spacing: 3) {
                        ForEach(items, id: \.0) { _, kg, color in color.frame(width: max(0, (space.size.width - 6) * kg / total)) }
                    }
                }
                .frame(height: 18)
                .clipShape(Capsule())
                .accessibilityHidden(true)
                // 좁은 화면에서는 무게를 이름 아래에 적는다.
                ViewThatFits(in: .horizontal) {
                    legend(items, AnyLayout(HStackLayout(spacing: 5)))
                    legend(items, AnyLayout(VStackLayout(alignment: .leading, spacing: 2)))
                }
                .font(.caption).lineLimit(1)
            } else {
                Text("골격근량과 체지방률을 함께 적으면 나와요.").font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .card()
    }

    private func legend(_ items: [(String, Double, Color)], _ layout: AnyLayout) -> some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { name, kg, color in
                if name != items.first?.0 { Spacer(minLength: 8) }
                layout {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 11, height: 11)
                        Text(name).foregroundStyle(Color.muted)
                    }
                    Text("\(formatKg(kg))kg").fontWeight(.bold)
                }
            }
        }
    }
}

/// 측정 주기와 지난 기록
private struct BodyHistory: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State private var deleting: BodyRecord?

    var body: some View {
        Page {
            SheetTitle("지난 기록") { dismiss() }
            HStack {
                Text("인바디 측정 알림").font(.subheadline)
                Spacer()
                BodyIntervalPicker()
            }
            .card(padding: 10)
            LazyVStack(spacing: 8) {
                ForEach(store.library.bodies.reversed(), content: row)
            }
        }
        .alert("이 기록을 삭제할까요?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { record in
            Button("삭제", role: .destructive) { store.updateLibrary { $0.removeBody(record) } }
            Button("취소", role: .cancel) {}
        } message: { Text("\(korean($0.date, "M월 d일")) \(formatKg($0.kg))kg 기록은 되돌릴 수 없습니다.") }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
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
            Button("삭제") { deleting = record }
                .font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText)
                .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                .accessibilityLabel("\(korean(record.date, "M월 d일")) 기록 삭제")
        }
        .card(padding: 10)
    }
}

/// 체중과 인바디 결과 적기. 키보드가 올라와도 저장 버튼이 보이도록 입력칸 바로 아래에 둔다.
struct BodyForm: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @State private var texts: [BodyMetric: String] = [:]
    @State private var date = Date()
    @State private var error: String?
    @State private var height = ""
    @State private var isEditingHeight = false

    var body: some View {
        Page {
            SheetTitle("인바디 기록") { dismiss() }
            DatePicker(selection: $date, in: ...Date(), displayedComponents: .date) {
                Label("날짜", systemImage: "calendar").font(.callout.weight(.bold))
            }
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .card(padding: 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(BodyMetric.inputs, id: \.self, content: field)
            }
            Button("저장", action: save).buttonStyle(FilledButton(height: 54))
            if let error { Text(error).font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText) }
            computed
            Text("체중만 적어도 저장돼요. 같은 날에 다시 저장하면 새 값으로 바뀌어요. 체지방량과 BMI는 자동으로 계산해요.")
                .font(.caption).foregroundStyle(Color.muted)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
        .alert("키", isPresented: $isEditingHeight) {
            TextField("예: 175", text: $height).keyboardType(.decimalPad)
            Button("저장", action: saveHeight)
            Button("취소", role: .cancel) {}
        } message: { Text("cm로 적어 주세요.") }
    }

    private func field(_ metric: BodyMetric) -> some View {
        let last = store.library.latest(metric)?.value
        return VStack(alignment: .leading, spacing: 5) {
            Text(metric.rawValue).font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
            HStack(spacing: 6) {
                TextField("-", text: Binding(get: { texts[metric] ?? "" }, set: { texts[metric] = $0 }))
                    .keyboardType(.decimalPad)
                    .font(.title3.weight(.black))
                    .frame(minHeight: 54)
                    .accessibilityLabel(metric.rawValue)
                Text(metric.unit).font(.footnote).foregroundStyle(Color.muted)
            }
            .padding(.horizontal, 14)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 14))
            Text(last.map { "지난번 \(formatKg($0))\(metric.unit)" } ?? "처음 기록").font(.caption).foregroundStyle(Color.muted)
        }
    }

    /// 적고 있는 값으로, 비어 있으면 지난 값으로 구한다.
    private var computed: some View {
        func value(_ metric: BodyMetric) -> Double? { metric.parse(texts[metric] ?? "") ?? store.library.latest(metric)?.value }
        let kg = value(.weight)
        let fat = kg.flatMap { kg in value(.fatPercent).flatMap { BodyMetric.fatMass.value(in: BodyRecord(date: date, kg: kg, fatPercent: $0)) } }
        let index = kg.flatMap { kg in store.library.height.map { bodyMassIndex(kg: kg, height: $0) } }
        return HStack(alignment: .top, spacing: 10) {
            result("체지방량", fat.map { formatKg($0) + "kg" })
            result("BMI", index.map(formatKg))
            Button {
                height = store.library.height.map(formatKg) ?? ""
                isEditingHeight = true
            } label: {
                result("키", store.library.height.map { formatKg($0) + "cm" } ?? "입력", color: .link)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("키 바꾸기")
        }
        .padding(14)
        .background(Color.soft, in: RoundedRectangle(cornerRadius: 16))
    }

    private func result(_ title: String, _ value: String?, color: Color = .ink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            Text(value ?? "-").font(.title3.weight(.black)).foregroundStyle(color)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func saveHeight() {
        guard let value = parseBodyNumber(height, in: heightRange) else {
            error = "키는 100에서 230 사이의 숫자(cm)로 입력하세요."
            return
        }
        error = nil
        store.updateLibrary { $0.height = value }
    }

    private func save() {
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
        store.updateLibrary { $0.setBody(record) }
        if record.isMeasured, store.library.bodyInterval > 0 { Task { await store.askForNotifications() } }
        hideKeyboard()
        dismiss()
    }
}
