import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // الضغط على إشعار والتطبيق مغلق تماماً: نحفظ بياناته حتى يطلبها Flutter
    if let remote = launchOptions?[.remoteNotification] as? [AnyHashable: Any] {
      PushBridge.shared.initial = PushBridge.clean(remote)
    }
    UNUserNotificationCenter.current().delegate = PushBridge.shared
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PushBridge") {
      PushBridge.shared.attach(registrar)
    }
  }
}

/// جسر إشعارات Apple (APNs) مع Flutter: الإذن، رمز الجهاز، وفتح القسم عند الضغط على الإشعار
final class PushBridge: NSObject, FlutterPlugin, UNUserNotificationCenterDelegate {
  static let shared = PushBridge()

  private var channel: FlutterMethodChannel?
  var initial: [String: Any]?
  private var lastToken: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    shared.attach(registrar)
  }

  func attach(_ registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "com.topadstore.admin/push", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { [weak self] call, result in self?.onCall(call, result: result) }
    channel = ch
    registrar.addApplicationDelegate(self)
  }

  private func onCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPermission":
      UNUserNotificationCenter.current().getNotificationSettings { s in
        let v: String
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: v = "granted"
        case .denied: v = "denied"
        case .notDetermined: v = "notDetermined"
        @unknown default: v = "unknown"
        }
        DispatchQueue.main.async { result(v) }
      }
    case "requestPermission":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
        DispatchQueue.main.async {
          if granted { UIApplication.shared.registerForRemoteNotifications() }
          result(granted)
        }
      }
    case "register":
      DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
      if let t = lastToken { send("onToken", ["token": t, "env": PushBridge.apsEnvironment()]) }
      result(nil)
    case "getInitialNotification":
      result(initial)
      initial = nil
    case "setBadge":
      let n = (call.arguments as? [String: Any])?["count"] as? Int ?? 0
      DispatchQueue.main.async {
        if #available(iOS 16.0, *) {
          UNUserNotificationCenter.current().setBadgeCount(n)
        } else {
          UIApplication.shared.applicationIconBadgeNumber = n
        }
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func send(_ method: String, _ args: Any?) {
    DispatchQueue.main.async { self.channel?.invokeMethod(method, arguments: args) }
  }

  // MARK: - رمز الجهاز من APNs

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    lastToken = token
    send("onToken", ["token": token, "env": PushBridge.apsEnvironment()])
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    send("onTokenError", ["error": error.localizedDescription])
  }

  // MARK: - عرض الإشعار والتطبيق مفتوح، والضغط عليه

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    let c = notification.request.content
    send("onForeground", ["title": c.title, "body": c.body, "data": PushBridge.clean(c.userInfo)])
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound, .badge])
    } else {
      completionHandler([.alert, .sound, .badge])
    }
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                              withCompletionHandler completionHandler: @escaping () -> Void) {
    let data = PushBridge.clean(response.notification.request.content.userInfo)
    if channel == nil {
      initial = data
    } else {
      send("onNotificationTap", ["data": data])
    }
    completionHandler()
  }

  /// بيانات الإشعار بدون aps (type, order_id, product_id, review_id ...)
  static func clean(_ info: [AnyHashable: Any]) -> [String: Any] {
    var out: [String: Any] = [:]
    for (k, v) in info {
      guard let key = k as? String, key != "aps" else { continue }
      if let s = v as? String { out[key] = s } else if let n = v as? NSNumber { out[key] = n.stringValue }
    }
    return out
  }

  /// بيئة APNs حسب ملف التوقيع: development = sandbox، وإلا production (TestFlight / App Store / Ad Hoc)
  static func apsEnvironment() -> String {
    #if targetEnvironment(simulator)
    return "sandbox"
    #else
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<plist"),
          let end = text.range(of: "</plist>") else { return "production" }
    let plist = String(text[start.lowerBound..<end.upperBound])
    guard let pdata = plist.data(using: .isoLatin1),
          let obj = try? PropertyListSerialization.propertyList(from: pdata, format: nil) as? [String: Any],
          let ent = obj["Entitlements"] as? [String: Any],
          let env = ent["aps-environment"] as? String else { return "production" }
    return env == "development" ? "sandbox" : "production"
    #endif
  }
}
