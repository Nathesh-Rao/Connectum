import Foundation

// The shared pending-invite record in the App Group container. Compiled by the
// Runner target and by the App Clip target (add this one file to both): the
// Clip writes, the app reads and acknowledges. No UIKit, no Flutter.
//
// The record is one JSON file: {"version":1,"id":"...","url":"https://...",
// "receivedAtMs":0}. Never log it: the URL is the invite.

struct AppClipInviteRecord: Codable, Equatable {
  var version: Int
  var id: String
  var url: String
  var receivedAtMs: Int64
}

enum AppClipInviteError: Error {
  /// No App Group id in Info.plist, or the container is unavailable.
  case notConfigured
  /// The file exists but is not a valid record.
  case corrupt
  /// Reading, writing or locking failed.
  case io

  var code: String {
    switch self {
    case .notConfigured: return "not_configured"
    case .corrupt: return "corrupt_record"
    case .io: return "io_failed"
    }
  }
}

final class AppClipInviteStore {
  /// Info.plist key holding the App Group id (the same value in the app and
  /// in the Clip). Empty or an unexpanded `$(...)` counts as not configured.
  static let infoPlistKey = "ConnectumAppGroupId"
  static let currentVersion = 1

  private static let fileName = "connectum_app_clip_invite.json"
  private static let lockName = "connectum_app_clip_invite.lock"
  // Serializes threads of this process; flock serializes the app and the Clip.
  private static let threadLock = NSLock()

  private let groupId: String?

  init(groupId: String?) {
    self.groupId = groupId
  }

  convenience init(bundle: Bundle = .main) {
    let raw = (bundle.object(forInfoDictionaryKey: AppClipInviteStore.infoPlistKey) as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let isUsable = raw != nil && !raw!.isEmpty && !raw!.hasPrefix("$(")
    self.init(groupId: isUsable ? raw : nil)
  }

  /// The pending record, or nil when there is none. Reading never removes it.
  func read() throws -> AppClipInviteRecord? {
    return try locked { directory in
      let file = directory.appendingPathComponent(AppClipInviteStore.fileName)
      guard FileManager.default.fileExists(atPath: file.path) else { return nil }
      guard let data = try? Data(contentsOf: file) else { throw AppClipInviteError.io }
      guard let record = try? JSONDecoder().decode(AppClipInviteRecord.self, from: data) else {
        throw AppClipInviteError.corrupt
      }
      return record
    }
  }

  /// Replaces any older record (a newer invocation wins). Atomic.
  func write(_ record: AppClipInviteRecord) throws {
    try locked { directory in
      let file = directory.appendingPathComponent(AppClipInviteStore.fileName)
      guard let data = try? JSONEncoder().encode(record) else { throw AppClipInviteError.io }
      do {
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      } catch {
        throw AppClipInviteError.io
      }
    }
  }

  /// Removes the record only when its id is exactly [id]. True when it was
  /// removed; false when none matched (a newer record stays, repeats are fine).
  /// A corrupt file matches no id, so it stays until the Clip writes a new record.
  func acknowledge(id: String) throws -> Bool {
    return try locked { directory in
      let file = directory.appendingPathComponent(AppClipInviteStore.fileName)
      guard FileManager.default.fileExists(atPath: file.path) else { return false }
      guard let data = try? Data(contentsOf: file) else { throw AppClipInviteError.io }
      guard let record = try? JSONDecoder().decode(AppClipInviteRecord.self, from: data),
        record.id == id
      else { return false }
      do {
        try FileManager.default.removeItem(at: file)
      } catch {
        throw AppClipInviteError.io
      }
      return true
    }
  }

  private func locked<T>(_ body: (URL) throws -> T) throws -> T {
    guard let groupId = groupId,
      let directory = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: groupId)
    else { throw AppClipInviteError.notConfigured }

    AppClipInviteStore.threadLock.lock()
    defer { AppClipInviteStore.threadLock.unlock() }

    let lockPath = directory.appendingPathComponent(AppClipInviteStore.lockName).path
    let descriptor = open(lockPath, O_CREAT | O_RDWR, 0o600)
    guard descriptor >= 0 else { throw AppClipInviteError.io }
    defer { close(descriptor) }
    guard flock(descriptor, LOCK_EX) == 0 else { throw AppClipInviteError.io }
    defer { flock(descriptor, LOCK_UN) }

    return try body(directory)
  }
}
