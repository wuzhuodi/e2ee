import Flutter
import Network
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private static let keyPreventScreenshot = "flutter.prevent_screenshot"
  private static let keyPreventScreenRecording = "flutter.prevent_screen_recording"

  private var privacyBlurView: UIVisualEffectView?
  private var recordingShieldView: UIView?
  private var secureTextField: UITextField?
  private var localNetworkBrowser: NWBrowser?
  private var hasTriggeredLocalNetworkProbe = false

  private var preventScreenshot: Bool = true
  private var preventScreenRecording: Bool = true

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    loadSavedScreenSecurityPrefs()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleScreenCaptureChanged),
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )
    DispatchQueue.main.async { [weak self] in
      self?.applyScreenSecurityState()
    }
  }

  override func sceneDidDisconnect(_ scene: UIScene) {
    NotificationCenter.default.removeObserver(
      self,
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )
    super.sceneDidDisconnect(scene)
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    showPrivacyOverlay()
  }

  override func sceneDidEnterBackground(_ scene: UIScene) {
    super.sceneDidEnterBackground(scene)
    showPrivacyOverlay()
  }

  override func sceneWillEnterForeground(_ scene: UIScene) {
    super.sceneWillEnterForeground(scene)
    applyScreenSecurityState()
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    hidePrivacyOverlay()
    applyScreenSecurityState()
    triggerLocalNetworkPermissionOnce()
  }

  private func loadSavedScreenSecurityPrefs() {
    let ud = UserDefaults.standard
    if ud.object(forKey: Self.keyPreventScreenshot) != nil {
      preventScreenshot = ud.bool(forKey: Self.keyPreventScreenshot)
    } else {
      preventScreenshot = true
    }
    if ud.object(forKey: Self.keyPreventScreenRecording) != nil {
      preventScreenRecording = ud.bool(forKey: Self.keyPreventScreenRecording)
    } else {
      preventScreenRecording = true
    }
  }

  /// 由 AppDelegate MethodChannel 调用，实时切换 iOS 防截屏与防录屏保护。
  func updateScreenSecurity(preventScreenshot: Bool, preventScreenRecording: Bool) {
    self.preventScreenshot = preventScreenshot
    self.preventScreenRecording = preventScreenRecording
    applyScreenSecurityState()
  }

  private func applyScreenSecurityState() {
    ensureSecureLayerAttached()
    secureTextField?.isSecureTextEntry = preventScreenshot
    updateRecordingShield()
  }

  /// 在 UIScene 的 window 已挂载到屏幕（window.layer.superlayer 非空）后，以严格无环方式插入 UITextField secure 容器。
  /// 严禁先 window.addSubview(field) 再把 window.layer 移入 field.layer，否则在 superlayer 尚未就绪时会触发 CALayer cycle 闪退。
  private func ensureSecureLayerAttached() {
    guard secureTextField == nil,
          let window = self.window,
          let windowSuperlayer = window.layer.superlayer else {
      return
    }
    let field = UITextField(frame: window.bounds)
    field.isUserInteractionEnabled = false
    field.backgroundColor = .clear
    field.isSecureTextEntry = preventScreenshot
    field.layoutIfNeeded()

    guard let secureLayer = field.layer.sublayers?.first,
          secureLayer !== window.layer,
          secureLayer !== windowSuperlayer else {
      return
    }

    // 形成严格无环树：windowSuperlayer -> field.layer -> secureLayer -> window.layer
    windowSuperlayer.addSublayer(field.layer)
    secureLayer.addSublayer(window.layer)
    secureTextField = field
  }

  @objc private func handleScreenCaptureChanged() {
    DispatchQueue.main.async { [weak self] in
      self?.updateRecordingShield()
    }
  }

  private func updateRecordingShield() {
    let isCaptured = UIScreen.main.isCaptured
    if preventScreenRecording && isCaptured {
      showRecordingShield()
    } else {
      hideRecordingShield()
    }
  }

  private func showRecordingShield() {
    guard recordingShieldView == nil, let window = self.window else { return }
    let container = UIView(frame: window.bounds)
    container.backgroundColor = UIColor.systemBackground
    container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    let label = UILabel()
    label.text = "检测到正在录屏或投屏，已自动隐藏聊天内容"
    label.textColor = UIColor.label
    label.font = UIFont.preferredFont(forTextStyle: .body)
    label.numberOfLines = 0
    label.textAlignment = .center
    label.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
      label.centerYAnchor.constraint(equalTo: container.centerYAnchor),
      label.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 24),
      label.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -24),
    ])
    window.addSubview(container)
    recordingShieldView = container
  }

  private func hideRecordingShield() {
    recordingShieldView?.removeFromSuperview()
    recordingShieldView = nil
  }

  /// 主动发起一次极短的 Bonjour 浏览探测，确保 iOS 14+ 弹出本地网络授权框并在“设置”中显示开关。
  private func triggerLocalNetworkPermissionOnce() {
    guard !hasTriggeredLocalNetworkProbe else { return }
    hasTriggeredLocalNetworkProbe = true
    let params = NWParameters()
    params.includePeerToPeer = true
    let browser = NWBrowser(
      for: .bonjour(type: "_e2ee._tcp", domain: nil),
      using: params
    )
    browser.stateUpdateHandler = { _ in }
    browser.browseResultsChangedHandler = { _, _ in }
    browser.start(queue: DispatchQueue.global(qos: .utility))
    localNetworkBrowser = browser
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
      self?.localNetworkBrowser?.cancel()
      self?.localNetworkBrowser = nil
    }
  }

  private func showPrivacyOverlay() {
    guard privacyBlurView == nil, let window = self.window else { return }
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    blur.frame = window.bounds
    blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(blur)
    privacyBlurView = blur
  }

  private func hidePrivacyOverlay() {
    privacyBlurView?.removeFromSuperview()
    privacyBlurView = nil
  }
}
