import SwiftUI
import WorkoutCore

struct SettingsView: View {
    @EnvironmentObject private var store: WorkoutStore
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage(DarkAccent.key) private var accent = DarkAccent.blue
    @AppStorage("lastBackup") private var lastBackup = ""
    @AppStorage("bigWorkout") private var isBig = false
    @AppStorage(WorkoutMotion.key) private var moves = true
    @AppStorage(BeepPlayer.volumeKey) private var volume = 50
    @State private var isBackupOpen = UserDefaults.standard.string(forKey: "demo") == "backup"

    var body: some View {
        Page(hasBar: true) {
            Text("설정").font(.title.weight(.black))
            section("운동 화면") {
                VStack(spacing: 12) {
                    Toggle(isOn: $isBig) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("운동 중 크게 보기").font(.callout.weight(.bold))
                            Text("한 세트씩 큰 숫자와 큰 버튼으로 보여줘요").font(.caption).foregroundStyle(Color.muted)
                        }
                    }
                    .tint(Color.accentFill)
                    HStack(spacing: 12) {
                        preview("목록", isOn: !isBig, heights: [10, 10, 10, 10, 10]) { isBig = false }
                        preview("크게", isOn: isBig, heights: [28, 22, 20]) { isBig = true }
                    }
                    Color.control.frame(height: 1)
                    Toggle(isOn: $moves) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("움직임 효과").font(.callout.weight(.bold))
                            Text("휴식 팝업, 운동 화면, 아래 메뉴가 부드럽게 커지고 줄어들어요").font(.caption).foregroundStyle(Color.muted)
                        }
                    }
                    .tint(Color.accentFill)
                }
                .padding(.vertical, 12)
            }
            section("소리") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("휴식음 크기").font(.callout.weight(.bold))
                        Spacer()
                        Text(volume == 0 ? "끔" : "\(volume)%").font(.callout.weight(.bold).monospacedDigit())
                    }
                    Text("10초 전, 3·2·1초 전, 끝날 때 나는 소리").font(.caption).foregroundStyle(Color.muted)
                    HStack(spacing: 10) {
                        Image(systemName: "speaker.fill")
                        VolumeSlider(volume: $volume)
                        Image(systemName: "speaker.wave.3.fill")
                    }
                    .foregroundStyle(Color.muted)
                    Button("들어보기") { store.previewBeeps() }.buttonStyle(FilledButton.secondary).disabled(volume == 0).opacity(volume == 0 ? 0.4 : 1)
                }
                .padding(.vertical, 12)
            }
            section("알림") {
                setting("인바디 측정", detail: store.library.bodyCheckDay().map { "다음 \(korean($0, "M월 d일"))" }) { BodyIntervalPicker() }
                Color.control.frame(height: 1)
                setting("종료 깜빡함", detail: "마지막 세트 뒤 알려줘요") {
                    Picker("종료 깜빡함 알림", selection: Binding(
                        get: { store.library.reminderMinutes },
                        set: { minutes in
                            store.updateLibrary { $0.reminderMinutes = minutes }
                            store.resume()
                        }
                    )) {
                        ForEach([30, 45, 60], id: \.self) { Text("\($0)분").tag($0) }
                    }
                }
            }
            section("일반") {
                setting("화면 모드", detail: nil) {
                    Picker("화면 모드", selection: $appearance) {
                        ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue) }
                    }
                }
                Color.control.frame(height: 1)
                setting("다크 모드 강조색", detail: "어두운 화면에서만 바뀌어요") {
                    Picker("다크 모드 강조색", selection: $accent) {
                        ForEach(DarkAccent.allCases, id: \.self) { Text($0.name) }
                    }
                }
                Color.control.frame(height: 1)
                Button { isBackupOpen = true } label: {
                    setting("백업 · 복원", detail: "마지막 백업 \(lastBackup.isEmpty ? "없음" : lastBackup)") {
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
                            .padding(.trailing, 6)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Color.control.frame(height: 1)
                AutoBackupToggle()
            }
            // RepDB 그림을 무료로 쓰는 조건이라 지우면 안 된다.
            VStack(alignment: .leading, spacing: 4) {
                Link("기구 그림: Exercise data by RepDB (repdb.co)", destination: URL(string: "https://repdb.co")!)
                Text("동작 그림: Open Exercise Illustrations (CC0)")
            }
            .font(.system(size: 8)).tint(Color.muted).foregroundStyle(Color.muted).padding(.leading, 4).padding(.bottom, 8)
        }
        .sheet(isPresented: $isBackupOpen) { BackupView() }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.footnote.weight(.bold)).foregroundStyle(Color.muted).padding(.leading, 4)
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 14)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private func setting(_ title: String, detail: String?, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.bold))
                if let detail { Text(detail).font(.caption).foregroundStyle(Color.muted) }
            }
            Spacer()
            control()
        }
        .frame(minHeight: 60)
    }

    /// 두 화면이 어떻게 다른지 보여주는 작은 그림
    private func preview(_ title: String, isOn: Bool, heights: [CGFloat], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                VStack(spacing: 5) {
                    ForEach(heights.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(index == heights.count - 1 ? Color.accentFill : Color.muted.opacity(0.35))
                            .frame(height: heights[index])
                    }
                }
                .padding(8)
                .frame(width: 76, height: 92)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 10))
                Text(title).font(.footnote.weight(.bold)).foregroundStyle(isOn ? Color.accentText : Color.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isOn ? Color.soft : Color.page, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(isOn ? Color.accentText : .clear, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("운동 화면 \(title)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 휴식음 크기 막대. 원래 막대는 옆으로 끌면 메뉴가 넘어가기도 해서, 손길은 메뉴보다 먼저 받는 동작으로 직접 다룬다.
/// 막대 어디를 잡고 끌어도 움직인다.
private struct VolumeSlider: View {
    @Binding var volume: Int
    @State private var width: CGFloat = 1
    /// 끌기 시작한 때의 크기
    @State private var start: Int?

    var body: some View {
        Slider(value: Binding(get: { Double(volume) }, set: { volume = Int($0.rounded()) }), in: 0...100, step: 10)
            .tint(Color.accentFill)
            .allowsHitTesting(false)
            .frame(minHeight: 44)
            .accessibilityLabel("휴식음 크기")
            .accessibilityValue(volume == 0 ? "끔" : "\(volume)퍼센트")
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
            .overlay {
                Color.clear.contentShape(Rectangle())
                    .gesture(HorizontalPan(isOpen: true) { state, x in
                        switch state {
                        case .began, .changed:
                            let from = start ?? volume
                            if start == nil { start = from }
                            // 손잡이 너비만큼은 움직이지 못한다.
                            let moved = Double(from) + x / max(1, width - 30) * 100
                            volume = min(100, max(0, Int((moved / 10).rounded()) * 10))
                        default:
                            start = nil
                        }
                    })
                    .accessibilityHidden(true)
            }
            .sensoryFeedback(.selection, trigger: volume)
    }
}
