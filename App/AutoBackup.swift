import SwiftUI
import WorkoutCore

/// 설정에서 켜 두면 운동을 끝내거나 기록을 고칠 때마다 구글 드라이브에 백업한다. 처음에는 꺼져 있다.
/// 실패하면 까닭을 남기고, 다음에 앱을 열 때 다시 올린다.
@MainActor
final class AutoBackup: ObservableObject {
    static let shared = AutoBackup()
    nonisolated static let key = "autoBackup"
    nonisolated static let problemKey = "autoBackupProblem"

    enum Status { case idle, running, done, failed }

    @Published private(set) var status = Status.idle
    private var task: Task<Void, Never>?
    private let drive = GoogleDrive.shared
    private let defaults = UserDefaults.standard

    private var isOn: Bool { defaults.bool(forKey: Self.key) }
    /// 마지막 백업 뒤에 바뀐 내용이 있는지
    private var isPending: Bool {
        get { defaults.bool(forKey: "autoBackupPending") }
        set { defaults.set(newValue, forKey: "autoBackupPending") }
    }
    /// 이 폰에서 지운 기록. 드라이브에만 남아 있어도 덮어써도 된다.
    private(set) var deleted: Set<UUID> {
        get { Set((defaults.stringArray(forKey: "deletedLogs") ?? []).compactMap(UUID.init(uuidString:))) }
        set { defaults.set(newValue.map(\.uuidString), forKey: "deletedLogs") }
    }

    /// 기록이 바뀔 때마다 부른다. 운동·인바디가 바뀌면 바로 올리고, 나머지는 다음에 앱을 열 때 함께 올린다.
    func libraryChanged(from old: Library, to new: Library) {
        guard old != new else { return }
        isPending = true
        guard old.logs != new.logs || old.bodyWeights != new.bodyWeights else { return }
        let removed = Set(old.logs.map(\.id)).subtracting(new.logs.map(\.id))
        if !removed.isEmpty { deleted.formUnion(removed) }
        start()
    }

    func turnOn() {
        defaults.set(true, forKey: Self.key)
        isPending = true
        start()
    }

    func turnOff() {
        defaults.set(false, forKey: Self.key)
        defaults.removeObject(forKey: Self.problemKey)
        status = .idle
    }

    /// 올릴 것이 있으면 백업을 시작한다. 이미 올리는 중이면 끝난 뒤 바뀐 내용을 이어서 올린다.
    func start() {
        guard isOn, isPending, task == nil else { return }
        guard drive.isConnected else {
            fail(GoogleDrive.Failure.signedOut)
            return
        }
        status = .running
        task = Task {
            // 운동을 끝내고 바로 화면을 꺼도 마저 올린다.
            let background = UIApplication.shared.beginBackgroundTask()
            defer {
                task = nil
                UIApplication.shared.endBackgroundTask(background)
            }
            while isOn, isPending {
                isPending = false
                do {
                    try await drive.backUpAutomatically(WorkoutStore.shared.library, deleted: deleted)
                } catch {
                    isPending = true
                    fail(error)
                    return
                }
            }
            defaults.set(backupTime(), forKey: "lastBackup")
            defaults.removeObject(forKey: Self.problemKey)
            status = isOn ? .done : .idle
        }
    }

    /// 백업을 불러왔을 때. 멈춰 있던 까닭이 없어졌을 수 있으니 다시 해 본다.
    func libraryReplaced() {
        isPending = true
        defaults.removeObject(forKey: Self.problemKey)
        start()
    }

    /// 직접 백업했을 때. 밀린 것과 실패 표시를 지운다.
    func backedUpByHand() {
        isPending = false
        defaults.removeObject(forKey: Self.problemKey)
        status = isOn ? .done : .idle
    }

    /// 올리는 중이면 끝나기를 기다린다. 같은 파일을 동시에 두 번 올리지 않게 한다.
    func wait(atMost seconds: Double = 30) async {
        let limit = Date(timeIntervalSinceNow: seconds)
        while task != nil, Date() < limit { try? await Task.sleep(for: .seconds(0.1)) }
    }

    private func fail(_ error: Error) {
        let reason: String
        if case GoogleDrive.Failure.signedOut = error {
            reason = "구글 로그인이 끊겼습니다. 직접 백업하거나 자동 백업을 껐다 켜면 다시 로그인합니다."
        } else {
            reason = error is URLError ? "인터넷에 연결되지 않아 다음에 앱을 열 때 다시 올립니다." : GoogleDrive.message(for: error)
        }
        defaults.set(reason, forKey: Self.problemKey)
        status = .failed
    }
}

/// 설정의 자동 백업 스위치. 구글에 로그인하지 않았으면 켤 때 로그인한다.
struct AutoBackupToggle: View {
    @Environment(\.webAuthenticationSession) private var webSession
    @ObservedObject private var auto = AutoBackup.shared
    @AppStorage(AutoBackup.key) private var isOn = false
    @AppStorage(AutoBackup.problemKey) private var problem = ""
    @State private var isSigningIn = false
    @State private var signInProblem = ""

    var body: some View {
        let shown = signInProblem.isEmpty ? problem : signInProblem
        Toggle(isOn: Binding(get: { isOn || isSigningIn }, set: { $0 ? turnOn() : auto.turnOff() })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("자동 백업").font(.callout.weight(.bold))
                Text(shown.isEmpty ? auto.status == .running ? "구글 드라이브에 올리는 중" : "운동이 끝나면 구글 드라이브에 올려요" : shown)
                    .font(.caption).foregroundStyle(shown.isEmpty ? Color.muted : Color.dangerText)
            }
        }
        .tint(Color.accentFill)
        .disabled(isSigningIn)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
    }

    private func turnOn() {
        signInProblem = ""
        isSigningIn = true
        Task {
            defer { isSigningIn = false }
            do {
                if !GoogleDrive.shared.isConnected { try await GoogleDrive.shared.connect(using: webSession) }
                auto.turnOn()
            } catch { signInProblem = GoogleDrive.message(for: error) }
        }
    }
}
