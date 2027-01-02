import Flutter
import LocalAuthentication
import Security
import UIKit
import UserNotifications

private final class FileExportCoordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
  private var onFinish: ((Bool) -> Void)?
  weak var picker: UIDocumentPickerViewController?

  init(onFinish: @escaping (Bool) -> Void) {
    self.onFinish = onFinish
  }

  /// 若极端情况下承载 picker 的控制器已被销毁而未触发任何 delegate，允许回收替换避免永久 BUSY。
  var isStale: Bool {
    guard let p = picker else { return true }
    return p.presentingViewController == nil && !p.isBeingPresented
  }

  func finish(_ saved: Bool) {
    guard let cb = onFinish else { return }
    onFinish = nil
    cb(saved)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finish(true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(false)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(false)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let biometricService = "com.example.e2ee_app.biometric_key"
  private var screenSecurityChannel: FlutterMethodChannel?
  private var activeFileExport: FileExportCoordinator?

  func notifyScreenRecordingChanged(_ active: Bool) {
    DispatchQueue.main.async { [weak self] in
      self?.screenSecurityChannel?.invokeMethod("onScreenRecordingChanged", arguments: active)
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    cleanupStaleExportStaging()
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BiometricKeyChannel") {
      let channel = FlutterMethodChannel(
        name: "com.example.e2ee_app/biometric_key",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleBiometricKeyCall(call, result: result)
      }
      let screenChannel = FlutterMethodChannel(
        name: "io.github.wuzhuodi.e2ee/screen_security",
        binaryMessenger: registrar.messenger()
      )
      self.screenSecurityChannel = screenChannel
      screenChannel.setMethodCallHandler { call, result in
        switch call.method {
        case "applyScreenSecurity":
          let args = call.arguments as? [String: Any]
          let ss = (args?["preventScreenshot"] as? Bool) ?? true
          let sr = (args?["preventScreenRecording"] as? Bool) ?? true
          DispatchQueue.main.async {
            for scene in UIApplication.shared.connectedScenes {
              if let sd = scene.delegate as? SceneDelegate {
                sd.updateScreenSecurity(preventScreenshot: ss, preventScreenRecording: sr)
              }
            }
            result(true)
          }
        case "getScreenRecordingState":
          DispatchQueue.main.async {
            result(UIScreen.main.isCaptured)
          }
        case "setRecordingOverlayMessage":
          let msg: String?
          if let args = call.arguments as? [String: Any] {
            msg = args["message"] as? String
          } else {
            msg = call.arguments as? String
          }
          DispatchQueue.main.async {
            if let text = msg, !text.isEmpty {
              for scene in UIApplication.shared.connectedScenes {
                if let sd = scene.delegate as? SceneDelegate {
                  sd.updateRecordingOverlayMessage(text)
                }
              }
            }
            result(true)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
      let exportChannel = FlutterMethodChannel(
        name: "io.github.wuzhuodi.e2ee/file_export",
        binaryMessenger: registrar.messenger()
      )
      exportChannel.setMethodCallHandler { [weak self] call, result in
        guard call.method == "saveFileFromPath" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let self = self,
              let args = call.arguments as? [String: Any],
              let sourcePath = args["sourcePath"] as? String,
              let resolved = self.resolveAllowedExportURL(rawPath: sourcePath) else {
          result(FlutterError(code: "INVALID_ARGS", message: "待导出的源文件不存在或不在允许的临时目录中", details: nil))
          return
        }
        let requestedFileName = args["fileName"] as? String
        DispatchQueue.main.async {
          if let existing = self.activeFileExport {
            if existing.isStale {
              existing.finish(false)
            } else {
              result(FlutterError(code: "BUSY", message: "当前已有正在进行的文件导出操作", details: nil))
              return
            }
          }
          guard let presenter = self.topViewController(),
                presenter.presentedViewController == nil,
                !presenter.isBeingDismissed else {
            result(FlutterError(code: "NO_VIEW", message: "无法展示系统文件导出界面，请稍后重试", details: nil))
            return
          }
          let safeName = self.sanitizeExportFileName(requestedFileName)
          guard let staged = self.stageFileForExport(
            sourceUrl: resolved.fileUrl,
            fileName: safeName
          ) else {
            result(FlutterError(code: "IO_ERROR", message: "无法准备安全导出文件，请重试", details: nil))
            return
          }
          let exportUrl = staged.exportUrl
          let stagingDir = staged.stagingDir
          let picker = UIDocumentPickerViewController(forExporting: [exportUrl], asCopy: true)
          let coordinator = FileExportCoordinator { [weak self] saved in
            try? FileManager.default.removeItem(at: stagingDir)
            self?.activeFileExport = nil
            result(saved)
          }
          coordinator.picker = picker
          self.activeFileExport = coordinator
          picker.delegate = coordinator
          picker.presentationController?.delegate = coordinator
          picker.shouldShowFileExtensions = true
          if let popover = picker.popoverPresentationController {
            popover.sourceView = presenter.view
            let bounds = presenter.view.bounds
            popover.sourceRect = CGRect(x: bounds.midX, y: bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
          }
          presenter.present(picker, animated: true, completion: nil)
        }
      }
    }
  }

  /// 校验待导出文件必须位于应用专属临时预览目录（同时兼容 path_provider 的 Caches/e2ee_preview 与 tmp/e2ee_preview）。
  private func resolveAllowedExportURL(rawPath: String) -> (fileUrl: URL, previewDir: URL)? {
    let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let fm = FileManager.default
    var allowedRoots: [URL] = []
    if let cachesDir = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
      allowedRoots.append(
        cachesDir.appendingPathComponent("e2ee_preview", isDirectory: true)
          .resolvingSymlinksInPath()
          .standardizedFileURL
      )
    }
    allowedRoots.append(
      fm.temporaryDirectory.appendingPathComponent("e2ee_preview", isDirectory: true)
        .resolvingSymlinksInPath()
        .standardizedFileURL
    )
    let candidate = URL(fileURLWithPath: trimmed)
      .resolvingSymlinksInPath()
      .standardizedFileURL
    var isDir: ObjCBool = false
    guard fm.fileExists(atPath: candidate.path, isDirectory: &isDir), !isDir.boolValue else {
      return nil
    }
    for root in allowedRoots {
      let prefix = root.path.hasSuffix("/") ? root.path : (root.path + "/")
      if candidate.path.hasPrefix(prefix) {
        return (candidate, root)
      }
    }
    return nil
  }

  private func sanitizeExportFileName(_ rawName: String?) -> String {
    let trimmed = (rawName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let base = (trimmed as NSString).lastPathComponent
    var cleaned = base
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "\\", with: "_")
      .replacingOccurrences(of: "\0", with: "_")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    while cleaned.hasPrefix(".") {
      cleaned.removeFirst()
    }
    if cleaned.isEmpty {
      return "attachment.bin"
    }
    if cleaned.count > 120 {
      let ext = (cleaned as NSString).pathExtension
      let stem = (cleaned as NSString).deletingPathExtension
      if !ext.isEmpty && ext.count <= 16 {
        let maxStem = max(1, 120 - ext.count - 1)
        cleaned = String(stem.prefix(maxStem)) + "." + ext
      } else {
        cleaned = String(cleaned.prefix(120))
      }
    }
    return cleaned
  }

  private func exportStagingRootDir() -> URL {
    let fm = FileManager.default
    let base = fm.urls(for: .cachesDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
    return base.appendingPathComponent("e2ee_export_staging", isDirectory: true)
  }

  /// 清扫超过 1 小时的陈旧导出暂存目录（独立于 e2ee_preview，避免锁屏 purgeAll 误删正在导出的文件）。
  private func cleanupStaleExportStaging() {
    let fm = FileManager.default
    let root = exportStagingRootDir()
    guard let entries = try? fm.contentsOfDirectory(
      at: root,
      includingPropertiesForKeys: [.contentModificationDateKey],
      options: [.skipsHiddenFiles]
    ) else { return }
    let cutoff = Date().addingTimeInterval(-3600)
    for url in entries {
      let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey])
      if let mtime = vals?.contentModificationDate, mtime < cutoff {
        try? fm.removeItem(at: url)
      }
    }
  }

  private func stageFileForExport(sourceUrl: URL, fileName: String) -> (exportUrl: URL, stagingDir: URL)? {
    let fm = FileManager.default
    cleanupStaleExportStaging()
    let stagingDir = exportStagingRootDir()
      .appendingPathComponent("export_\(UUID().uuidString)", isDirectory: true)
    let exportUrl = stagingDir.appendingPathComponent(fileName, isDirectory: false)
    do {
      try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true, attributes: nil)
      do {
        try fm.linkItem(at: sourceUrl, to: exportUrl)
      } catch {
        try fm.copyItem(at: sourceUrl, to: exportUrl)
      }
      return (exportUrl, stagingDir)
    } catch {
      try? fm.removeItem(at: stagingDir)
      return nil
    }
  }

  private func topViewController() -> UIViewController? {
    let windowScenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
    let activeScene = windowScenes.first { $0.activationState == .foregroundActive }
      ?? windowScenes.first { $0.activationState == .foregroundInactive }
      ?? windowScenes.first
    let targetWindow = activeScene?.windows.first { $0.isKeyWindow }
      ?? activeScene?.windows.first { !$0.isHidden }
      ?? activeScene?.windows.first
    var top = targetWindow?.rootViewController
    while let presented = top?.presentedViewController {
      if presented.isBeingDismissed {
        break
      }
      top = presented
    }
    return top
  }

  private func handleBiometricKeyCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isHardwareKeySupported":
      let ctx = LAContext()
      var error: NSError?
      let supported = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
      result(supported)

    case "wrapWithBiometric":
      guard let args = call.arguments as? [String: Any],
            let alias = args["alias"] as? String, !alias.isEmpty,
            let plaintextB64 = args["plaintext"] as? String,
            var secretData = Data(base64Encoded: plaintextB64) else {
        result(FlutterError(code: "INVALID_ARGS", message: "参数缺失或格式错误", details: nil))
        return
      }
      let reason = (args["reason"] as? String) ?? "验证面容/触控 ID 以启用生物解锁"
      let ctx = LAContext()
      ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { [weak self] ok, evalError in
        defer {
          secretData.resetBytes(in: 0..<secretData.count)
        }
        guard let self = self else {
          DispatchQueue.main.async {
            result(FlutterError(code: "CANCELLED", message: "应用上下文已释放", details: nil))
          }
          return
        }
        if !ok {
          let laCode = (evalError as? LAError)?.code
          let errCode: String
          let errMsg: String
          switch laCode {
          case .userCancel, .appCancel, .systemCancel:
            errCode = "AUTH_CANCELED"
            errMsg = "已取消生物验证，未启用"
          case .biometryLockout:
            errCode = "AUTH_LOCKOUT"
            errMsg = "生物验证失败次数过多已暂时锁定，请稍后再试"
          default:
            errCode = "AUTH_FAILED"
            errMsg = "生物验证未通过，未启用"
          }
          DispatchQueue.main.async {
            result(FlutterError(
              code: errCode,
              message: errMsg,
              details: evalError?.localizedDescription
            ))
          }
          return
        }
        var cfError: Unmanaged<CFError>?
        guard let accessControl = SecAccessControlCreateWithFlags(
          kCFAllocatorDefault,
          kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
          .biometryCurrentSet,
          &cfError
        ) else {
          DispatchQueue.main.async {
            result(FlutterError(code: "KEY_ERROR", message: "无法创建 Keychain 生物访问控制策略", details: nil))
          }
          return
        }
        self.deleteKeychainItem(alias: alias)
        let addQuery: [String: Any] = [
          kSecClass as String: kSecClassGenericPassword,
          kSecAttrService as String: self.biometricService,
          kSecAttrAccount as String: alias,
          kSecValueData as String: secretData,
          kSecAttrAccessControl as String: accessControl
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        DispatchQueue.main.async {
          if status == errSecSuccess {
            result(["storedInKeychain": true])
          } else {
            result(FlutterError(
              code: "KEY_ERROR",
              message: "保存生物验证密钥失败，请重试",
              details: "OSStatus=\(status)"
            ))
          }
        }
      }

    case "unwrapWithBiometric":
      guard let args = call.arguments as? [String: Any],
            let alias = args["alias"] as? String, !alias.isEmpty else {
        result(FlutterError(code: "INVALID_ARGS", message: "参数缺失", details: nil))
        return
      }
      let reason = (args["reason"] as? String) ?? "验证面容/触控 ID 以解锁本地加密数据"
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        guard let self = self else {
          DispatchQueue.main.async {
            result(FlutterError(code: "CANCELLED", message: "应用上下文已释放", details: nil))
          }
          return
        }
        let ctx = LAContext()
        ctx.localizedReason = reason
        let query: [String: Any] = [
          kSecClass as String: kSecClassGenericPassword,
          kSecAttrService as String: self.biometricService,
          kSecAttrAccount as String: alias,
          kSecReturnData as String: true,
          kSecMatchLimit as String: kSecMatchLimitOne,
          kSecUseAuthenticationContext as String: ctx
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        DispatchQueue.main.async {
          if status == errSecSuccess, var data = item as? Data {
            let encoded = data.base64EncodedString()
            data.resetBytes(in: 0..<data.count)
            result(encoded)
          } else if status == errSecItemNotFound {
            // .biometryCurrentSet 会在指纹/面容集合变更后由系统自动使该 Keychain 项失效
            result(FlutterError(
              code: "KEY_INVALIDATED",
              message: "检测到设备生物特征变更，生物解锁密钥已自动失效",
              details: nil
            ))
          } else if status == errSecUserCanceled {
            result(FlutterError(code: "AUTH_CANCELED", message: "已取消生物验证", details: nil))
          } else if status == errSecAuthFailed || status == errSecInteractionNotAllowed {
            result(FlutterError(code: "AUTH_FAILED", message: "生物验证未通过或已取消", details: nil))
          } else {
            result(FlutterError(
              code: "CRYPTO_ERROR",
              message: "读取生物验证密钥失败，请重试或使用本地主密码解锁",
              details: "OSStatus=\(status)"
            ))
          }
        }
      }

    case "deleteKey":
      if let args = call.arguments as? [String: Any],
         let alias = args["alias"] as? String, !alias.isEmpty {
        deleteKeychainItem(alias: alias)
      }
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func deleteKeychainItem(alias: String) {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: biometricService,
      kSecAttrAccount as String: alias
    ]
    SecItemDelete(query as CFDictionary)
  }
}
