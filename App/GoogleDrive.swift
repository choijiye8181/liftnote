import AuthenticationServices
import CryptoKit
import Foundation
import Security
import SwiftUI
import WorkoutCore

/// 구글 드라이브의 백업 파일 하나를 올리고 내려받는다. 같은 파일을 계속 갱신한다.
@MainActor
final class GoogleDrive: ObservableObject {
    static let shared = GoogleDrive()

    enum Failure: LocalizedError {
        case notConfigured, signInFailed, signedOut, noBackup, unknownLogs(Int), server(Int, String)

        var errorDescription: String? {
            switch self {
            case .notConfigured: "구글 연결 ID가 아직 앱에 들어 있지 않습니다."
            case .signInFailed: "구글 로그인을 마치지 못했습니다. 드라이브 권한을 허용했는지 확인해 주세요."
            case .signedOut: "구글 연결이 끊겼습니다. 다시 눌러 로그인해 주세요."
            case .unknownLogs(let count): "드라이브에 이 폰에 없는 운동 \(count)회가 있어 자동 백업을 멈췄습니다. 백업 · 복원에서 불러오거나 직접 백업해 주세요."
            case .noBackup: "드라이브에 백업이 없습니다."
            case .server(let code, let message): "구글 오류 \(code): \(message)"
            }
        }
    }

    struct RemoteFile: Decodable {
        let id: String
    }

    private static let fileName = "근력노트 백업.json"
    private let oauth = GoogleOAuth(clientID: Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? "")
    @Published private(set) var isConnected = Keychain.load() != nil
    private var access: (token: String, expiresAt: Date)?

    var isConfigured: Bool { oauth != nil }

    // MARK: 로그인

    func connect(using session: WebAuthenticationSession) async throws {
        guard let oauth else { throw Failure.notConfigured }
        let verifier = Self.randomString()
        let state = Self.randomString()
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        let callback = try await session.authenticate(
            using: oauth.signInURL(challenge: challenge, state: state), callbackURLScheme: oauth.callbackScheme)
        guard let code = oauth.code(from: callback, state: state) else { throw Failure.signInFailed }
        let reply = try await requestToken(oauth.tokenBody(code: code, verifier: verifier))
        // 로그인 화면에서 드라이브 권한 체크를 빼면 로그인은 되지만 백업은 할 수 없다.
        guard let refresh = reply.refresh_token, reply.scope?.contains(GoogleOAuth.scope) == true else {
            throw Failure.signInFailed
        }
        try Keychain.save(refresh)
        isConnected = true
    }

    func disconnect() {
        if let token = Keychain.load() {
            var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke")!)
            request.httpMethod = "POST"
            request.httpBody = Data(GoogleOAuth.form([("token", token)]).utf8)
            URLSession.shared.dataTask(with: request).resume()
        }
        forgetToken()
    }

    private func forgetToken() {
        Keychain.delete()
        access = nil
        isConnected = false
    }

    // MARK: 백업

    /// 드라이브에 백업한다. 드라이브에 이 폰에 없는 기록이 있으면 올리지 않고 그 백업을 돌려준다.
    /// 새 폰이나 재설치 직후에 옛 기록이 든 백업을 말없이 덮어쓰지 않게 한다.
    func backUp(_ library: Library, overwrite: Bool, using session: WebAuthenticationSession) async throws -> Library? {
        if !isConnected { try await connect(using: session) }
        let file = try await findBackup()
        if !overwrite, let file {
            do {
                let remote = try await read(file)
                if library.missingLogs(from: remote, deleted: AutoBackup.shared.deleted) > 0 { return remote }
            } catch is DecodingError {
                // 깨져서 읽을 수 없는 백업만 묻지 않고 바꾼다. 인터넷이 끊겨 확인하지 못했으면 올리지 않는다.
            }
        }
        try await upload(encoded(library), replacing: file)
        return nil
    }

    /// 묻지 않고 올린다. 드라이브에 이 폰에서 지운 적 없는 기록이 더 있으면 덮어쓰지 않는다.
    func backUpAutomatically(_ library: Library, deleted: Set<UUID>) async throws {
        let file = try await findBackup()
        if let file {
            let missing = library.missingLogs(from: try await read(file), deleted: deleted)
            guard missing == 0 else { throw Failure.unknownLogs(missing) }
        }
        try await upload(encoded(library), replacing: file)
    }

