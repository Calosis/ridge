import Flutter
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var mailSaveResult: FlutterResult?
  private var mailSaveURL: URL?
  private var mailPicker: UIDocumentPickerViewController?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "ridge/session",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { call, result in
      let store = WKWebsiteDataStore.default()
      switch call.method {
      case "shareRidge":
        let message = call.arguments as? String ?? "Ridge — your UCT campus companion."
        let share = UIActivityViewController(activityItems: [message], applicationActivities: nil)
        var presenter = self.window?.rootViewController
        while let presented = presenter?.presentedViewController { presenter = presented }
        share.popoverPresentationController?.sourceView = presenter?.view
        presenter?.present(share, animated: true)
        result(nil)
      case "portalCookies", "examCookies":
        let isExam = call.method == "examCookies"
        let path = isExam ? "/StudentTimeTable_List.aspx" : ((call.arguments as? [String: Any])?["path"] as? String ?? "/")
        guard path.hasPrefix("/"), !path.hasPrefix("//"), !path.contains("://") else {
          result(FlutterError(code: "path", message: "Invalid portal path", details: nil))
          return
        }
        store.httpCookieStore.getAllCookies { cookies in
          let host = isExam ? "examtimetable.uct.ac.za" : "uct.ombiel.co.uk"
          let matches = cookies.filter { cookie in
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return (host == domain || host.hasSuffix("." + domain)) && path.hasPrefix(cookie.path) && (cookie.expiresDate == nil || cookie.expiresDate! > Date())
          }
          result(matches.map { "\($0.name)=\($0.value)" }.joined(separator: "; "))
        }
      case "storePortalCookies":
        let args = call.arguments as? [String: Any]
        let path = args?["path"] as? String ?? "/"
        guard path.hasPrefix("/"), !path.hasPrefix("//"), !path.contains("://"), let url = URL(string: "https://uct.ombiel.co.uk" + path) else {
          result(FlutterError(code: "path", message: "Invalid portal path", details: nil))
          return
        }
        let group = DispatchGroup()
        for value in args?["cookies"] as? [String] ?? [] {
          for cookie in HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": value], for: url) {
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard url.host == domain || url.host?.hasSuffix("." + domain) == true else { continue }
            group.enter()
            store.httpCookieStore.setCookie(cookie) { group.leave() }
          }
        }
        group.notify(queue: .main) { result(nil) }
      case "saveMailAttachment":
        guard self.mailSaveResult == nil else {
          result(FlutterError(code: "busy", message: "Another save is already open", details: nil))
          return
        }
        let args = call.arguments as? [String: Any]
        guard let bytes = args?["bytes"] as? FlutterStandardTypedData, bytes.data.count <= 50 * 1024 * 1024 else {
          result(FlutterError(code: "file", message: "Attachment unavailable", details: nil))
          return
        }
        let name = (args?["name"] as? String ?? "attachment").replacingOccurrences(of: "/", with: "_")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          let url = directory.appendingPathComponent(name)
          try bytes.data.write(to: url, options: .atomic)
          let picker: UIDocumentPickerViewController
          if #available(iOS 14.0, *) { picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true) }
          else { picker = UIDocumentPickerViewController(url: url, in: .exportToService) }
          picker.delegate = self
          var presenter = self.window?.rootViewController
          while let presented = presenter?.presentedViewController { presenter = presented }
          guard let presenter = presenter else {
            try? FileManager.default.removeItem(at: directory)
            result(FlutterError(code: "save", message: "File picker unavailable", details: nil))
            return
          }
          self.mailSaveURL = url
          self.mailSaveResult = result
          self.mailPicker = picker
          presenter.present(picker, animated: true)
        } catch {
          try? FileManager.default.removeItem(at: directory)
          result(FlutterError(code: "save", message: "The attachment could not be saved", details: nil))
        }
      case "clearPortalSession":
        self.mailPicker?.dismiss(animated: true)
        self.finishMailSave(false)
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { result(nil) }
      case "initialStudentArea":
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func finishMailSave(_ saved: Bool) {
    if let url = mailSaveURL { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let result = mailSaveResult
    mailSaveResult = nil
    mailSaveURL = nil
    mailPicker = nil
    result?(saved)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishMailSave(false)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    finishMailSave(!urls.isEmpty)
  }
}
