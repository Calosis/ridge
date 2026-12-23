import Flutter
import WidgetKit

/// The Home Screen and Lock Screen widgets, for lib/core/home_widgets.
///
/// Ridge writes the coming days to one file, and RidgeWidgets draws them from
/// that file alone. Neither the account nor its cookies are ever in it.
final class HomeWidgets {
  static let shared = HomeWidgets()

  /// Nil in a build that is signed without the App Group. Dart then hears that
  /// nothing draws widgets here.
  private let store = WidgetStore.shared()
  private let worker = DispatchQueue(label: "ridge.widgets", qos: .utility)
  private var channel: FlutterMethodChannel?

  func attach(_ messenger: FlutterBinaryMessenger) {
    guard let store = store else { return }

    let channel = FlutterMethodChannel(name: "ridge/widgets", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [worker] call, result in
      switch call.method {
      case "read":
        worker.async {
          let answer = HomeWidgets.answer {
            let saved = try store.read()
            var values: [String: Any] = ["epoch": saved.epoch]
            values["document"] = saved.document.flatMap { String(data: $0, encoding: .utf8) }
            return values
          }
          DispatchQueue.main.async { result(answer) }
        }
      case "publish":
        let args = call.arguments as? [String: Any]
        guard let epoch = args?["epoch"] as? Int, let document = args?["document"] as? String else {
          result(false)
          return
        }
        worker.async {
          let answer = HomeWidgets.answer { try HomeWidgets.publish(store, epoch, document) }
          DispatchQueue.main.async { result(answer) }
        }
      case "canAdd":
        // iOS has no question for it. Ridge explains how to add one instead.
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func answer(_ work: () throws -> Any) -> Any {
    do {
      return try work()
    } catch {
      return FlutterError(code: "storage", message: "The widgets could not be written", details: nil)
    }
  }

  private static func publish(_ store: WidgetStore, _ epoch: Int, _ text: String) throws -> Bool {
    let old = WidgetSnapshot(try store.read().document)
    let document = Data(text.utf8)
    guard try store.publish(epoch: epoch, document: document) else { return false }

    // iOS draws a widget again only so often in a day.
    let changed = WidgetSchedule.changed(from: old, to: WidgetSnapshot(document), at: Date())
    for kind in changed { WidgetCenter.shared.reloadTimelines(ofKind: kind.rawValue) }
    return true
  }

  /// The account signed out. What the widgets know is gone when this returns.
  /// Call it on the main thread. It never fails, because the rest of the
  /// sign-out comes after it.
  func clear() {
    guard let store = store else { return }
    let epoch = store.clear()
    WidgetCenter.shared.reloadAllTimelines()
    channel?.invokeMethod("cleared", arguments: epoch)
  }
}
