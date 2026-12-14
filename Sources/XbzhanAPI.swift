import Foundation
import UIKit

// MARK: - 响应模型

struct XZResponse {
    var code: Int = -1
    var msg: String = ""
    var result: [String: Any]?
    var token: String?
    var uuid: String?
    var t: Int?

    var isOK: Bool { code == 200 }

    static func parse(_ json: [String: Any]) -> XZResponse {
        var r = XZResponse()
        r.code = (json["code"] as? Int) ?? Int((json["code"] as? String) ?? "") ?? -1
        r.msg = (json["msg"] as? String) ?? ""
        r.result = json["result"] as? [String: Any]
        r.token = json["token"] as? String
        r.uuid = json["uuid"] as? String
        r.t = (json["t"] as? Int)
        return r
    }
}

enum XZError: LocalizedError {
    case network(String)
    case encrypt
    case decrypt
    case server(Int, String)
    case noEndpoint

    var errorDescription: String? {
        switch self {
        case .network(let s): return "网络错误：\(s)"
        case .encrypt: return "请求加密失败"
        case .decrypt: return "响应解密失败"
        case .server(_, let m): return m.isEmpty ? "服务端返回异常" : m
        case .noEndpoint: return "所有线路均不可用"
        }
    }
}

// MARK: - 设备身份

enum DeviceIdentity {

    private static let clientidKey = "xz.clientid"
    private static let uuidKey = "xz.uuid"

    static var clientid: String {
        if let v = UserDefaults.standard.string(forKey: clientidKey) { return v }
        let alphabet = Array("0123456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        func block() -> String {
            String((0..<4).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
        }
        let v = "195A5-" + block() + "-" + block() + "-" + block() + "-" + block()
        UserDefaults.standard.set(v, forKey: clientidKey)
        return v
    }

    static var uuid: String {
        if let v = UserDefaults.standard.string(forKey: uuidKey) { return v }
        let v = UUID().uuidString.lowercased()
        UserDefaults.standard.set(v, forKey: uuidKey)
        return v
    }

    static func renewUUID() {
        UserDefaults.standard.set(UUID().uuidString.lowercased(), forKey: uuidKey)
    }

    /// 机器码：identifierForVendor 的 md5 前 16 字节，与客户端 mac 字段同格式
    static var machineCode: String {
        let raw = UIDevice.current.identifierForVendor?.uuidString ?? DeviceIdentity.uuid
        let md5 = Crypto.md5Hex(raw)
        return String(md5.prefix(32))
    }

    static var clientOS: String {
        "iOS \(UIDevice.current.systemVersion)"
    }

    /// 客户端 md5 字段（原版为被保护程序的 md5，这里用主资源摘要占位）
    static var clientMD5: String {
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www"),
           let data = try? Data(contentsOf: url) {
            return Crypto.md5Hex(data: [UInt8](data))
        }
        return Crypto.md5Hex(AppConfig.soft + AppConfig.version)
    }
}

// MARK: - 客户端

final class XbzhanAPI {

    static let shared = XbzhanAPI()

    private var endpointIndex = 0
    private let queue = DispatchQueue(label: "xz.api")
    private(set) var token: String = KMStore.token
    private(set) var cookie: String = KMStore.cookie

    /// 服务端下发的运行参数（init 返回 result 内）
    static var softJump: TimeInterval = AppConfig.heartbeatInterval
    static var softNotice: String = ""
    static var softName: String = AppConfig.appTitle
    static var softStatus: String = ""
    static var unbindTime: Int = 0

