import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.calmdaily.mizan/launcher_icon",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "getCurrentLauncherIcon":
          let name = UIApplication.shared.alternateIconName
          if let name = name, name.hasPrefix("AppIcon-") {
            result(String(name.dropFirst("AppIcon-".count)))
          } else {
            result("mizan")
          }
        case "setLauncherIcon":
          guard UIApplication.shared.supportsAlternateIcons else {
            result(false)
            return
          }
          let args = call.arguments as? [String: Any]
          let themeKey = args?["themeKey"] as? String ?? "mizan"
          let iconName: String? = (themeKey == "mizan") ? nil : "AppIcon-\(themeKey)"
          UIApplication.shared.setAlternateIconName(iconName) { error in
            result(error == nil)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
