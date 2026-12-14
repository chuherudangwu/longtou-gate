import UIKit

/// 渐变底/渐变条
final class GradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private var gradientLayer: CAGradientLayer { layer as! CAGradientLayer }

    init(colors: [UIColor],
         start: CGPoint = .zero,
         end: CGPoint = CGPoint(x: 1, y: 1)) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        gradientLayer.colors = colors.map { $0.cgColor }
        gradientLayer.startPoint = start
        gradientLayer.endPoint = end
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        isUserInteractionEnabled = false
    }
}

/// 渐变主按钮
final class GradientButton: UIButton {

    private let g = CAGradientLayer()
    private let onColors = [UIColor(red: 0.16, green: 0.40, blue: 1.00, alpha: 1).cgColor,
                            UIColor(red: 0.11, green: 0.72, blue: 0.94, alpha: 1).cgColor]
    private let offColors = [UIColor(red: 0.87, green: 0.89, blue: 0.93, alpha: 1).cgColor,
                             UIColor(red: 0.87, green: 0.89, blue: 0.93, alpha: 1).cgColor]

    override init(frame: CGRect) {
        super.init(frame: frame)
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        g.cornerRadius = 13
        layer.insertSublayer(g, at: 0)
        layer.cornerRadius = 13
        layer.masksToBounds = true
        titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        setTitleColor(.white, for: .normal)
        setTitleColor(UIColor(white: 0.62, alpha: 1), for: .disabled)
        g.colors = onColors
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        g.cornerRadius = 13
        layer.insertSublayer(g, at: 0)
        layer.cornerRadius = 13
        layer.masksToBounds = true
        titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        setTitleColor(.white, for: .normal)
        g.colors = onColors
    }

    override var isEnabled: Bool {
        didSet { g.colors = isEnabled ? onColors : offColors }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        g.frame = bounds
        CATransaction.commit()
    }
}

/// 卡密验证门：验证通过后才创建主程序（WebViewController）
/// 浅色科技风皮肤 + 服务端公告
final class GateViewController: UIViewController, UITextFieldDelegate {

    var onSuccess: (() -> Void)?

    // MARK: - 配色

    private enum C {
        static let ink = UIColor(red: 0.055, green: 0.075, blue: 0.141, alpha: 1)      // #0E1324
        static let sub = UIColor(red: 0.478, green: 0.514, blue: 0.588, alpha: 1)      // #7A8396
        static let faint = UIColor(red: 0.639, green: 0.671, blue: 0.729, alpha: 1)    // #A3ABB9
        static let line = UIColor(red: 0.894, green: 0.910, blue: 0.949, alpha: 1)     // #E4E8F2
        static let blue = UIColor(red: 0.152, green: 0.404, blue: 1.0, alpha: 1)       // #2767FF
        static let fieldBG = UIColor(red: 0.984, green: 0.988, blue: 0.996, alpha: 1)
        static let panelBG = UIColor(red: 0.969, green: 0.976, blue: 0.988, alpha: 1)
        static let red = UIColor(red: 0.898, green: 0.282, blue: 0.302, alpha: 1)
        static let green = UIColor(red: 0.071, green: 0.631, blue: 0.443, alpha: 1)
    }

    // MARK: - 控件

    private let scroll = UIScrollView()
    private let card = UIView()
    private let nameLabel = UILabel()
    private let tagLabel = UILabel()

    private let tabVerify = UIButton(type: .custom)
    private let tabNotice = UIButton(type: .custom)
    private let tabVerifyBar = UIView()
    private let tabNoticeBar = UIView()

    private let verifyView = UIView()
    private let noticeView = UIView()

    private let headLabel = UILabel()
    private let descLabel = UILabel()
    private let accountBox = UIView()
    private let accountField = UITextField()
    private let pwdToggle = UIButton(type: .system)
    private let pwdBox = UIView()
    private let passwordField = UITextField()
    private let autoButton = UIButton(type: .custom)
    private let autoLabel = UILabel()
    private let actionButton = GradientButton(frame: .zero)
    private let statusLabel = UILabel()
    private let footLabel = UILabel()
    private let verLabel = UILabel()
    private let updateButton = UIButton(type: .system)

