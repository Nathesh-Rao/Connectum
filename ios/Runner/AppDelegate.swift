import Flutter
import UIKit
import os.log

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      FlutterMethodChannel(name: "connectum/device", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { call, result in
          switch call.method {
          case "model":
            result(UIDevice.current.model)
          case "appVersion":
            let info = Bundle.main.infoDictionary
            let name = info?["CFBundleShortVersionString"] as? String ?? ""
            let build = info?["CFBundleVersion"] as? String ?? ""
            result("\(name) (\(build))")
          case "openSettings":
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return result(false) }
            UIApplication.shared.open(url)
            result(true)
          case "excludeFromBackup":
            guard let path = call.arguments as? String else { return result(false) }
            var url = URL(fileURLWithPath: path)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            result((try? url.setResourceValues(values)) != nil)
          case "readAppClipInvite":
            do {
              guard let record = try AppClipInviteStore().read() else { return result(nil) }
              result([
                "version": record.version,
                "id": record.id,
                "url": record.url,
                "receivedAtMs": record.receivedAtMs,
              ])
            } catch let error as AppClipInviteError {
              result(FlutterError(code: error.code, message: nil, details: nil))
            } catch {
              result(FlutterError(code: AppClipInviteError.io.code, message: nil, details: nil))
            }
          case "ackAppClipInvite":
            guard let id = call.arguments as? String, !id.isEmpty else {
              return result(FlutterError(code: "bad_arguments", message: nil, details: nil))
            }
            do {
              result(try AppClipInviteStore().acknowledge(id: id))
            } catch let error as AppClipInviteError {
              result(FlutterError(code: error.code, message: nil, details: nil))
            } catch {
              result(FlutterError(code: AppClipInviteError.io.code, message: nil, details: nil))
            }
          default:
            result(FlutterMethodNotImplemented)
          }
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // iOS opens Safari when this returns false for a web activity. app_links
  // reads the link but answers false, so a Connectum invite is answered here.
  override func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([any UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    let isInvite = AppDelegate.isConnectInvite(userActivity)
    let superResult = super.application(
      application, continue: userActivity, restorationHandler: restorationHandler)
    let result = isInvite || superResult
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb {
      os_log(
        "web activity handled: connectInvite=%{public}@ super=%{public}@ returned=%{public}@",
        log: OSLog(subsystem: "app.connectum", category: "deeplink"), type: .info,
        isInvite ? "yes" : "no", superResult ? "yes" : "no", result ? "yes" : "no")
    }
    return result
  }

  private static func isConnectInvite(_ activity: NSUserActivity) -> Bool {
    guard activity.activityType == NSUserActivityTypeBrowsingWeb,
      let url = activity.webpageURL,
      url.scheme?.lowercased() == "https",
      url.host?.lowercased() == "connectum.app"
    else { return false }
    return url.path == "/connect" || url.path.hasPrefix("/connect/")
  }
}