    private static func applySoftwareInfo(_ r: XZResponse) {
        guard let result = r.result else { return }
        if let v = result["softJump"] as? Int, v >= 30 {
            softJump = TimeInterval(v)
        } else if let s = result["softJump"] as? String, let v = Int(s), v >= 30 {
            softJump = TimeInterval(v)
        }
        if let n = result["softNotice"] as? String { softNotice = n }
        if let n = result["softName"] as? String, !n.isEmpty { softName = n }
        if let s = result["softStatus"] as? String { softStatus = s }
        if let v = result["unbindTime"] as? Int { unbindTime = v }
        else if let s = result["unbindTime"] as? String, let v = Int(s) { unbindTime = v }
    }

    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = AppConfig.requestTimeout
        cfg.timeoutIntervalForResource = AppConfig.requestTimeout + 5
        cfg.httpAdditionalHeaders = ["Accept": "*/*"]
        return URLSession(configuration: cfg)
    }()

    // MARK: 请求构造

    private func body(action: String, params: [String: String]) -> [String: String] {
        var dict: [String: String] = [
            "clientid": DeviceIdentity.clientid,
            "clientos": DeviceIdentity.clientOS,
            "feature": AppConfig.feature,
            "mac": DeviceIdentity.machineCode,
            "md5": DeviceIdentity.clientMD5,
            "token": token,
            "uuid": DeviceIdentity.uuid,
            "version": AppConfig.version
        ]
        for (k, v) in params { dict[k] = v }

        let plain = Self.jsonString(dict)
        let bytes = Array(plain.utf8)
        let cipher = Crypto.rc4(bytes, key: AppConfig.rc4Key)
        let data = Crypto.hex(cipher, uppercase: true)
        let sign = Crypto.sign(data: data, key: AppConfig.secretKey, template: AppConfig.signTemplate)
        return ["data": data, "sign": sign, "soft": AppConfig.soft]
    }

    /// 与原版一致：键按字母序、两空格缩进的多行 JSON（服务端只做 JSON 解析，格式不敏感）
    static func jsonString(_ dict: [String: String]) -> String {
        let keys = dict.keys.sorted()
        var lines: [String] = []
        for k in keys {
            let v = (dict[k] ?? "").replacingOccurrences(of: "\\", with: "\\\\")
                                       .replacingOccurrences(of: "\"", with: "\\\"")
            lines.append("    \"\(k)\" : \"\(v)\"")
        }
        return "{\r\n" + lines.joined(separator: ",\r\n") + "\r\n}"
    }

    // MARK: 发送

    private func sendRaw(path: String, payload: [String: String], completion: @escaping (Result<XZResponse, Error>) -> Void) {
        guard let url = URL(string: AppConfig.endpoints[endpointIndex] + "/" + path) else {
            completion(.failure(XZError.noEndpoint)); return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS \(UIDevice.current.systemVersion.replacingOccurrences(of: ".", with: "_")) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
                     forHTTPHeaderField: "User-Agent")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload, options: [])

