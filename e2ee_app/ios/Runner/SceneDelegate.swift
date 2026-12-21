import Flutter
import Network
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var privacyBlurView: UIVisualEffectView?
  private var localNetworkBrowser: NWBrowser?
  private var hasTriggeredLocalNetworkProbe = false

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    showPrivacyOverlay()
  }

  override func sceneDidEnterBackground(_ scene: UIScene) {
    super.sceneDidEnterBackground(scene)
    showPrivacyOverlay()
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    hidePrivacyOverlay()
    triggerLocalNetworkPermissionOnce()
  }

  /// 主动发起一次极短的 Bonjour 浏览探测，确保 iOS 14+ 弹出本地网络授权框并在“设置”中显示开关。
  /// Dart 的 BSD socket 直连局域网 IP 在部分 iOS 版本上会静默丢包且不弹授权框。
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
