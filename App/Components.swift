import Charts
import SwiftUI
import WorkoutCore

/// 탭 화면의 공통 틀
struct Page<Content: View>: View {
    @Environment(\.barHeight) private var barHeight
    /// 아래에 메뉴나 휴식 바가 떠 있는 화면인지. 위로 올라온 창에는 없다.
    var hasBar = false
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .padding(.bottom, hasBar ? barHeight : 0)
        }
        // 내리면 글자가 폰의 시계와 겹치지 않게 맨 위를 바탕색으로 가린다.
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(Color.page) }
    }
}

/// 아래에서 올라오는 화면의 제목과 닫기 버튼
struct SheetTitle: View {
    let title: String
    let close: () -> Void

    init(_ title: String, close: @escaping () -> Void) {
        self.title = title
        self.close = close
    }

    var body: some View {
        HStack {
            Text(title).font(.title2.weight(.black))
            Spacer()
            Button("닫기", action: close).font(.callout.weight(.bold)).frame(minWidth: 44, minHeight: 44)
        }
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
    }

    /// 화면을 어둡게 하고 가운데에 띄우는 창
    func popup() -> some View {
        self.padding(20)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .glass(RoundedRectangle(cornerRadius: 28))
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.4).ignoresSafeArea())
            .foregroundStyle(Color.ink)
            .accessibilityAddTraits(.isModal)
    }
}

/// 가로를 채우는 버튼 모양
struct FilledButton: ButtonStyle {
    var background = Color.accentFill
    var foreground = Color.onAccent
    var height: CGFloat = 52
    var font = Font.callout

    static var primary: FilledButton { FilledButton() }
    static let secondary = FilledButton(background: .control, foreground: .ink, height: 48)
    static let stop = FilledButton(background: .control, foreground: .ink, height: 56)
    static let danger = FilledButton(background: .danger, foreground: .white)
    static let removal = FilledButton(background: .control, foreground: .dangerText, height: 44)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font.weight(.bold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(background, in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// 화면을 두세 개로 나누는 단추
struct Segments<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                Button { selection = value } label: {
                    Text(title(value)).font(.subheadline.weight(.bold))
                        .foregroundStyle(selection == value ? Color.ink : Color.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selection == value ? Color.card : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
        .padding(2)
        .background(Color.control, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// 설명 두 줄과 오른쪽 화살표가 있는 카드
struct LinkCard: View {
    let title: String
    let value: String
    var titleFirst = true

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                if titleFirst { Text(title).font(.caption).foregroundStyle(Color.muted) }
                Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                if !titleFirst { Text(title).font(.caption).foregroundStyle(Color.muted) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
        }
        .card(padding: 14)
    }
}

/// 여러 개 중 하나를 고르는 칩
struct Chips<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { value in
                    Button { selection = value } label: {
                        Text(title(value))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(selection == value ? Color.page : Color.ink)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(selection == value ? Color.ink : .clear, in: Capsule())
                            .overlay { Capsule().strokeBorder(selection == value ? .clear : Color.muted.opacity(0.5), lineWidth: 1.5) }
                            .contentShape(Capsule())
                    }
                    .accessibilityAddTraits(selection == value ? .isSelected : [])
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// 부위와 찾는 말로 줄이는 목록. 부위나 찾는 말을 바꾸면 내려 둔 목록을 맨 위로 올려, 첫 운동부터 보이게 한다.
struct FilteredList<Content: View>: View {
    let filter: BodyPart?
    let query: String
    @ViewBuilder let content: Content
    @State private var place = ScrollPosition(edge: .top)
    @State private var turns = 0

    var body: some View {
        let shown = [filter?.rawValue, query]
        // 어느 방법이 다시 맨 위까지 올라가는지 견주는 동안만 네 가지를 둔다.
        switch UserDefaults.standard.string(forKey: "listReset") {
        case "none": ScrollView { content }
        case "position": ScrollView { content }.scrollPosition($place).onChange(of: shown) { place.scrollTo(edge: .top) }
        case "id": ScrollView { content }.id(turns).onChange(of: shown) { turns += 1 }
        default:
            ScrollViewReader { proxy in
                ScrollView { content.id("top") }.onChange(of: shown) { proxy.scrollTo("top", anchor: .top) }
            }
        }
    }
}

/// 휴식 남은 시간. 0에서 멈춘다.
struct RestCountdown: View {
    let workout: Workout

    var body: some View {
        if let end = workout.restEndsAt {
            // 팝업과 바가 늘 같은 숫자를 보이도록 끝나는 때에 맞춰 1초마다 바꾼다.
            TimelineView(.periodic(from: end.addingTimeInterval(-7200), by: 1)) { context in
                Text(formatClock(max(0, Int((end.timeIntervalSince(context.date) - 0.05).rounded(.up))))).monospacedDigit()
            }
        } else {
            Text("0:00").monospacedDigit()
        }
    }
}

extension View {
    /// 날짜 그래프의 가로축. 양 끝을 띄워 첫 날짜와 마지막 날짜가 잘리지 않게 한다.
    func dateAxis() -> some View {
        chartXScale(range: .plotDimension(startPadding: 16, endPadding: 32))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                }
            }
    }
}

extension Array where Element == WorkoutSet {
    var summary: String { map(\.shortText).joined(separator: ", ") }
}

/// "오늘", "어제", "3일 전"
func daysAgo(_ days: Int) -> String {
    days == 0 ? "오늘" : days == 1 ? "어제" : "\(days)일 전"
}

func daysAgo(_ date: Date) -> String {
    let calendar = Calendar.current
    return daysAgo(calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: Date())).day ?? 0)
}

@MainActor func korean(_ date: Date, _ format: String) -> String {
    if let formatter = formatters[format] { return formatter.string(from: date) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ko_KR")
    formatter.timeZone = .autoupdatingCurrent
    formatter.dateFormat = format
    formatters[format] = formatter
    return formatter.string(from: date)
}

/// 만드는 데 시간이 걸려 형식마다 하나씩 두고 다시 쓴다.
@MainActor private var formatters: [String: DateFormatter] = [:]

/// 다른 화면을 열거나 닫기 전에 키보드를 먼저 내린다.
@MainActor func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