    private let noticeHead = UILabel()
    private let noticeMeta = UILabel()
    private let noticeBody = UILabel()
    private let noticeBox = UIView()
    private let noticeRefresh = UIButton(type: .system)
    private let noticeSpinner = UIActivityIndicatorView(style: .medium)

    private var busy = false
    /// 卡片垂直落位约束（居中偏上，viewDidLayoutSubviews 里按屏高换算上移量）
    private var cardCenterY: NSLayoutConstraint?
    private var currentTab = 0
    private var pwdVisible = false
    private var noticeTimer: Timer?

    private var autoVerify: Bool {
        get {
            if let v = UserDefaults.standard.object(forKey: "xz.autologin") as? Bool { return v }
            return AppConfig.autoLogin
        }
        set { UserDefaults.standard.set(newValue, forKey: "xz.autologin") }
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        view.backgroundColor = UIColor(red: 0.969, green: 0.976, blue: 0.988, alpha: 1)
        buildBackground()
        buildCard()
        selectTab(0, animated: false)
        refreshSoftwareInfo(silent: true)
        autoLoginIfPossible()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // 居中偏上：上移量按屏高比例自适应（4%），并夹在 22~64pt 之间。
        // 用比例而不是固定值，iPhone SE(568) 到 Pro Max(932) 观感一致；
        // 比较后再赋值，避免每帧无意义地改 constant 触发重复布局。
        let shift = min(64, max(22, view.bounds.height * 0.04))
        if let c = cardCenterY, abs(c.constant + shift) > 0.5 {
            c.constant = -shift
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if noticeTimer == nil {
            let t = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
                self?.refreshSoftwareInfo(silent: true)
            }
            RunLoop.main.add(t, forMode: .common)
            noticeTimer = t
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        noticeTimer?.invalidate()
        noticeTimer = nil
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    // MARK: - 背景

    private func buildBackground() {
        let bg = GradientView(colors: [UIColor(red: 0.976, green: 0.984, blue: 1.0, alpha: 1),
                                       UIColor(red: 0.922, green: 0.941, blue: 0.976, alpha: 1)],
                              start: CGPoint(x: 0.1, y: 0), end: CGPoint(x: 0.9, y: 1))
        bg.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bg)

        // 顶部冷色光晕，制造科技感
        let glow = GradientView(colors: [UIColor(red: 0.20, green: 0.45, blue: 1.0, alpha: 0.16),
                                         UIColor(red: 0.20, green: 0.45, blue: 1.0, alpha: 0.0)],
                                start: CGPoint(x: 0.5, y: 0), end: CGPoint(x: 0.5, y: 1))
        glow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(glow)

        NSLayoutConstraint.activate([
            bg.topAnchor.constraint(equalTo: view.topAnchor),
            bg.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bg.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bg.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            glow.topAnchor.constraint(equalTo: view.topAnchor),
            glow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            glow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            glow.heightAnchor.constraint(equalToConstant: 260)
        ])
    }

    // MARK: - 卡片骨架

    private func buildCard() {
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .interactive
        scroll.showsVerticalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        card.backgroundColor = .white
        card.layer.cornerRadius = 22
        card.layer.shadowColor = UIColor(red: 0.09, green: 0.13, blue: 0.25, alpha: 1).cgColor
        card.layer.shadowOpacity = 0.10
        card.layer.shadowRadius = 26
        card.layer.shadowOffset = CGSize(width: 0, height: 12)
        card.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(card)

        let content = scroll.contentLayoutGuide
        let frame = scroll.frameLayoutGuide

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // 宽度锁死在视口上，竖向滚动时卡片不左右漂移
            card.leadingAnchor.constraint(equalTo: frame.leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(equalTo: frame.trailingAnchor, constant: -20),

            // 内容区宽度 = 视口宽度；高度先撑满一屏（不足一屏不滚，超过一屏才滚）
            content.widthAnchor.constraint(equalTo: frame.widthAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: frame.heightAnchor),

            // 上下只保留最小保护间距，真正的落位交给下面的 centerY
            card.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 24),
            card.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -24)
        ])

        // 垂直居中偏上：卡片中心对齐屏幕中心，再上移一点（上移量见 viewDidLayoutSubviews）。
        // 优先级 750 而不是 required —— 卡片比一屏还高时自动让位，
        // 退回顶部 24pt 起排并允许滚动，绝不出现约束冲突把 App 打崩。
        let centerY = card.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        centerY.priority = UILayoutPriority(750)
        centerY.isActive = true
        cardCenterY = centerY

        // 内容高度优先等于一屏（低优先级）；卡片超高时被上面 required 的 bottom 约束顶开，自然变成可滚动
        let fitHeight = content.heightAnchor.constraint(equalTo: frame.heightAnchor)
        fitHeight.priority = UILayoutPriority(250)
        fitHeight.isActive = true

        // 顶部渐变细条
        let strip = GradientView(colors: [C.blue, UIColor(red: 0.13, green: 0.76, blue: 0.94, alpha: 1)],
                                 start: CGPoint(x: 0, y: 0.5), end: CGPoint(x: 1, y: 0.5))
        strip.layer.cornerRadius = 2
        strip.layer.masksToBounds = true
        strip.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.text = AppConfig.appTitle
        nameLabel.textColor = C.ink
        nameLabel.font = .systemFont(ofSize: 25, weight: .heavy)
        nameLabel.textAlignment = .center
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.7
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        tagLabel.text = "卡密验证 · oprotect"
        tagLabel.textColor = C.faint
        tagLabel.font = .systemFont(ofSize: 12, weight: .medium)
        tagLabel.textAlignment = .center
        tagLabel.translatesAutoresizingMaskIntoConstraints = false

        let headStack = UIStackView(arrangedSubviews: [strip, nameLabel, tagLabel])
        headStack.axis = .vertical
        headStack.alignment = .center
        headStack.spacing = 8
        headStack.setCustomSpacing(16, after: strip)
        headStack.translatesAutoresizingMaskIntoConstraints = false
        headStack.isLayoutMarginsRelativeArrangement = false
        card.addSubview(headStack)

        let tabsRow = UIStackView(arrangedSubviews: [tabVerify, tabNotice])
        tabsRow.axis = .horizontal
        tabsRow.distribution = .fillEqually
        tabsRow.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(tabsRow)

        // 关键：必须先把 tab 按钮挂进视图层级（card → tabsRow → tab），
        // 再激活「下划线中心对齐 tab 按钮」的约束。否则两个 item 无共同祖先，
        // NSLayoutConstraint.activate 直接抛 NSInternalInconsistencyException，
        // 表现为侧载后点图标闪退 / 无反应。
        buildTabs()

        buildVerifyPanel()
        buildNoticePanel()

        let bodyStack = UIStackView(arrangedSubviews: [verifyView, noticeView])
        bodyStack.axis = .vertical
        bodyStack.spacing = 0
        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(bodyStack)

        NSLayoutConstraint.activate([
            strip.widthAnchor.constraint(equalToConstant: 44),
            strip.heightAnchor.constraint(equalToConstant: 4),
            headStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 26),
            headStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            headStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),

            tabsRow.topAnchor.constraint(equalTo: headStack.bottomAnchor, constant: 22),
            tabsRow.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            tabsRow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            tabsRow.heightAnchor.constraint(equalToConstant: 38),

            bodyStack.topAnchor.constraint(equalTo: tabsRow.bottomAnchor, constant: 6),
            bodyStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            bodyStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            bodyStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22)
        ])
    }

    private func buildTabs() {
        for (btn, title) in [(tabVerify, "卡密验证"), (tabNotice, "通知公告")] {
            btn.setTitle(title, for: .normal)
            btn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
            btn.setTitleColor(C.faint, for: .normal)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
        }
        tabVerify.tag = 0
        tabNotice.tag = 1

        // 下划线直接做 tab 按钮的子视图：父子同树，任何调用顺序下 activate 都不会
        // 因「no common ancestor」抛 NSInternalInconsistencyException。
        for (btn, bar) in [(tabVerify, tabVerifyBar), (tabNotice, tabNoticeBar)] {
            bar.backgroundColor = C.blue
            bar.layer.cornerRadius = 1.5
            bar.translatesAutoresizingMaskIntoConstraints = false
            btn.addSubview(bar)
            NSLayoutConstraint.activate([
                bar.widthAnchor.constraint(equalToConstant: 26),
                bar.heightAnchor.constraint(equalToConstant: 3),
                bar.centerXAnchor.constraint(equalTo: btn.centerXAnchor),
                bar.bottomAnchor.constraint(equalTo: btn.bottomAnchor)
            ])
        }
        // 分割线横跨卡片，需要 tab 按钮已在 card 树内，否则跳过（宁可少一条线）
        guard tabVerify.isDescendant(of: card) else { return }
        // 分割线
        let line = UIView()
        line.backgroundColor = C.line
        line.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            line.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            line.heightAnchor.constraint(equalToConstant: 0.6),
            line.topAnchor.constraint(equalTo: tabVerifyBar.bottomAnchor, constant: 10)
        ])
    }

    // MARK: - 验证面板

    private func buildVerifyPanel() {
        headLabel.text = "验证您的卡密"
        headLabel.textColor = C.ink
        headLabel.font = .systemFont(ofSize: 21, weight: .bold)

        descLabel.text = "输入卡密后将立即验证并激活对应权益。"
        descLabel.textColor = C.sub
        descLabel.font = .systemFont(ofSize: 13)
        descLabel.numberOfLines = 0

        accountField.placeholder = "请输入卡密"
        accountField.attributedPlaceholder = NSAttributedString(
            string: "请输入卡密",
            attributes: [.foregroundColor: C.faint, .font: UIFont.monospacedSystemFont(ofSize: 15, weight: .regular)])
        styleField(accountField, box: accountBox)
        accountField.text = AppConfig.presetCard.isEmpty ? KMStore.lastAccount : AppConfig.presetCard
        accountField.autocapitalizationType = .none
        accountField.autocorrectionType = .no
        accountField.spellCheckingType = .no
        accountField.returnKeyType = .next
        accountField.clearButtonMode = .whileEditing

        pwdToggle.setTitle("卡密密码（选填）", for: .normal)
        pwdToggle.setTitleColor(C.sub, for: .normal)
        pwdToggle.titleLabel?.font = .systemFont(ofSize: 12)
        pwdToggle.contentHorizontalAlignment = .left
        pwdToggle.addTarget(self, action: #selector(togglePassword), for: .touchUpInside)

        passwordField.placeholder = "请输入卡密密码"
        passwordField.attributedPlaceholder = NSAttributedString(
            string: "请输入卡密密码",
            attributes: [.foregroundColor: C.faint, .font: UIFont.systemFont(ofSize: 15)])
        passwordField.isSecureTextEntry = true
        passwordField.text = KMStore.password
        passwordField.returnKeyType = .go
        styleField(passwordField, box: pwdBox)
        pwdBox.isHidden = true

        autoButton.setImage(UIImage(systemName: "square"), for: .normal)
        autoButton.tintColor = C.faint
        autoButton.translatesAutoresizingMaskIntoConstraints = false
        autoButton.addTarget(self, action: #selector(toggleAuto), for: .touchUpInside)

        autoLabel.text = "自动验证"
        autoLabel.textColor = UIColor(red: 0.24, green: 0.28, blue: 0.36, alpha: 1)
        autoLabel.font = .systemFont(ofSize: 13)

        actionButton.setTitle("立即验证", for: .normal)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.addTarget(self, action: #selector(doLogin), for: .touchUpInside)

        statusLabel.textColor = C.sub
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.numberOfLines = 0

        footLabel.text = "卡密仅用于本次验证，请勿泄露给他人。"
        footLabel.textColor = C.faint
        footLabel.font = .systemFont(ofSize: 12)
        footLabel.textAlignment = .center
        footLabel.numberOfLines = 0

        verLabel.text = "当前版本 " + currentVersion
        verLabel.textColor = C.faint
        verLabel.font = .systemFont(ofSize: 12)

        updateButton.setTitle("检查更新", for: .normal)
        updateButton.setTitleColor(C.blue, for: .normal)
        updateButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .medium)
        updateButton.addTarget(self, action: #selector(checkUpdate), for: .touchUpInside)

        let dot = UILabel()
        dot.text = "·"
        dot.textColor = C.faint
        dot.font = .systemFont(ofSize: 12)

        let verRow = UIStackView(arrangedSubviews: [verLabel, dot, updateButton, UIView()])
        verRow.axis = .horizontal
        verRow.spacing = 6
        verRow.alignment = .center

        let sep = UIView()
        sep.backgroundColor = C.line
        sep.translatesAutoresizingMaskIntoConstraints = false
        sep.heightAnchor.constraint(equalToConstant: 0.6).isActive = true

        let autoRow = UIStackView(arrangedSubviews: [autoButton, autoLabel, UIView()])
        autoRow.axis = .horizontal
        autoRow.spacing = 8
        autoRow.alignment = .center

        let stack = UIStackView(arrangedSubviews: [headLabel, descLabel, accountBox, pwdToggle, pwdBox,
                                                   autoRow, statusLabel, actionButton, footLabel, sep, verRow])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(6, after: headLabel)
        stack.setCustomSpacing(16, after: descLabel)
        stack.setCustomSpacing(4, after: accountBox)
        stack.setCustomSpacing(8, after: pwdToggle)
        stack.setCustomSpacing(16, after: autoRow)
        stack.setCustomSpacing(20, after: actionButton)
        stack.setCustomSpacing(18, after: footLabel)
        stack.setCustomSpacing(14, after: sep)
        stack.translatesAutoresizingMaskIntoConstraints = false
        verifyView.addSubview(stack)

        NSLayoutConstraint.activate([
            autoButton.widthAnchor.constraint(equalToConstant: 22),
            autoButton.heightAnchor.constraint(equalToConstant: 22),
            actionButton.heightAnchor.constraint(equalToConstant: 52),
            stack.topAnchor.constraint(equalTo: verifyView.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: verifyView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: verifyView.trailingAnchor)
        ])
        let vb = stack.bottomAnchor.constraint(equalTo: verifyView.bottomAnchor)
        vb.priority = UILayoutPriority(750)
        vb.isActive = true

        applyAutoState()
    }

    // MARK: - 公告面板

    private func buildNoticePanel() {
        noticeHead.text = "通知公告"
        noticeHead.textColor = C.ink
        noticeHead.font = .systemFont(ofSize: 21, weight: .bold)

        noticeMeta.text = "服务器下发"
        noticeMeta.textColor = C.faint
        noticeMeta.font = .systemFont(ofSize: 12)
        noticeMeta.numberOfLines = 0

        noticeBody.text = "正在获取公告…"
        noticeBody.textColor = UIColor(red: 0.22, green: 0.26, blue: 0.34, alpha: 1)
        noticeBody.font = .systemFont(ofSize: 14)
        noticeBody.numberOfLines = 0

        noticeBox.backgroundColor = C.panelBG
        noticeBox.layer.cornerRadius = 13
        noticeBox.layer.borderWidth = 0.6
        noticeBox.layer.borderColor = C.line.cgColor
        noticeBox.translatesAutoresizingMaskIntoConstraints = false
        noticeBox.addSubview(noticeBody)
        noticeBody.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            noticeBody.topAnchor.constraint(equalTo: noticeBox.topAnchor, constant: 16),
            noticeBody.leadingAnchor.constraint(equalTo: noticeBox.leadingAnchor, constant: 16),
            noticeBody.trailingAnchor.constraint(equalTo: noticeBox.trailingAnchor, constant: -16),
            noticeBody.bottomAnchor.constraint(equalTo: noticeBox.bottomAnchor, constant: -16)
        ])

        noticeRefresh.setTitle("刷新公告", for: .normal)
        noticeRefresh.setTitleColor(C.blue, for: .normal)
        noticeRefresh.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        noticeRefresh.addTarget(self, action: #selector(refreshNoticeTapped), for: .touchUpInside)
        noticeSpinner.color = C.blue
        noticeSpinner.hidesWhenStopped = true

        let refreshRow = UIStackView(arrangedSubviews: [noticeRefresh, noticeSpinner, UIView()])
        refreshRow.axis = .horizontal
        refreshRow.spacing = 8
        refreshRow.alignment = .center

        let noticeFoot = UILabel()
        noticeFoot.text = "公告内容由验证服务器实时下发，客户端不做缓存。"
        noticeFoot.textColor = C.faint
        noticeFoot.font = .systemFont(ofSize: 11)
        noticeFoot.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [noticeHead, noticeMeta, noticeBox, refreshRow, noticeFoot])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(6, after: noticeHead)
        stack.setCustomSpacing(16, after: noticeMeta)
        stack.setCustomSpacing(10, after: noticeBox)
        stack.translatesAutoresizingMaskIntoConstraints = false
        noticeView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: noticeView.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: noticeView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: noticeView.trailingAnchor)
        ])
        let nb = stack.bottomAnchor.constraint(equalTo: noticeView.bottomAnchor)
        nb.priority = UILayoutPriority(750)
        nb.isActive = true
    }

    // MARK: - 输入框样式

    private func styleField(_ field: UITextField, box: UIView) {
        box.backgroundColor = C.fieldBG
        box.layer.cornerRadius = 13
        box.layer.borderWidth = 1
        box.layer.borderColor = C.line.cgColor
        box.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(field)

        field.textColor = C.ink
        field.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        field.borderStyle = .none
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        field.addTarget(self, action: #selector(fieldBegin(_:)), for: .editingDidBegin)
        field.addTarget(self, action: #selector(fieldEnd(_:)), for: .editingDidEnd)

        let pad = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftView = pad
        field.leftViewMode = .always

        NSLayoutConstraint.activate([
            box.heightAnchor.constraint(equalToConstant: 52),
            field.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 2),
            field.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
            field.topAnchor.constraint(equalTo: box.topAnchor),
            field.bottomAnchor.constraint(equalTo: box.bottomAnchor)
        ])
    }

    @objc private func fieldBegin(_ f: UITextField) {
        for box in [accountBox, pwdBox] {
            box.layer.borderColor = C.line.cgColor
            box.layer.borderWidth = 1
        }
        guard let box = f.superview else { return }
        box.layer.borderColor = C.blue.withAlphaComponent(0.55).cgColor
        box.layer.borderWidth = 1.4
    }

    @objc private func fieldEnd(_ f: UITextField) {
        f.superview?.layer.borderColor = C.line.cgColor
        f.superview?.layer.borderWidth = 1
    }

    // MARK: - 版本

    private var currentVersion: String {
        let v = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
        let b = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
        return "\(v) (\(b))"
    }

    // MARK: - 交互

    @objc private func tabTapped(_ sender: UIButton) {
        selectTab(sender.tag, animated: true)
        if sender.tag == 1 { refreshSoftwareInfo(silent: true) }
    }

    private func selectTab(_ index: Int, animated: Bool) {
        currentTab = index
        verifyView.isHidden = index != 0
        noticeView.isHidden = index != 1
        tabVerify.setTitleColor(index == 0 ? C.ink : C.faint, for: .normal)
        tabNotice.setTitleColor(index == 1 ? C.ink : C.faint, for: .normal)
        tabVerifyBar.isHidden = index != 0
        tabNoticeBar.isHidden = index != 1
        if animated {
            UIView.animate(withDuration: 0.18) { self.card.layoutIfNeeded() }
        }
    }

    @objc private func togglePassword() {
        pwdVisible.toggle()
        pwdBox.isHidden = !pwdVisible
        pwdToggle.setTitle(pwdVisible ? "收起卡密密码" : "卡密密码（选填）", for: .normal)
    }

    @objc private func toggleAuto() {
        autoVerify.toggle()
        applyAutoState()
    }

    private func applyAutoState() {
        let on = autoVerify
        autoButton.setImage(UIImage(systemName: on ? "checkmark.square.fill" : "square"), for: .normal)
        autoButton.tintColor = on ? C.blue : C.faint
        autoLabel.textColor = on ? UIColor(red: 0.24, green: 0.28, blue: 0.36, alpha: 1) : C.faint
    }

    // MARK: - 软件信息 / 公告

    private func refreshSoftwareInfo(silent: Bool) {
        if !silent { noticeSpinner.startAnimating() }
        XbzhanAPI.shared.initialize { [weak self] result in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.noticeSpinner.stopAnimating()
                switch result {
                case .success(let r):
                    if r.code == 200 {
                        self.applyServerInfo()
                    } else if !silent {
                        self.noticeMeta.text = r.msg.isEmpty ? "服务器返回异常" : r.msg
                    }
                case .failure(let e):
                    if !silent { self.noticeMeta.text = "获取失败：\(e.localizedDescription)" }
                }
            }
        }
    }

    private func applyServerInfo() {
        // 标题固定用本地 appTitle：后台「软件名称」可能是历史名（如黑马定制），
        // 直接下发会盖掉我们定的展示名，这里不让它覆盖。
        nameLabel.text = AppConfig.appTitle
        let notice = XbzhanAPI.softNotice.trimmingCharacters(in: .whitespacesAndNewlines)
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        noticeMeta.text = "服务器下发 · " + df.string(from: Date())

        if notice.isEmpty {
            noticeBody.text = "暂无公告"
            noticeBody.textColor = C.faint
        } else {
            let para = NSMutableParagraphStyle()
            para.lineSpacing = 5
            noticeBody.attributedText = NSAttributedString(string: notice, attributes: [
                .font: UIFont.systemFont(ofSize: 14),
                .foregroundColor: UIColor(red: 0.22, green: 0.26, blue: 0.34, alpha: 1),
                .paragraphStyle: para
            ])
        }
        let status = XbzhanAPI.softStatus
        if !status.isEmpty && status != "正常" {
            setStatus("软件状态：\(status)", color: C.red)
            actionButton.isEnabled = false
        }
    }

    @objc private func refreshNoticeTapped() {
        noticeBody.text = "正在获取公告…"
        noticeBody.textColor = C.faint
        refreshSoftwareInfo(silent: false)
    }

    @objc private func checkUpdate() {
        updateButton.isEnabled = false
        updateButton.setTitle("检查中…", for: .normal)
        XbzhanAPI.shared.checkUpdate { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.updateButton.isEnabled = true
                self.updateButton.setTitle("检查更新", for: .normal)
                switch result {
                case .success(let r):
                    if r.code == 200, let url = r.result?["updateUrl"] as? String, let u = URL(string: url) {
                        self.alert("发现新版本", r.msg.isEmpty ? "请更新到最新版本" : r.msg, open: u)
                    } else {
                        self.setStatus(r.msg.isEmpty ? "已是最新版本" : r.msg, color: C.sub)
                    }
                case .failure(let e):
                    self.setStatus("检查失败：\(e.localizedDescription)", color: C.red)
                }
            }
        }
    }

    // MARK: - 状态

    private func setStatus(_ text: String, color: UIColor) {
        statusLabel.text = text
        statusLabel.textColor = color
    }

    /// 外部（注入层）回踢时给个提示
    func showStatus(_ text: String, isError: Bool = true) {
        setStatus(text, color: isError ? C.red : C.green)
    }

    private func setBusy(_ v: Bool, _ text: String = "") {
        busy = v
        actionButton.isEnabled = !v
        actionButton.setTitle(v ? "验证中…" : "立即验证", for: .normal)
        accountField.isEnabled = !v
        passwordField.isEnabled = !v
        pwdToggle.isEnabled = !v
        if !text.isEmpty { setStatus(text, color: C.sub) }
        if v { view.endEditing(true) }
    }

    private func alert(_ title: String, _ message: String, open url: URL? = nil) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        if let url = url {
            a.addAction(UIAlertAction(title: "前往更新", style: .default) { _ in
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            })
            a.addAction(UIAlertAction(title: "取消", style: .cancel))
        } else {
            a.addAction(UIAlertAction(title: "知道了", style: .default))
        }
        present(a, animated: true)
    }

    // MARK: - 自动登录

    private func autoLoginIfPossible() {
        // 预置卡密优先：本次安装首次启动、本地还没有凭证时，直接用内置卡密走完整
        // init → login 链路，成功后自动跳主程序，客户不需要手输也不会卡在验证页。
        if KMStore.account.isEmpty, !AppConfig.presetCard.isEmpty {
            accountField.text = AppConfig.presetCard
            passwordField.text = AppConfig.presetPassword
            if autoVerify {
                doLogin()
                return
            }
        }
        guard autoVerify, KMStore.hasCredential else { return }
        setBusy(true, "正在校验本地凭证…")
        XbzhanAPI.shared.heartbeat(account: KMStore.account) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let r) where r.isOK:
                    self.setBusy(false, "验证通过")
                    self.onSuccess?()
                case .success(let r):
                    KMStore.clear()
                    XbzhanAPI.shared.resetToken()
                    self.setBusy(false)
                    self.setStatus("凭证已失效：\(r.msg)", color: C.red)
                case .failure(let e):
                    self.setBusy(false)
                    self.setStatus("校验失败：\(e.localizedDescription)", color: C.red)
                }
            }
        }
    }

    // MARK: - 登录

    @objc private func doLogin() {
        guard !busy else { return }
        let account = (accountField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !account.isEmpty else {
            setStatus("请输入卡密", color: C.red)
            accountBox.layer.borderColor = C.red.withAlphaComponent(0.6).cgColor
            return
        }
        accountBox.layer.borderColor = C.line.cgColor
        let password = passwordField.text ?? ""
        setBusy(true, "正在连接验证服务器…")

        XbzhanAPI.shared.initialize { [weak self] initResult in
            guard let self = self else { return }
            switch initResult {
            case .failure(let e):
                DispatchQueue.main.async {
                    self.setBusy(false)
                    self.setStatus(e.localizedDescription, color: C.red)
                }
            case .success(let initResp):
                let softStatus = (initResp.result?["softStatus"] as? String) ?? ""
                if !softStatus.isEmpty && softStatus != "正常" {
                    DispatchQueue.main.async {
                        self.setBusy(false)
                        self.setStatus("软件状态：\(softStatus)", color: C.red)
                    }
                    return
                }
                DispatchQueue.main.async {
                    self.applyServerInfo()
                    self.setStatus("正在验证卡密…", color: C.sub)
                }
                XbzhanAPI.shared.login(account: account, password: password) { loginResult in
                    DispatchQueue.main.async {
                        switch loginResult {
                        case .success(let r) where r.isOK:
                            let end = KMStore.endTime
                            self.setBusy(false, end.isEmpty ? "验证通过" : "验证通过 · 到期 \(end)")
                            self.setStatus(end.isEmpty ? "验证通过" : "验证通过 · 到期 \(end)", color: C.green)
                            self.onSuccess?()
                        case .success(let r):
                            self.setBusy(false)
                            self.setStatus(r.msg.isEmpty ? "卡密无效" : r.msg, color: C.red)
                        case .failure(let e):
                            self.setBusy(false)
                            self.setStatus(e.localizedDescription, color: C.red)
                        }
                    }
                }
            }
        }
    }

    // MARK: - UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField == accountField {
            if pwdVisible { _ = passwordField.becomeFirstResponder() } else { doLogin() }
        } else {
            doLogin()
        }
        return true
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        if textField == accountField, string.contains(" ") { return false }
        return true
    }
}
