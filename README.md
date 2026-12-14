# longtou-gate

龙头选手（强势板块选股预警 / Flutter Runner）iOS 包卡密门注入工程。

宿主包本身没有任何验证层（无 xbzhan 域名、无卡密串），本工程用 dylib 注入补一个门：

- `bootstrap.m` — dyld 构造器，挂 `UIApplicationDidFinishLaunching` 观察者
- `Sources/GateBootstrap.swift` — 在 Flutter 场景之上挂 `UIWindow`（level = alert+1），验证通过交还
- `Sources/GateViewController.swift` — 浅色科技风卡密页（卡密验证 / 通知公告 / 居中偏上）
- `Sources/Crypto.swift` `XbzhanAPI.swift` `KMStore.swift` — xbzhan 协议（RC4 流 + MD5 签名）
- `Sources/Config.swift` — 参数：softCode / softKey / rc4Key / 签名模板
- `tools/inject_dylib.py` — 往 Runner 的 headerpad 里写 LC_LOAD_DYLIB（不搬迁 section）
- `tools/pack_ipa.py` — 解包 → 放 dylib → 注入 → 重打包

CI 只负责编 dylib（`macos-15`），注入与出包在本地做。
