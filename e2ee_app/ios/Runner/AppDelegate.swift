import Flutter
import LocalAuthentication
import Security
import UIKit
import UserNotifications

private final class FileExportCoordinator: NSObject, UIDocumentPickerDelegate {
  private var onFinish: ((Bool) -> Void)?

  init(onFinish: @escaping (Bool) -> Void) {
    self.onFinish = onFinish
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let cb = onFinish
    onFinish = nil
    cb?(true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let cb = onFinish
    onFinish = nil
    cb?(false)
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
              FileManager.default.fileExists(atPath: sourcePath) else {
          result(FlutterError(code: "INVALID_ARGS", message: "待导出的源文件不存在", details: nil))
          return
        }
        DispatchQueue.main.async {
          if self.activeFileExport != nil {
            result(FlutterError(code: "BUSY", message: "当前已有正在进行的文件导出操作", details: nil))
            return
          }
          guard let presenter = self.topViewController() else {
            result(FlutterError(code: "NO_VIEW", message: "无法展示系统文件导出界面", details: nil))
            return
          }
          let fileUrl = URL(fileURLWithPath: sourcePath)
          let picker: UIDocumentPickerViewController
          if #available(iOS 14.0, *) {
            picker = UIDocumentPickerViewController(forExporting: [fileUrl], asCopy: true)
          } else {
            picker = UIDocumentPickerViewController(url: fileUrl, in: .exportToService)
          }
          let coordinator = FileExportCoordinator { [weak self] saved in
            self?.activeFileExport = nil
            result(saved)
          }
          self.activeFileExport = coordinator
          picker.delegate = coordinator
          picker.shouldShowFileExtensions = true
          presenter.present(picker, animated: true, completion: nil)
        }
      }
    }
  }

  private func topViewController() -> UIViewController? {
    let keyWindow = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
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
        guard let self = self else { return }
        if !ok {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "AUTH_FAILED",
              message: "生物验证未通过或已取消",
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
        guard let self = self else { return }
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
          } else if status == errSecUserCanceled || status == errSecAuthFailed || status == errSecInteractionNotAllowed {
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
