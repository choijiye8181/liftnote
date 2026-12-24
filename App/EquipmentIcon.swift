import SwiftUI
import WorkoutCore

/// 직접 만든 종목에 붙이는 기구 그림(RepDB). 파일은 빌드할 때 Tools/equipment.sh가 받아 온다.
enum EquipmentIcon {
    static let standard = "dumbbell"

    static let groups: [(title: String, icons: [(key: String, name: String)])] = [
        ("프리웨이트", [
            ("dumbbell", "덤벨"),
            ("barbell", "바벨"),
            ("ez-bar", "EZ바"),
            ("trap-bar", "트랩바"),
            ("kettlebell", "케틀벨"),
            ("plates", "원판"),
            ("flat-bench", "벤치"),
            ("cable", "케이블"),
            ("smith-machine", "스미스 머신"),
            ("pull-up-bar", "철봉"),
            ("dip-station", "평행봉"),
            ("wrist-roller", "손목 롤러"),
        ]),
        ("가슴 · 어깨 · 팔 머신", [
            ("chest-press-machine", "체스트 프레스"),
            ("chest-fly-machine", "체스트 플라이"),
            ("pec-deck", "펙덱"),
            ("shoulder-press-machine", "숄더 프레스"),
            ("plate-loaded-lateral-raise-machine", "레터럴 레이즈"),
            ("reverse-fly-machine", "리버스 플라이"),
            ("bicep-curl-machine", "암 컬"),
            ("preacher-curl-machine", "프리처 컬"),
            ("tricep-extension-machine", "트라이셉스"),
            ("dip-machine", "딥 머신"),
            ("plate-loaded-dip-machine", "원판 딥 머신"),
        ]),
        ("등 · 복근 머신", [
            ("lat-pulldown-machine", "랫풀다운"),
            ("seated-row-machine", "시티드 로우"),
            ("assisted-pullup-machine", "어시스트 풀업"),
            ("shrug-machine", "슈러그"),
            ("back-extension-machine", "백 익스텐션"),
            ("glute-ham-developer", "GHD"),
            ("ab-crunch-machine", "복근 크런치"),
            ("ab-wheel", "휠"),
        ]),
        ("하체 머신", [
            ("leg-press", "레그프레스"),
            ("hack-squat", "핵 스쿼트"),
            ("leg-extension", "레그 익스텐션"),
            ("leg-curl", "레그 컬"),
            ("hip-thrust-machine", "힙 쓰러스트"),
            ("hip-abduction-machine", "힙 어브덕션"),
            ("hip-adduction-machine", "힙 어덕션"),
            ("standing-calf-raise-machine", "스탠딩 카프"),
            ("seated-calf-raise-machine", "시티드 카프"),
            ("donkey-calf-raise-machine", "덩키 카프"),
        ]),
        ("유산소", [
            ("treadmill", "러닝머신"),
            ("stationary-bike", "실내 자전거"),
            ("air-bike", "에어바이크"),
            ("bicycle", "자전거"),
            ("elliptical", "일립티컬"),
            ("rower", "로잉머신"),
            ("stair-climber", "천국의 계단"),
            ("ski-erg", "스키 에르그"),
            ("jump-rope", "줄넘기"),
        ]),
        ("소도구", [
            ("resistance-band", "저항 밴드"),
            ("loop-band", "루프 밴드"),
            ("suspension-trainer", "서스펜션"),
            ("rings", "링"),
            ("stability-ball", "짐볼"),
            ("bosu-ball", "보수볼"),
            ("medicine-ball", "메디신볼"),
            ("slam-ball", "슬램볼"),
            ("wall-ball", "월볼"),
            ("plyo-box", "점프 박스"),
            ("battle-rope", "배틀 로프"),
            ("climbing-rope", "클라이밍 로프"),
            ("sandbag", "샌드백"),
            ("sled", "썰매"),
        ]),
    ]

    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ key: String?) -> Image {
        if let image = picture(key ?? standard) ?? picture(standard) { return Image(uiImage: image) }
        return Image(systemName: "dumbbell.fill")
    }

    private static func picture(_ key: String) -> UIImage? {
        if let image = cache.object(forKey: key as NSString) { return image }
        guard let url = Bundle.main.url(forResource: "equipment-" + key, withExtension: "webp"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

/// 그림이 검은색이라 어두운 화면에서도 밝은 칸 위에 놓는다.
struct EquipmentTile: View {
    let key: String?
    let size: CGFloat
    var shrinks = false

    var body: some View {
        EquipmentIcon.image(key).resizable().scaledToFit()
            .padding(size * 0.08)
            .modifier(SquareFrame(size: size, shrinks: shrinks))
            .background(Color(white: 0.9))
    }
}

struct IconGrid: View {
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(EquipmentIcon.groups, id: \.title) { group in
                Text(group.title).font(.subheadline.weight(.bold)).foregroundStyle(Color.muted).padding(.top, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4), spacing: 10) {
                    ForEach(group.icons, id: \.key) { cell($0.key, $0.name) }
                }
            }
        }
    }

    private func cell(_ key: String, _ name: String) -> some View {
        let isOn = selection == key
        return Button { selection = key } label: {
            VStack(spacing: 4) {
                EquipmentTile(key: key, size: 72, shrinks: true)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(isOn ? Color.accentText : .clear, lineWidth: 3) }
                Text(name).font(.caption.weight(isOn ? .bold : .regular)).foregroundStyle(isOn ? Color.accentText : Color.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) 아이콘")
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
