import Foundation

/// The one file the widgets are drawn from. It stays on this iPhone: only Ridge
/// and its widgets can open the folder, and it is left out of backups.
///
/// The first line counts sign-outs. A snapshot that was started before the last
/// one is refused, so a late write cannot bring back somebody's timetable.
final class WidgetStore {
  static let group = "group.za.ridge"

  struct Saved: Equatable {
    let epoch: Int
    let document: Data?
  }

  enum Failure: Error {
    /// The iPhone has not been unlocked since it was switched on.
    case locked
  }

  private let folder: URL
  private let lock = NSLock()
  private var file: URL { folder.appendingPathComponent("home_widgets") }

  init(folder: URL) {
    self.folder = folder
  }

  /// Nil when this build of Ridge does not belong to the App Group. There are
  /// no widgets then.
  static func shared() -> WidgetStore? {
    #if os(iOS)
      return FileManager.default
        .containerURL(forSecurityApplicationGroupIdentifier: group)
        .map { WidgetStore(folder: $0.appendingPathComponent("Library/HomeWidgets", isDirectory: true)) }
    #else
      return nil
    #endif
  }

  func read() throws -> Saved {
    lock.lock()
    defer { lock.unlock() }
    return try saved()
  }

  private func saved() throws -> Saved {
    let data: Data
    do {
      data = try Data(contentsOf: file)
    } catch let error as CocoaError where error.code == .fileReadNoPermission {
      throw Failure.locked
    } catch {
      return Saved(epoch: 0, document: nil)
    }
    let line = data.prefix { $0 != UInt8(ascii: "\n") }
    guard let text = String(data: line, encoding: .utf8), let epoch = Int(text) else {
      return Saved(epoch: 0, document: nil)
    }
    let document = data.dropFirst(line.count + 1)
    return Saved(epoch: epoch, document: document.isEmpty ? nil : Data(document))
  }

  /// False when somebody has signed out since `epoch`.
  func publish(epoch: Int, document: Data) throws -> Bool {
    lock.lock()
    defer { lock.unlock() }
    guard try saved().epoch == epoch else { return false }
    try write(epoch, document)
    return true
  }

  /// What the widgets know is gone when this returns. It never throws, because
  /// the rest of a sign-out comes after it.
  func clear() -> Int {
    lock.lock()
    defer { lock.unlock() }
    let epoch = ((try? saved())?.epoch ?? 0) + 1
    do {
      try write(epoch, Data())
    } catch {
      // Out of space, perhaps. It must be gone all the same.
      try? FileManager.default.removeItem(at: file)
    }
    return epoch
  }

  /// Whole or not at all: a phone can switch off at any moment.
  private func write(_ epoch: Int, _ document: Data) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var options: Data.WritingOptions = .atomic
    #if os(iOS)
      var place = folder
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try place.setResourceValues(values)
      // A widget is drawn while the iPhone is locked too.
      options.insert(.completeFileProtectionUntilFirstUserAuthentication)
    #endif
    var data = Data("\(epoch)\n".utf8)
    data.append(document)
    try data.write(to: file, options: options)
  }
}
