import Flutter
import GoogleMaps
import Photos
import UIKit
import os.log

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let key = AppDelegate.mapsKey {
      GMSServices.provideAPIKey(key)
    }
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
          case "savePhoto":
            guard let args = call.arguments as? [String: Any],
              let path = args["path"] as? String, let name = args["name"] as? String
            else { return result("failed") }
            AppDelegate.savePhoto(path: path, name: name, result: result)
          case "openPhotos":
            guard let url = URL(string: "photos-redirect://") else { return result(false) }
            UIApplication.shared.open(url) { result($0) }
          case "mapsKeyPresent":
            result(AppDelegate.mapsKey != nil)
          case "mapsAccess":
            result([
              "key": AppDelegate.mapsKey ?? "",
              "bundleId": Bundle.main.bundleIdentifier ?? "",
            ])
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

  // "Save to device" for a picture, with the add-only permission: the app can
  // put it into Photos and can't read the library. Photos copies the file
  // itself.
  private static func savePhoto(path: String, name: String, result: @escaping FlutterResult) {
    func answer(_ value: String) { DispatchQueue.main.async { result(value) } }
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else { return answer("denied") }
      PHPhotoLibrary.shared().performChanges({
        let options = PHAssetResourceCreationOptions()
        options.originalFilename = name
        PHAssetCreationRequest.forAsset()
          .addResource(with: .photo, fileURL: URL(fileURLWithPath: path), options: options)
      }) { isSaved, _ in
        answer(isSaved ? "saved" : "failed")
      }
    }
  }

  // From ios/Flutter/Maps.xcconfig (git-ignored) through Info.plist. A map
  // view without a key throws, so Dart asks before it builds one.
  private static var mapsKey: String? {
    let key = (Bundle.main.object(forInfoDictionaryKey: "GoogleMapsApiKey") as? String ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return key.isEmpty || key.hasPrefix("$(") ? nil : key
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
