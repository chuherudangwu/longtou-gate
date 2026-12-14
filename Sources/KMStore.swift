import Foundation

/// 本地凭证（对应原版 km.ini）
enum KMStore {

    private static let d = UserDefaults.standard
    private static let salt = "xzprotect"

    private static func obf(_ s: String) -> String {
        let key = Array(salt.utf8)
        let bytes = Array(s.utf8).enumerated().map { i, b in b ^ key[i % key.count] }
        return Data(bytes).base64EncodedString()
    }

    private static func deobf(_ s: String) -> String {
        guard let data = Data(base64Encoded: s) else { return "" }
        let key = Array(salt.utf8)
        let bytes = [UInt8](data).enumerated().map { i, b in b ^ key[i % key.count] }
        return String(bytes: bytes, encoding: .utf8) ?? ""
    }

    private static func read(_ k: String) -> String {
        guard let v = d.string(forKey: k), !v.isEmpty else { return "" }
        return deobf(v)
    }

    private static func write(_ k: String, _ v: String) {
        if v.isEmpty { d.removeObject(forKey: k) } else { d.set(obf(v), forKey: k) }
    }

    static var account: String {
        get { read("km.account") }
        set { write("km.account", newValue) }
    }

    static var password: String {
        get { read("km.pass") }
        set { write("km.pass", newValue) }
    }

    static var token: String {
        get { read("km.token") }
        set { write("km.token", newValue) }
    }

    static var cookie: String {
        get { read("km.cookie") }
        set { write("km.cookie", newValue) }
    }

    static var endTime: String {
        get { read("km.endtime") }
        set { write("km.endtime", newValue) }
    }

    static var lastAccount: String {
        get { read("km.last") }
        set { write("km.last", newValue) }
    }

    static var hasCredential: Bool { !account.isEmpty && !token.isEmpty }

    static func save() {
        if !account.isEmpty { lastAccount = account }
        d.synchronize()
    }

    static func clear() {
        ["km.account", "km.pass", "km.token", "km.cookie", "km.endtime"].forEach { d.removeObject(forKey: $0) }
        d.synchronize()
    }
}
