import StoreKit
import SwiftUI

struct ContentView: View {
  @ObservedObject var model: ClipInviteModel

  private typealias T = ClipTheme

  var body: some View {
    ZStack {
      T.Colors.white.ignoresSafeArea()
      VStack(spacing: 0) {
        Spacer(minLength: T.Spacing.xl)
        Image("ClipLogo")
          .resizable()
          .scaledToFit()
          .frame(width: T.Spacing.logo, height: T.Spacing.logo)
          .accessibilityHidden(true)
        Text(title)
          .font(.system(size: T.Text.title, weight: .semibold))
          .foregroundColor(T.Colors.ink)
          .multilineTextAlignment(.center)
          .padding(.top, T.Spacing.xl)
        Text(subtitle)
          .font(.system(size: T.Text.body))
          .foregroundColor(T.Colors.muted)
          .multilineTextAlignment(.center)
          .padding(.top, T.Spacing.xs)
        if model.phase != .starting, model.phase != .noLink, model.phase != .invalid,
          let invite = model.invite
        {
          details(invite).padding(.top, T.Spacing.xl)
        }
        Spacer(minLength: T.Spacing.xl)
        actions
      }
      .padding(.horizontal, T.Spacing.page)
      .padding(.bottom, T.Spacing.xl)
      .frame(maxWidth: 480)
    }
    .appStoreOverlay(isPresented: $model.isOverlayShown) {
      SKOverlay.AppClipConfiguration(position: .bottom)
    }
  }

  private var title: String {
    switch model.phase {
    case .starting, .saved, .saveFailed: return "You're invited to connect on Connectum"
    case .noLink, .invalid: return "No invite link found"
    }
  }

  private var subtitle: String {
    switch model.phase {
    case .starting: return "Opening your invite…"
    case .saved: return "Get the app to finish connecting. You'll sign in there."
    case .saveFailed: return "We couldn't save your invite on this device. Try again, or copy the link."
    case .noLink, .invalid: return "Scan the QR code again, or open the invite link from its message."
    }
  }

  private func details(_ invite: ClipInvite) -> some View {
    VStack(alignment: .leading, spacing: T.Spacing.xs) {
      detailRow("Enterprise code", ClipInvite.display(invite.enterpriseCode))
      if let branch = invite.branch { detailRow("Branch", branch) }
    }
    .padding(T.Spacing.md)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(T.Colors.primarySoft)
    .overlay(
      RoundedRectangle(cornerRadius: T.Radius.card).stroke(T.Colors.line, lineWidth: 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: T.Radius.card))
  }

  private func detailRow(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: T.Spacing.xxs) {
      Text(label)
        .font(.system(size: T.Text.caption, weight: .medium))
        .foregroundColor(T.Colors.muted)
      Text(value)
        .font(.system(size: T.Text.button, weight: .semibold))
        .foregroundColor(T.Colors.ink)
    }
  }

  @ViewBuilder
  private var actions: some View {
    switch model.phase {
    case .starting, .noLink, .invalid:
      EmptyView()
    case .saved:
      VStack(spacing: T.Spacing.sm) {
        primaryButton("Get the app") { model.offerInstall() }
        copyButton
      }
    case .saveFailed:
      VStack(spacing: T.Spacing.sm) {
        primaryButton("Try again") { model.retry() }
        copyButton
      }
    }
  }

  private var copyButton: some View {
    Button(action: model.copyLink) {
      Text(model.isCopied ? "Link copied" : "Copy invite link")
        .font(.system(size: T.Text.button, weight: .semibold))
        .foregroundColor(T.Colors.primary)
        .frame(maxWidth: .infinity, minHeight: T.Spacing.controlHeight)
        .background(T.Colors.primaryTint)
        .clipShape(RoundedRectangle(cornerRadius: T.Radius.control))
    }
  }

  private func primaryButton(_ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(label)
        .font(.system(size: T.Text.button, weight: .semibold))
        .foregroundColor(T.Colors.white)
        .frame(maxWidth: .infinity, minHeight: T.Spacing.controlHeight)
        .background(T.Colors.primary)
        .clipShape(RoundedRectangle(cornerRadius: T.Radius.control))
    }
  }
}
