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
        let fileManager = FileManager.default
        for (index, path) in paths.enumerated() {
          let url = URL(fileURLWithPath: path)
          if !fileManager.fileExists(atPath: path) {
            // The first path is the dedicated database directory; create it so
            // excluding the directory also covers SQLite sidecars created after
            // the database opens. Non-existent sidecars are covered by the
            // directory exclusion and need no individual resource update.
            if index == 0 {
              try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
              continue
            }
          }
          var target = url
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try target.setResourceValues(values)
        }
        result(nil)
      } catch {
        result(FlutterError(code: "backup_exclusion_failed", message: error.localizedDescription, details: nil))
      }
    }
  }
}
