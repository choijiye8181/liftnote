import SwiftUI
import WorkoutCore

/// 움직이는 값이 `from`일 때 안 보이고 `to`일 때 다 보인다.
struct Fade: ViewModifier, Animatable {
    var value: CGFloat
    let from: CGFloat
    let to: CGFloat

    var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(min(1, max(0, (value - from) / (to - from))))
    }
}

/// 휴식 팝업. 남은 시간을 멀리서도 보이게 크게 띄우고, 가운데보다 조금 위에 뜬다.
/// 아래 바에서 올라와 뜨고, 닫으면 줄어들며 바로 내려간다. 떠 있는 동안 바는 보이지 않는다.
struct RestTimerView: View {
    @EnvironmentObject private var store: WorkoutStore
    let workout: Workout
    /// 0이면 떠 있고 1이면 바의 자리에 내려가 있다.
    @Binding var dock: CGFloat
    @State private var isSetting = false
    @State private var isShown = false
    @State private var bar = Place.bar
    @State private var size = CGSize.zero
    /// 팝업 안에서 큰 숫자가 놓인 자리
    @State private var number = CGRect.zero

    var body: some View {
        GeometryReader { screen in
            let area = screen.frame(in: .global)
            let width = area.width - 40
            card
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .coordinateSpace(.named("휴식 팝업"))
                .onGeometryChange(for: CGSize.self) { $0.size } action: {
                    size = $0
                    rise()
                }
                .frame(width: between(width, area.width - 24), height: between(size.height, bar.height), alignment: .top)
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .glass(RoundedRectangle(cornerRadius: 28))
                .modifier(Fade(value: dock, from: 1, to: 0.75))
                .offset(x: between(20, 12), y: between(max(0, (area.height - size.height) / 2 - 50), bar.minY - area.minY))
        }
        .background(Color.black.opacity(0.7 * (1 - dock)).ignoresSafeArea())
        .contentShape(Rectangle())
        .foregroundStyle(Color.ink)
        .accessibilityAddTraits(.isModal)
        .sheet(isPresented: $isSetting) {
            RestSettingView(name: resting?.name ?? Workout.freeName).presentationDetents([.height(340)])
        }
    }

    private func between(_ popup: CGFloat, _ bar: CGFloat) -> CGFloat { popup + (bar - popup) * dock }

    /// 처음 크기와 숫자의 자리를 잰 뒤 바에서 올라온다.
    private func rise() {
        guard !isShown, size != .zero, number != .zero else { return }
        isShown = true
        #if DEBUG
        // 내려가는 도중의 모습을 찍어 보려고 멈춰 둔다. 예: dock60
        if let demo = UserDefaults.standard.string(forKey: "demo"), let stop = Double(demo.replacingOccurrences(of: "dock", with: "")) {
            dock = 0
            Task {
                try? await Task.sleep(for: .seconds(2))
                bar = Place.bar
                dock = stop / 100
            }
            return
        }
        #endif
        if !WorkoutMotion.isOn || !hasBar { dock = 0 } else { withAnimation(.smooth(duration: 0.4)) { dock = 0 } }
    }

    /// 메뉴에서는 내려갈 바가 없다.
    private var hasBar: Bool { store.showsWorkout && Place.bar != .zero }

    private func close() {
        guard WorkoutMotion.isOn, hasBar else {
            store.isRestOpen = false
            return
        }
        bar = Place.bar
        withAnimation(.smooth(duration: 0.4)) { dock = 1 } completion: {
            // 내려가는 사이에 휴식이 새로 시작돼 다시 올라왔으면 닫지 않는다.
            if dock == 1 { store.isRestOpen = false }
        }
    }

    private var next: (position: Workout.Position, exercise: Exercise)? {
        workout.next.map { ($0, workout.exercises[$0.exercise]) }
    }

    private var card: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("휴식 타이머").font(.headline.weight(.black))
                    Spacer()
                    Button { isSetting = true } label: {
                        HStack(spacing: 5) {
                            // ±10초로 바뀌는 것은 남은 시간뿐이고, 여기에는 종목에 정해 둔 시간이 그대로 보인다.
                            Text(formatClock(resting?.restSeconds ?? store.library.rest(for: Workout.freeName))).monospacedDigit()
                            Image(systemName: "gearshape")
                        }
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.muted)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("휴식 시간 설정")
                    .accessibilityValue(formatClock(resting?.restSeconds ?? store.library.rest(for: Workout.freeName)))
                }
                .modifier(leaving)
                // 큰 숫자가 닿는 자리가 이 줄까지 올라와 톱니가 눌리지 않아서 숫자보다 위에 둔다.
                .zIndex(1)
                countdown
                if let start = workout.restStartedAt, let end = workout.restEndsAt, start < end {
                    ProgressView(timerInterval: start...end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .tint(Color.accentText)
                        .id(end)
                        .accessibilityHidden(true)
                        .modifier(leaving)
                }
                HStack(spacing: 8) {
                    Button("−10초") { store.adjustRest(by: -10) }
                    Button("+10초") { store.adjustRest(by: 10) }
                }
                .buttonStyle(FilledButton(background: .ink.opacity(0.13), foreground: .ink, height: 52))
                .modifier(leaving)
                if let next {
                    HStack(spacing: 12) {
                        FigureView(exercise: next.exercise.name, size: 46)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("다음 세트").font(.footnote).foregroundStyle(Color.muted)
                            Text("\(next.exercise.name) \(next.position.set + 1) / \(next.exercise.sets.count)").font(.headline)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text(next.exercise.sets[next.position.set].longText).font(.subheadline.weight(.bold)).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    .modifier(leaving)
                }
            }
            .padding(18)
            VStack(spacing: 0) {
                Color.control.frame(height: 1)
                HStack(spacing: 0) {
                    Button("휴식 종료") { store.skipRest() }
                        .buttonStyle(FilledButton(background: .clear, foreground: .dangerText, height: 58))
                        .accessibilityIdentifier("팝업 휴식 종료")
                    Color.control.frame(width: 1, height: 58)
                    Button("닫기") { close() }
                        .buttonStyle(FilledButton(background: .clear, foreground: .ink, height: 58))
                }
            }
            .modifier(leaving)
        }
    }

    /// 내려가기 시작하면 숫자만 남기고 먼저 사라진다.
    private var leaving: Fade { Fade(value: dock, from: 0.4, to: 0) }

    /// 큰 숫자. 내려가면서 바의 휴식 시간 자리와 크기로 옮겨 간다.
    private var countdown: some View {
        let scale: CGFloat = 28 / 108
        // 바 안의 숫자: 왼쪽 여백 18과 "휴식" 글자 다음, 아랫줄 가운데
        let x = 50 + number.width * scale / 2 - 8 - number.midX
        let y = bar.height - 42 - number.midY
        return RestCountdown(workout: workout)
            .font(.system(size: 108, weight: .black))
            .foregroundStyle(Color.accentText)
            .lineLimit(1).minimumScaleFactor(0.5)
            .scaleEffect(1 + (scale - 1) * dock)
            .offset(x: x * dock, y: y * dock)
            // 옮긴 거리가 섞이면 바의 숫자와 어긋나 둘로 보이므로, 옮기기 전 자리를 재도록 여기에 둔다.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("휴식 팝업")) } action: {
                number = $0
                rise()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, -10)
            .allowsHitTesting(false)
    }

    /// 지금 휴식을 정한 종목. 할 세트 없이 쉬면 nil
    private var resting: Exercise? { workout.restFor.flatMap { id in workout.exercises.first { $0.id == id } } }
}
