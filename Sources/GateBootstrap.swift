import UIKit

/// dylib 注入式卡密门
///
/// 宿主是 Flutter（UIScene + SceneDelegate）应用，二进制不能改一行 Dart。
/// 做法：在我们自己的 UIWindow（windowLevel = alert + 1，永远盖在 Flutter 窗口之上）
/// 上挂验证页，验证通过再把窗口藏掉、把 keyWindow 还给宿主。
///
/// 时序：dyld 构造器（bootstrap.m）→ 监听 UIApplicationDidFinishLaunching
/// → 装 UIScene.willConnect / didActivate 观察者 → 拿到 UIWindowScene 立刻建窗口。
/// 比场景回调更早建窗，Flutter 首帧画上来时上面已经盖着纯白验证页，不会先闪一下行情界面。
public final class ZDGateBootstrap {

    public static let shared = ZDGateBootstrap()

    private var gateWindow: UIWindow?
    private var hostWindows: [UIWindow] = []
    private var heartbeat: Timer?
    private var unlocked = false
    private var watching = false
    private var attachAttempts = 0

    private init() {}

    // MARK: - 入口

    /// 由 bootstrap.m 在 didFinishLaunching 之后调用
    public func start() {
        DispatchQueue.main.async {
            self.watchScene()
            self.scheduleAttach()
        }
    }

    private func watchScene() {
        guard !watching else { return }
        watching = true
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(sceneWillConnect(_:)),
                       name: UIScene.willConnectNotification, object: nil)
        nc.addObserver(self, selector: #selector(sceneDidActivate(_:)),
                       name: UIScene.didActivateNotification, object: nil)
    }

    @objc private func sceneWillConnect(_ note: Notification) {
        // 场景刚连上：让一个 runloop 再说，别在场景还没 attach 完就建窗
        guard !unlocked else { return }
        let scene = note.object as? UIWindowScene
        DispatchQueue.main.async { [weak self] in
            self?.attach(scene: scene)
        }
    }

    @objc private func sceneDidActivate(_ note: Notification) {
        guard !unlocked else { return }
        attach(scene: note.object as? UIWindowScene)
        // 兜底：Flutter 的窗口可能比我们晚建，激活时再藏一遍
        hideHostWindows(except: gateWindow)
    }

    private func scheduleAttach() {
        // 场景回调万一没赶上（例如构造器晚于 willConnect），按 0.1s 轮询补装，最多 10s
        guard !unlocked, gateWindow == nil, attachAttempts < 100 else { return }
        attachAttempts += 1
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            attach(scene: scene)
        }
        if gateWindow == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.scheduleAttach()
            }
        }
    }

    // MARK: - 装窗

    private func attach(scene: UIWindowScene?) {
        guard gateWindow == nil, !unlocked else { return }
        let target = scene
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        // UIWindow(windowScene:) 要求场景已连上，unattached 时硬建会抛异常，宁可不建
        guard let sc = target, sc.activationState != .unattached else { return }

        let w = UIWindow(windowScene: sc)
        w.windowLevel = .alert + 1
        w.backgroundColor = UIColor(red: 0.953, green: 0.965, blue: 0.984, alpha: 1)

        let gate = GateViewController()
        gate.onSuccess = { [weak self] in self?.unlock() }
        w.rootViewController = gate
        w.alpha = 1
        w.isHidden = false
        w.makeKeyAndVisible()
        gateWindow = w

        hideHostWindows(except: w)

        // Flutter 的窗口通常在 willConnect 之后 1~2 个 runloop 才 makeKeyAndVisible，
        // 这里补两次扫描，确保它一直藏在我们下面
        for delay in [0.05, 0.25, 0.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.hideHostWindows(except: self?.gateWindow)
            }
        }
    }

    private func hideHostWindows(except: UIWindow?) {
        guard !unlocked else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for sc in scenes {
            for win in sc.windows where win !== except {
                if !hostWindows.contains(where: { $0 === win }) { hostWindows.append(win) }
                if !win.isHidden { win.isHidden = true }
            }
        }
    }

    // MARK: - 放行

    private func unlock() {
        guard let gw = gateWindow else { return }
        unlocked = true
        KMStore.save()

        UIView.animate(withDuration: 0.22, animations: {
            gw.alpha = 0
        }, completion: { _ in
            gw.isHidden = true
            gw.rootViewController = nil
        })
        gateWindow = nil

        // 归还 keyWindow：优先宿主自己的窗口（rootViewController 非空的那个）
        let hosts = hostWindows.filter { $0 !== gw }
        for win in hosts { win.isHidden = false }
        if let main = hosts.first(where: { $0.rootViewController != nil }) ?? hosts.first {
            main.makeKeyAndVisible()
        }
        startHeartbeat()
    }

    // MARK: - 心跳

    private func startHeartbeat() {
        heartbeat?.invalidate()
        let interval = max(60, XbzhanAPI.softJump > 0 ? XbzhanAPI.softJump : AppConfig.heartbeatInterval)
        heartbeat = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.beat()
        }
    }

    private func beat() {
        let account = KMStore.account
        guard !account.isEmpty else { return }
        XbzhanAPI.shared.heartbeat(account: account) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let r):
                if r.isOK { return }
                if AppConfig.killOnHeartbeatFail {
                    DispatchQueue.main.async { self.relock(reason: r.msg) }
                }
            case .failure:
                // 网络抖动不踢人，等下一轮
                return
            }
        }
    }

    /// 心跳判定失效：清凭证、重建验证页
    private func relock(reason: String) {
        heartbeat?.invalidate()
        heartbeat = nil
        unlocked = false
        attachAttempts = 0
        KMStore.clear()
        XbzhanAPI.shared.resetToken()
        hostWindows = []
        attach(scene: UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first)
        if let gate = gateWindow?.rootViewController as? GateViewController {
            gate.showStatus(reason.isEmpty ? "卡密已失效，请重新验证" : reason)
        }
    }
}

// MARK: - 给 ObjC 构造器调用的入口

@_cdecl("zd_gate_boot")
public func zd_gate_boot() {
    ZDGateBootstrap.shared.start()
}
