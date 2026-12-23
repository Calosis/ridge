import Flutter
import PDFKit
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var mailSaveResult: FlutterResult?
  private var mailSaveURL: URL?
  private var mailPicker: UIDocumentPickerViewController?
  private let paper = PaperReader()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlutterMethodChannel(
      name: "ridge/paper",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { [paper] call, result in paper.handle(call, result) }
    HomeWidgets.shared.attach(engineBridge.applicationRegistrar.messenger())
    RidgeLinks.shared.attach(engineBridge.applicationRegistrar.messenger())
    let channel = FlutterMethodChannel(
      name: "ridge/session",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { call, result in
      let store = WKWebsiteDataStore.default()
      switch call.method {
      case "shareRidge":
        let message = call.arguments as? String ?? "Ridge is an app for UCT students."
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
        HomeWidgets.shared.clear()
        self.mailPicker?.dismiss(animated: true)
        self.finishMailSave(false)
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { result(nil) }
      case "clearAmathubaSession":
        // Amathuba, and the service Ridge gets its sign-in from. Cookies that a
        // whole domain shares stay, and with them the UCT sign-in.
        let hosts = ["amathuba.uct.ac.za", "auth.brightspace.com"]
        store.httpCookieStore.getAllCookies { cookies in
          let group = DispatchGroup()
          for cookie in cookies where hosts.contains(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) {
            group.enter()
            store.httpCookieStore.delete(cookie) { group.leave() }
          }
          group.notify(queue: .main) {
            store.httpCookieStore.getAllCookies { cookies in
              // Where a sign-in may be left. At UCT only Amathuba's own cookies count.
              result(hosts.filter { host in
                cookies.contains { cookie in
                  let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                  return (host == domain || host.hasSuffix("." + domain))
                    && (!host.hasSuffix(".uct.ac.za") || cookie.name.lowercased().hasPrefix("d2l"))
                }
              })
            }
          }
        }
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

/// Draws PDFs with the iPhone's own reader, for lib/core/paper_reader.dart.
final class PaperReader {
  private var papers: [Int: PDFDocument] = [:]
  private var last = 0
  private let queue = DispatchQueue(label: "ridge.paper", qos: .userInitiated)

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    queue.async {
      let answer = self.answer(call.method, args)
      DispatchQueue.main.async { result(answer) }
    }
  }

  private func refuse(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }

  private func answer(_ method: String, _ args: [String: Any]) -> Any? {
    let id = args["id"] as? Int ?? 0
    if method == "open" { return open(args) }
    if method == "close" {
      papers[id] = nil
      return nil
    }
    guard let paper = papers[id] else { return refuse("gone") }
    switch method {
    case "sizes":
      return sizes(paper, from: args["from"] as? Int ?? 0)
    case "draw":
      return draw(paper, args) ?? refuse("broken")
    case "words":
      return paper.page(at: args["page"] as? Int ?? 0)?.string.map { String($0.prefix(8000)) }
    default:
      return FlutterMethodNotImplemented
    }
  }

  private func open(_ args: [String: Any]) -> Any {
    guard let bytes = args["bytes"] as? FlutterStandardTypedData,
      let paper = PDFDocument(data: bytes.data)
    else { return refuse("broken") }
    if paper.isLocked {
      guard let password = args["password"] as? String else { return refuse("locked") }
      if !paper.unlock(withPassword: password) { return refuse("password") }
    }
    guard paper.pageCount > 0 else { return refuse("broken") }
    last += 1
    papers[last] = paper
    return ["id": last, "count": paper.pageCount, "sizes": sizes(paper, from: 0)]
  }

  /// Width and height of a page as it is read, which may be turned.
  private func size(_ page: PDFPage) -> CGSize {
    let box = page.bounds(for: .cropBox).size
    return page.rotation % 180 == 0 ? box : CGSize(width: box.height, height: box.width)
  }

  private func sizes(_ paper: PDFDocument, from: Int) -> [Double] {
    (from..<max(from, min(from + 24, paper.pageCount))).flatMap { index -> [Double] in
      let size = paper.page(at: index).map(self.size) ?? CGSize(width: 595, height: 842)
      return [Double(size.width), Double(size.height)]
    }
  }

  private func draw(_ paper: PDFDocument, _ args: [String: Any]) -> FlutterStandardTypedData? {
    guard let page = paper.page(at: args["page"] as? Int ?? 0),
      let width = args["width"] as? Int, let height = args["height"] as? Int,
      width > 0, height > 0, width * height <= 16_000_000,
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    let scale = args["scale"] as? Double ?? 1
    let left = args["left"] as? Double ?? 0
    let top = args["top"] as? Double ?? 0
    context.setFillColor(UIColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    // A PDF counts from the bottom, Ridge from the top.
    context.translateBy(x: -left, y: Double(height) + top - Double(size(page).height) * scale)
    context.scaleBy(x: scale, y: scale)
    page.draw(with: .cropBox, to: context)
    guard let pixels = context.data else { return nil }
    return FlutterStandardTypedData(bytes: Data(bytes: pixels, count: width * height * 4))
  }
}