        session.dataTask(with: req) { data, resp, err in
            if let err = err {
                completion(.failure(XZError.network(err.localizedDescription)))
                return
            }
            guard let data = data,
                  let any = try? JSONSerialization.jsonObject(with: data),
                  let obj = any as? [String: Any] else {
                completion(.failure(XZError.decrypt))
                return
            }
            guard (obj["status"] as? String) == "success",
                  let hexData = obj["data"] as? String,
                  let cipher = Crypto.unhex(hexData) else {
                let msg = (obj["msg"] as? String) ?? "请求被拒绝"
                completion(.failure(XZError.server(-1, msg)))
                return
            }
            // 校验服务端签名
            if let sign = obj["sign"] as? String {
                let expect = Crypto.sign(data: hexData, key: AppConfig.secretKey, template: AppConfig.serverSignTemplate)
                if expect != sign.lowercased() {
                    completion(.failure(XZError.decrypt))
                    return
                }
            }
            let plain = Crypto.rc4(cipher, key: AppConfig.rc4Key)
            guard let text = String(bytes: plain, encoding: .utf8),
                  let any = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
                  let json = any as? [String: Any] else {
                completion(.failure(XZError.decrypt))
                return
            }
            var r = XZResponse.parse(json)
            if r.token?.isEmpty ?? true { r.token = obj["token"] as? String }
            completion(.success(r))
        }.resume()
    }

    /// 带线路容错：当前线路失败自动切下一条
    private func send(path: String, params: [String: String], attempt: Int = 0,
                      completion: @escaping (Result<XZResponse, Error>) -> Void) {
        let payload = body(action: path, params: params)
        sendRaw(path: path, payload: payload) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let r):
                if let t = r.token, !t.isEmpty { self.token = t; KMStore.token = t }
                completion(.success(r))
            case .failure(let err):
                let next = attempt + 1
                if next < AppConfig.endpoints.count {
                    self.endpointIndex = next % AppConfig.endpoints.count
                    self.send(path: path, params: params, attempt: next, completion: completion)
                } else {
                    completion(.failure(err))
                }
            }
        }
    }

    // MARK: 业务接口

    /// 初始化：无 token 先取 token，再取软件状态
    func initialize(completion: @escaping (Result<XZResponse, Error>) -> Void) {
        if token.isEmpty {
            send(path: "init", params: [:]) { r in
                switch r {
                case .success(let resp):
                    if resp.isOK || resp.token != nil {
                        self.initialize(completion: completion)
                    } else {
                        completion(.failure(XZError.server(resp.code, resp.msg)))
                    }
                case .failure(let e):
                    completion(.failure(e))
                }
            }
            return
        }
        send(path: "init", params: [:]) { result in
            if case .success(let resp) = result { XbzhanAPI.applySoftwareInfo(resp) }
            completion(result)
        }
    }

    /// 卡密登录
    func login(account: String, password: String, completion: @escaping (Result<XZResponse, Error>) -> Void) {
        let params = ["account": account, "account_pass": password]
        send(path: "login", params: params) { result in
            switch result {
            case .success(let r):
                if r.isOK {
                    KMStore.account = account
                    KMStore.password = password
                    if let c = r.result?["loginCookie"] as? String, !c.isEmpty {
                        KMStore.cookie = c
                        self.cookie = c
                    }
                    KMStore.endTime = (r.result?["endtime"] as? String) ?? ""
                    KMStore.save()
                }
                completion(.success(r))
            case .failure(let e):
                completion(.failure(e))
            }
        }
    }

    /// 心跳
    func heartbeat(account: String, completion: @escaping (Result<XZResponse, Error>) -> Void) {
        var params = ["account": account]
        if !cookie.isEmpty { params["cookie"] = cookie }
        send(path: "heartbeat", params: params, completion: completion)
    }

    /// 卡密信息（到期时间、绑定设备、积分等）
    func userInfo(account: String, completion: @escaping (Result<XZResponse, Error>) -> Void) {
        send(path: "user_get", params: ["account": account], completion: completion)
    }

    /// 绑定列表
    func bindList(account: String, completion: @escaping (Result<XZResponse, Error>) -> Void) {
        send(path: "bind_list", params: ["account": account], completion: completion)
    }

    /// 解绑全部
    func unbindAll(account: String, completion: @escaping (Result<XZResponse, Error>) -> Void) {
        send(path: "un_bind_all", params: ["account": account], completion: completion)
    }

    /// 退出登录
    func logout(account: String, completion: @escaping (Result<XZResponse, Error>) -> Void) {
        send(path: "logout", params: ["account": account], completion: completion)
    }

    /// 检查更新：code 200 有新版本（result 内 updateUrl），code 330 暂无更新
    func checkUpdate(completion: @escaping (Result<XZResponse, Error>) -> Void) {
        send(path: "update", params: [:], completion: completion)
    }

    /// 公告（服务端若无独立公告体，仍以 init 的 softNotice 为准）
    func notice(completion: @escaping (Result<XZResponse, Error>) -> Void) {
        send(path: "notice", params: [:]) { result in
            if case .success(let r) = result { XbzhanAPI.applySoftwareInfo(r) }
            completion(result)
        }
    }

    func resetToken() {
        token = ""
        KMStore.token = ""
    }
}
