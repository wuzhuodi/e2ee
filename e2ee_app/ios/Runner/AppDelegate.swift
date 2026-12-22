import Flutter
import LocalAuthentication
import Security
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let biometricService = "com.example.e2ee_app.biometric_key"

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
    }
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
            let secretData = Data(base64Encoded: plaintextB64) else {
        result(FlutterError(code: "INVALID_ARGS", message: "参数缺失或格式错误", details: nil))
        return
      }
      let reason = (args["reason"] as? String) ?? "验证面容/触控 ID 以启用生物解锁"
      let ctx = LAContext()
      ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { [weak self] ok, evalError in
        guard let self = self else { return }
        if !ok {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "AUTH_FAILED",
              message: evalError?.localizedDescription ?? "生物验证未通过",
              details: nil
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
              message: "写入 Keychain 失败 (OSStatus=\(status))",
              details: nil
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
          if status == errSecSuccess, let data = item as? Data {
            result(data.base64EncodedString())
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
              code: "KEY_INVALIDATED",
              message: "读取硬件保护密钥失败 (OSStatus=\(status))",
              details: nil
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
