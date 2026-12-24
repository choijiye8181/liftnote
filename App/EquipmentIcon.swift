import SwiftUI
import WorkoutCore

/// 직접 만든 종목에 붙이는 기구 아이콘(Tools/icons.py로 가져온다)
enum EquipmentIcon {
    static let standard = "dumbbell"

    static let all: [(key: String, name: String)] = [
        ("dumbbell", "덤벨"), ("barbell", "바벨"), ("ez-bar", "봉"), ("plate", "원판"), ("weight-stack", "중량 머신"),
        ("bench-press", "벤치프레스"), ("bench", "벤치"), ("rack", "랙"), ("lat-pulldown", "랫풀다운"), ("cable", "케이블"),
        ("crossover", "크로스오버"), ("leg-curl", "레그 컬"), ("leg-extension", "레그 익스텐션"), ("back-extension", "백 익스텐션"), ("rings", "링"),
        ("suspension", "서스펜션"), ("band", "밴드"), ("ab-wheel", "휠"), ("roller", "폼롤러"), ("ball", "짐볼"),
        ("mat", "매트"), ("box", "박스"), ("rope", "줄넘기"), ("treadmill", "러닝머신"), ("bike", "자전거"),
    ]

    static func image(_ key: String?) -> Image {
        Image("equipment-" + (all.contains { $0.key == key } ? key! : standard))
    }
}

struct IconGrid: View {
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 5), spacing: 10) {
            ForEach(EquipmentIcon.all, id: \.key) { icon in
                let isOn = selection == icon.key
                Button { selection = icon.key } label: {
                    VStack(spacing: 4) {
                        EquipmentIcon.image(icon.key).resizable().scaledToFit().frame(width: 32, height: 32)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(isOn ? Color.white : Color.ink)
                            .background(isOn ? Color.accentBlue : Color.card, in: RoundedRectangle(cornerRadius: 12))
                        Text(icon.name).font(.caption2).foregroundStyle(isOn ? Color.accentText : Color.muted)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(icon.name) 아이콘")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// 전에 만들어 둔 내 운동의 아이콘 바꾸기
struct IconPicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    let name: String

    var body: some View {
        Page {
            SheetTitle("\(name) 아이콘") { dismiss() }
            IconGrid(selection: Binding(
                get: { store.library.icon(for: name) ?? EquipmentIcon.standard },
                set: { icon in store.updateLibrary { $0.setIcon(icon, for: name) } }
            ))
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .presentationDragIndicator(.visible)
    }
}
