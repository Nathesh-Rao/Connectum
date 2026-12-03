import Combine
import Foundation
import SwiftUI

// The Clip's one state holder: takes the invocation, saves it to the App Group
// through the shared store, reads it back, and only then allows the install
// offer. No network. No logging of the link.
final class ClipInviteModel: ObservableObject {
  enum Phase: Equatable {
    /// Launched, the invocation has not arrived yet.
    case starting
    /// No invocation URL arrived.
    case noLink
    /// A URL arrived but is not a Connectum invite link.
    case invalid
    case saved
    case saveFailed
  }

  @Published private(set) var phase: Phase = .starting
  @Published private(set) var invite: ClipInvite?
  @Published var isOverlayShown = false
  @Published private(set) var isCopied = false

  private let store: AppClipInviteStore
  private var startTask: Task<Void, Never>?

  init(store: AppClipInviteStore = AppClipInviteStore()) {
    self.store = store
  }

  /// Called once at launch: if no invocation arrives soon, say so.
  func waitForInvocation() {
    startTask?.cancel()
    startTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 1_500_000_000)
      guard !Task.isCancelled, let self = self, self.phase == .starting else { return }
      self.phase = .noLink
    }
  }

  /// Launch and later invocations both come here.
  func receive(_ activity: NSUserActivity) {
    startTask?.cancel()
    guard activity.activityType == NSUserActivityTypeBrowsingWeb else { return }
    isOverlayShown = false
    isCopied = false
    guard let parsed = ClipInvite.parse(activity.webpageURL) else {
      invite = nil
      phase = .invalid
      return
    }
    invite = parsed
    save()
  }

  func retry() {
    guard invite != nil else { return }
    save()
  }

  /// The install offer, only after a verified save.
  func offerInstall() {
    guard phase == .saved else { return }
    isOverlayShown = true
  }

  func copyLink() {
    guard let invite = invite else { return }
    UIPasteboard.general.string = invite.url
    isCopied = true
  }

  private func save() {
    guard let invite = invite else { return }
    let record = AppClipInviteRecord(
      version: AppClipInviteStore.currentVersion,
      id: UUID().uuidString,
      url: invite.url,
      receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000))
    do {
      try store.write(record)
      let stored = try store.read()
      phase = stored == record ? .saved : .saveFailed
    } catch {
      phase = .saveFailed
    }
  }
}
