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

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let controller = engineBridge.applicationRegistrar.messenger()
    FlutterMethodChannel(
      name: "streak_buddy/database_backup",
      binaryMessenger: controller
    ).setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup",
            let arguments = call.arguments as? [String: Any],
            let paths = arguments["paths"] as? [String],
            !paths.isEmpty else {
        result(FlutterError(code: "invalid_arguments", message: nil, details: nil))
        return
      }

      do {
        // Exclude only Drift's database and sidecar files. The Documents
        // directory can hold unrelated app data and must remain backup-eligible.
        for urlValue in paths.map(URL.init(fileURLWithPath:)) where FileManager.default.fileExists(atPath: urlValue.path) {
          var url = urlValue
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try url.setResourceValues(values)
        }
        result(nil)
      } catch {
        result(FlutterError(code: "backup_exclusion_failed", message: error.localizedDescription, details: nil))
      }
    }
  }
}
