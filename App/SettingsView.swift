import SwiftUI
import WorkoutCore

struct SettingsView: View {
    @EnvironmentObject private var store: WorkoutStore
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("lastBackup") private var lastBackup = ""
    @State private var isBackupOpen = UserDefaults.standard.string(forKey: "demo") == "backup"

    var body: some View {
        Page {
            Text("설정").font(.title.weight(.black))
            Button { isBackupOpen = true } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("백업 · 복원").font(.headline)
                        Text("마지막 백업: \(lastBackup.isEmpty ? "없음" : lastBackup)").font(.footnote).foregroundStyle(Color.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
                }
                .card()
            }
            .buttonStyle(.plain)
            HStack {
                Text("화면 모드").font(.subheadline)
                Spacer()
                Picker("화면 모드", selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue) }
                }
            }
            .card(padding: 10)
            HStack {
                Text("종료 깜빡함 알림").font(.subheadline)
                Spacer()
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
            .card(padding: 10)
            Text("마지막 세트 후 이 시간이 지나도록 운동을 종료하지 않으면 알려줍니다.").font(.caption).foregroundStyle(Color.muted)
        }
        .sheet(isPresented: $isBackupOpen) { BackupView() }
    }
}
