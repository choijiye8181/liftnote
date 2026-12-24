import SwiftUI

extension View {
    /// 내용 위에 떠 있는 바·창·버튼의 유리 바탕. 카드와 숫자 칸은 잘 읽히도록 단색으로 둔다.
    @ViewBuilder func glass(_ shape: some Shape) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(Color.card.opacity(0.55)), in: shape)
        } else {
            frosted(shape)
        }
        #else
        frosted(shape)
        #endif
    }

    private func frosted(_ shape: some Shape) -> some View {
        background(Color.card.opacity(0.55), in: shape)
            .background(.ultraThinMaterial, in: shape)
            .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }

    /// 화면 맨 아래에 바를 띄운다. 내용은 바 뒤로 비쳐 지나간다.
    func floatingBar(@ViewBuilder _ bar: () -> some View) -> some View {
        overlay {
            VStack(spacing: 8) {
                Spacer(minLength: 0)
                bar()
            }
            .padding(.bottom, 20)
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }
}

private struct BarHeight: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private struct IsCovered: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 다른 화면에 가려져 있는지. 보이지 않는 그림은 움직이지 않게 해 배터리를 아낀다.
    var isCovered: Bool {
        get { self[IsCovered.self] }
        set { self[IsCovered.self] = newValue }
    }

    /// 떠 있는 바에 가려지는 높이. 화면 끝까지 내렸을 때 마지막 줄이 바 위로 올라오게 한다.
    var barHeight: CGFloat {
        get { self[BarHeight.self] }
        set { self[BarHeight.self] = newValue }
    }
}
