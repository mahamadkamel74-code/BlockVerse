import SwiftUI

enum API {
    static let base = "https://ffkzrhvbioszcqamsswi.supabase.co"
    static let key = "sb_publishable_U6JT9-ekxABdtoDjfmlxIw_CdHX-2oE"
    private static let store = UserDefaults.standard

    static var userID: String { store.string(forKey: "sb_id") ?? "" }

    struct Failure: Error { let status: Int; let text: String }
    private struct Auth: Decodable {
        struct User: Decodable { let id: String }
        let access_token: String
        let refresh_token: String
        let user: User
    }

    @discardableResult
    static func send(_ method: String, _ path: String, _ body: [String: Any]? = nil,
                     retry: Bool = true) async throws -> Data {
        var r = URLRequest(url: URL(string: base + path)!)
        r.httpMethod = method
        r.setValue(key, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let t = store.string(forKey: "sb_token") {
            r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        }
        if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && retry, let old = store.string(forKey: "sb_refresh") {
            store.removeObject(forKey: "sb_token")
            try await signIn("/auth/v1/token?grant_type=refresh_token", ["refresh_token": old])
            return try await send(method, path, body, retry: false)
        }
        if status >= 300 { throw Failure(status: status, text: String(decoding: data, as: UTF8.self)) }
        return data
    }

    static func signIn(_ path: String, _ body: [String: Any]) async throws {
        let data = try await send("POST", path, body, retry: false)
        let a = try JSONDecoder().decode(Auth.self, from: data)
        store.set(a.access_token, forKey: "sb_token")
        store.set(a.refresh_token, forKey: "sb_refresh")
        store.set(a.user.id, forKey: "sb_id")
    }

    static func signOut() {
        ["sb_token", "sb_refresh", "sb_id"].forEach { store.removeObject(forKey: $0) }
    }
}

@MainActor
final class Session: ObservableObject {
    @Published var user: String? = UserDefaults.standard.string(forKey: "sb_user") {
        didSet {
            UserDefaults.standard.set(user, forKey: "sb_user")
            if user == nil { API.signOut() }
        }
    }

    // Returns an error message, or nil on success.
    func enter(_ name: String, _ pass: String, creating: Bool) async -> String? {
        let n = name.lowercased()
        if n.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) == nil {
            return "ناو: ٣ بۆ ٢٠ پیتی ئینگلیزی، ژمارە یان _"
        }
        if pass.count < 8 { return "وشەی نهێنی دەبێت لانیکەم ٨ پیت بێت" }
        let body = ["email": "\(n)@players.blockverse.app", "password": pass]
        do {
            let path = creating ? "/auth/v1/signup" : "/auth/v1/token?grant_type=password"
            try await API.signIn(path, body)
            user = n
            return nil
        } catch let e as API.Failure {
            if e.text.contains("already") { return "ئەم ناوە گیراوە" }
            if e.text.contains("invalid_credentials") { return "ناو یان وشەی نهێنی هەڵەیە" }
            return "هەڵە \(e.status): \(e.text.prefix(120))"
        } catch {
            return "هەڵە: ئینتەرنێت یان ڕێکخستنی Supabase بپشکنە"
        }
    }

    func deleteAccount() {
        Task {
            if (try? await API.send("POST", "/rest/v1/rpc/delete_me", [:])) != nil { user = nil }
        }
    }
}
