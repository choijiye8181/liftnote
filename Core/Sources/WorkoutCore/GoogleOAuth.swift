import Foundation

/// 구글 로그인(OAuth, PKCE) 요청을 만드는 규칙. iOS용 클라이언트 ID는 비밀이 아니며 비밀 키도 없다.
public struct GoogleOAuth {
    /// 이 앱이 만든 파일에만 접근하는 권한. 드라이브의 다른 파일은 볼 수 없다.
    public static let scope = "https://www.googleapis.com/auth/drive.file"

    public let clientID: String
    /// 로그인 후 앱으로 돌아올 때 쓰는 주소의 앞부분 (클라이언트 ID를 뒤집은 것)
    public let callbackScheme: String

    /// `숫자-문자.apps.googleusercontent.com` 형태가 아니면 nil
    public init?(clientID: String) {
        let suffix = ".apps.googleusercontent.com"
        guard clientID.hasSuffix(suffix), clientID.count > suffix.count else { return nil }
        self.clientID = clientID
        callbackScheme = "com.googleusercontent.apps." + clientID.dropLast(suffix.count)
    }

    private var redirectURI: String { callbackScheme + ":/oauth2redirect" }

    public func signInURL(challenge: String, state: String) -> URL {
        let query = Self.form([
            ("client_id", clientID), ("redirect_uri", redirectURI), ("response_type", "code"),
            ("scope", Self.scope), ("code_challenge", challenge), ("code_challenge_method", "S256"), ("state", state),
        ])
        return URL(string: "https://accounts.google.com/o/oauth2/v2/auth?\(query)")!
    }

    /// 돌아온 주소에서 인증 코드를 꺼낸다. 요청할 때 보낸 state와 다르면 nil.
    public func code(from callback: URL, state: String) -> String? {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state else { return nil }
        return items.first { $0.name == "code" }?.value
    }

    public func tokenBody(code: String, verifier: String) -> String {
        Self.form([("client_id", clientID), ("code", code), ("code_verifier", verifier),
                   ("grant_type", "authorization_code"), ("redirect_uri", redirectURI)])
    }

    public func refreshBody(refreshToken: String) -> String {
        Self.form([("client_id", clientID), ("refresh_token", refreshToken), ("grant_type", "refresh_token")])
    }

    /// 이름과 값을 주소·폼 형식으로 묶는다.
    public static func form(_ fields: [(String, String)]) -> String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return fields.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: safe) ?? "")" }.joined(separator: "&")
    }
}
