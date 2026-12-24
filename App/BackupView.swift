import AuthenticationServices
import SwiftUI
import UniformTypeIdentifiers
import WorkoutCore

/// "마지막 백업"에 적는 지금 시각
@MainActor func backupTime() -> String { korean(Date(), "M월 d일 a h:mm") }

/// 구글 드라이브에 바로 올리고 불러온다. 구글을 쓰지 않을 때를 위해 파일로도 저장할 수 있다.
struct BackupView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webSession
    @ObservedObject private var drive = GoogleDrive.shared
    @AppStorage("lastBackup") private var lastBackup = ""
    @State private var isBusy = false
    @State private var exporting: BackupFile?
    @State private var isImporting = false
    /// 불러오기를 확인받는 중인 백업
    @State private var pending: Library?
    /// 폰보다 기록이 많아서 덮어쓰기를 확인받는 중인 드라이브 백업
    @State private var larger: Library?
    @State private var message = ""

    var body: some View {
        Page {
            SheetTitle("백업 · 복원") { dismiss() }
            VStack(alignment: .leading, spacing: 4) {
                Text("지금 폰에 있는 기록").font(.caption).foregroundStyle(Color.muted)
                Text("운동 \(store.library.logs.count)회 · 루틴 \(store.library.routines.count)개").font(.headline)
                Text("마지막 백업: \(lastBackup.isEmpty ? "없음" : lastBackup)").font(.footnote).foregroundStyle(Color.muted)
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("구글 드라이브").font(.headline)
                    Spacer()
                    if drive.isConnected {
                        Button("연결 해제") {
                            AutoBackup.shared.turnOff()
                            drive.disconnect()
                            message = "구글 연결을 해제했습니다. 드라이브의 백업 파일은 그대로 있습니다."
                        }
                        .font(.footnote.weight(.bold)).foregroundStyle(Color.dangerText).buttonStyle(.plain)
                    }
                }
                Button(drive.isConnected ? "백업하기" : "구글 로그인하고 백업하기") { run { try await backUp(overwrite: false) } }
                    .buttonStyle(FilledButton.primary)
                Button("불러오기") { run(restore) }.buttonStyle(FilledButton.secondary)
                if !drive.isConfigured {
                    Text("구글 연결 ID가 아직 앱에 들어 있지 않아 쓸 수 없습니다.").font(.footnote).foregroundStyle(Color.dangerText)
                }
            }
            .card()
            .disabled(isBusy || !drive.isConfigured)
            if isBusy { ProgressView("구글 드라이브와 통신 중").frame(maxWidth: .infinity) }
            if !message.isEmpty { Text(message).font(.subheadline.weight(.bold)) }
            Text("파일로 보관").font(.headline).padding(.top, 8)
            HStack(spacing: 8) {
                Button("파일로 저장") { export() }
                Button("파일에서 불러오기") { isImporting = true }
            }
            .buttonStyle(FilledButton.secondary)
        }
        .foregroundStyle(Color.ink)
        .presentationBackground(Color.page)
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: exporting, contentType: .json,
                      defaultFilename: "근력노트 백업 \(korean(Date(), "yyyy-MM-dd HHmm"))") { result in
            switch result {
            case .success: finishedBackup()
            case .failure(let error): message = "백업하지 못했습니다: \(error.localizedDescription)"
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            do { pending = try read(result.get()) } catch { message = "근력노트 백업 파일을 읽지 못했습니다." }
        }
        .alert("백업으로 바꿀까요?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { library in
            Button("불러오기", role: .destructive) {
                store.replaceLibrary(with: library)
                AutoBackup.shared.libraryReplaced()
                message = "불러왔습니다. 운동 \(library.logs.count)회"
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("백업에는 운동 \($0.logs.count)회가 있습니다. 지금 폰에 있는 기록·루틴·내 운동·체중은 백업 내용으로 바뀌고, 백업 이후에 추가한 것은 사라집니다.")
        }
        .overwriteAlert($larger, local: store.library) { run { try await backUp(overwrite: true) } }
    }

    // MARK: 구글 드라이브

    private func backUp(overwrite: Bool) async throws {
        await AutoBackup.shared.wait()
        larger = try await drive.backUp(store.library, overwrite: overwrite, using: webSession)
        if larger == nil {
            AutoBackup.shared.backedUpByHand()
            finishedBackup()
        }
    }

    private func restore() async throws {
        if !drive.isConnected { try await drive.connect(using: webSession) }
        guard let file = try await drive.findBackup() else { throw GoogleDrive.Failure.noBackup }
        pending = try Library.decoded(from: await drive.download(file))
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        isBusy = true
        message = ""
        Task {
            defer { isBusy = false }
            do { try await work() } catch { message = GoogleDrive.message(for: error) }
        }
    }

    // MARK: 파일

    private func finishedBackup() {
        lastBackup = backupTime()
        message = "백업했습니다. 운동 \(store.library.logs.count)회"
    }

    private func export() {
        do { exporting = BackupFile(data: try store.library.encoded()) } catch {
            message = "백업을 만들지 못했습니다: \(error.localizedDescription)"
        }
    }

    private func read(_ url: URL) throws -> Library {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Library.decoded(from: Data(contentsOf: url))
    }
}

extension View {
    /// 드라이브의 백업에 이 폰에 없는 기록이 있을 때 덮어쓸지 묻는다.
    func overwriteAlert(_ larger: Binding<Library?>, local: Library, overwrite: @escaping () -> Void) -> some View {
        alert("드라이브에 이 폰에 없는 기록이 있습니다",
              isPresented: Binding(get: { larger.wrappedValue != nil }, set: { if !$0 { larger.wrappedValue = nil } }),
              presenting: larger.wrappedValue) { _ in
            Button("덮어쓰기", role: .destructive, action: overwrite)
            Button("취소", role: .cancel) {}
        } message: {
            Text("드라이브의 백업 \($0.logs.count)회 가운데 \(local.missingLogs(from: $0, deleted: AutoBackup.shared.deleted))회가 이 폰에 없습니다. 덮어쓰면 그 기록은 사라집니다. 남기려면 취소하고 백업 · 복원에서 먼저 불러오세요.")
        }
    }
}

struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
