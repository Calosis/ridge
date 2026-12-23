import Flutter
import UIKit

/// Taps from outside the app, on a widget, as `ridge://open/…` links.
/// lib/app/ridge_links.dart decides what they open.
final class RidgeLinks {
  static let shared = RidgeLinks()

  /// RidgePlace in ridge_links.dart. Any app or web page can send a link, so
  /// nothing else gets through. A link only ever opens a page.
  static let places: Set<String> = [
    "today", "schedule", "amathuba", "hub", "campus", "jammie", "exams", "mail", "notices",
  ]

  private var channel: FlutterMethodChannel?
  private var pending: String?

  /// Dart has asked for the first link, so later ones go straight to it.
  private var listening = false

  func attach(_ messenger: FlutterBinaryMessenger) {
    listening = false
    let channel = FlutterMethodChannel(name: "ridge/links", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "initialLink", let self = self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.listening = true
      result(self.pending)
      self.pending = nil
    }
  }

  /// Whether one of `contexts` was a link of Ridge's own.
  @discardableResult
  func open(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard let url = contexts.map(\.url).first(where: RidgeLinks.known) else { return false }
    if listening {
      channel?.invokeMethod("openLink", arguments: url.absoluteString)
    } else {
      pending = url.absoluteString
    }
    return true
  }

  private static func known(_ url: URL) -> Bool {
    url.scheme == "ridge" && url.host == "open" && url.pathComponents.count == 2
      && places.contains(url.lastPathComponent) && url.absoluteString.utf8.count <= 1000
  }
}