    // 백업 파일을 읽고 만드는 동안 화면이 멈추지 않게 따로 한다.
    func read(_ file: RemoteFile) async throws -> Library {
        let data = try await download(file)
        return try await Task.detached { try Library.decoded(from: data) }.value
    }

    private func encoded(_ library: Library) async throws -> Data {
        try await Task.detached { try library.encoded() }.value
    }

    static func message(for error: Error) -> String {
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
            return "구글 로그인을 취소했습니다."
        }
        return error is DecodingError ? "드라이브의 백업 파일을 읽지 못했습니다." : error.localizedDescription
    }

    // MARK: 백업 파일

    func findBackup() async throws -> RemoteFile? {
        struct List: Decodable { let files: [RemoteFile] }
        let query = GoogleOAuth.form([
            ("q", "name = '\(Self.fileName)' and trashed = false"), ("orderBy", "modifiedTime desc"),
            ("pageSize", "1"), ("fields", "files(id)"),
        ])
        let data = try await send("GET", "https://www.googleapis.com/drive/v3/files?\(query)")
        return try JSONDecoder().decode(List.self, from: data).files.first
    }

    func download(_ file: RemoteFile) async throws -> Data {
        try await send("GET", "https://www.googleapis.com/drive/v3/files/\(file.id)?alt=media")
    }

    func upload(_ data: Data, replacing file: RemoteFile?) async throws {
        let base = "https://www.googleapis.com/upload/drive/v3/files"
        if let file {
            _ = try await send("PATCH", "\(base)/\(file.id)?uploadType=media", body: data, type: "application/json")
            return
        }
        let boundary = "liftnote-\(UUID().uuidString)"
        let metadata = try JSONEncoder().encode(["name": Self.fileName, "mimeType": "application/json"])
        var body = Data()
        for part in [metadata, data] {
            body += Data("--\(boundary)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8) + part + Data("\r\n".utf8)
        }
        body += Data("--\(boundary)--\r\n".utf8)
        _ = try await send("POST", "\(base)?uploadType=multipart", body: body, type: "multipart/related; boundary=\(boundary)")
    }

    // MARK: 통신

    private struct TokenReply: Decodable {
        let access_token: String
        let expires_in: Double
        let refresh_token: String?
        let scope: String?
    }

    private func requestToken(_ body: String) async throws -> TokenReply {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            struct Problem: Decodable { let error: String; let error_description: String? }
            let problem = try? JSONDecoder().decode(Problem.self, from: data)
            if problem?.error == "invalid_grant" {
                forgetToken()
                throw Failure.signedOut
            }
            throw Failure.server(status, problem?.error_description ?? problem?.error ?? "로그인 오류")
        }
        let reply = try JSONDecoder().decode(TokenReply.self, from: data)
        access = (reply.access_token, Date(timeIntervalSinceNow: reply.expires_in - 60))
        return reply
    }

    private func accessToken() async throws -> String {
        if let access, access.expiresAt > Date() { return access.token }
        guard let oauth else { throw Failure.notConfigured }
        guard let refresh = Keychain.load() else { throw Failure.signedOut }
        return try await requestToken(oauth.refreshBody(refreshToken: refresh)).access_token
    }

    private func send(_ method: String, _ url: String, body: Data? = nil, type: String? = nil) async throws -> Data {
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = method
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        if let type { request.setValue(type, forHTTPHeaderField: "Content-Type") }
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if status == 401 { access = nil }
            struct Problem: Decodable {
                struct Detail: Decodable { let message: String }
                let error: Detail
            }
            throw Failure.server(status, (try? JSONDecoder().decode(Problem.self, from: data))?.error.message ?? "알 수 없는 오류")
        }
        return data
    }

    private static func randomString() -> String {
        base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

/// 구글 로그인 유지용 토큰을 iOS 키체인에 보관한다.
private enum Keychain {
    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "google-drive", kSecAttrAccount: "refresh-token",
    ]

    static func load() -> String? {
        var result: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) throws {
        delete()
        let query = item.merging([
            kSecValueData: Data(token.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func delete() { SecItemDelete(item as CFDictionary) }
}
