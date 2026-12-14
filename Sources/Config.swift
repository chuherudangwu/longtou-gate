import Foundation

/// 小白验证 · 全能方案兼容版本 —— 以 dylib 形式注入宿主 App（龙头选手 / Flutter Runner）
/// 参数取自 龙头选手配置.ini
enum AppConfig {

    // MARK: - 授权参数

    /// 软件识别码（softCode）
    static let soft = "VMEfmqOuGuTRWTejOh"
    /// 软件秘钥（softKey），请求与响应签名
    static let secretKey = "MTRkGb6lMVUgGmBGh1vfQ7qkpRp6WUuz"
    /// RC4 秘钥，正文流密钥
    static let rc4Key = "EC71rF95MPW7XA75N1QIAYka7WuAMNWUTSrhzcSYfZy1hwJ8"
    /// 客户端签名模板
    static let signTemplate = "123[data]456[key]789"
    /// 服务端签名模板
    static let serverSignTemplate = "123[data]456[key]789"

    /// 软件版本（上报），与该软件条目在后台登记的一致
    static let version = "1.2"
    /// 软件特征码：服务端只校验非空，取 md5(softCode) 大写
    static let feature = "CC820881F0E857E6165E8B84E06C541F"

    // MARK: - 线路

    static let endpoints = [
        "https://api2.xbzhan.com/api",
        "https://api3.xbzhan.com/api",
        "https://api4.xbzhan.com/api",
        "https://api1.xiaobaizhan.com/api",
        "https://api2.xiaobaizhan.com/api",
        "https://api3.xiaobaizhan.com/api"
    ]

    // MARK: - 运行参数

    /// 心跳周期（秒）
    static let heartbeatInterval: TimeInterval = 180
    /// 单次请求超时
    static let requestTimeout: TimeInterval = 15
    /// 本地凭证有效时跳过卡密输入
    static let autoLogin = true

    // MARK: - 预置卡密

    /// 留空 = 客户手输；填了就首启自动验证直接进主界面
    static let presetCard = ""
    static let presetPassword = ""

    /// 验证页标题：直接读宿主 App 的显示名，保证与桌面图标名称一致
    static var appTitle: String {
        let bundle = Bundle.main
        if let n = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !n.isEmpty {
            return n
        }
        if let n = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String, !n.isEmpty {
            return n
        }
        return "龙头选手"
    }

    /// 心跳失败是否踢回验证页
    static let killOnHeartbeatFail = true
}
