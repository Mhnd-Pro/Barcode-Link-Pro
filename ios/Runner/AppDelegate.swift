import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    application.isIdleTimerDisabled = true
    super.applicationDidBecomeActive(application)
  }

  override func applicationWillResignActive(_ application: UIApplication) {
    application.isIdleTimerDisabled = false
    super.applicationWillResignActive(application)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "barcode_link/phone_preferences",
      binaryMessenger: engineBridge.engine.binaryMessenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getLastUsedIp":
        result(UserDefaults.standard.string(forKey: "last_used_ip"))
      case "setLastUsedIp":
        guard
          let arguments = call.arguments as? [String: Any],
          let ip = arguments["ip"] as? String,
          !ip.isEmpty
        else {
          result(FlutterError(
            code: "invalid_ip",
            message: "A non-empty IP address is required.",
            details: nil
          ))
          return
        }
        UserDefaults.standard.set(ip, forKey: "last_used_ip")
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
