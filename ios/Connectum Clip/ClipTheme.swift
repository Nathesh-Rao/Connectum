import SwiftUI

// The one place for the Clip's colours, spacing, radii and type sizes. Mirrors
// lib/core/theme (AppColors, AppSpacing, AppRadius, AppText); change a value
// there and here together. Light only. The system font is used on purpose
// (the app's Plus Jakarta Sans is not bundled, to keep the Clip small).

enum ClipTheme {
  enum Colors {
    static let primary = rgb(0x0052CC)
    static let primarySoft = rgb(0xF0F5FC)
    static let primaryTint = rgb(0xE6EEFA)
    static let primaryBorder = rgb(0xBDD2F2)
    static let primaryDisabled = rgb(0x99BAEB)
    static let white = rgb(0xFFFFFF)
    static let ink = rgb(0x071F50)
    static let muted = rgb(0x55658A)
    static let line = rgb(0xE3EAF4)
    static let error = rgb(0xC62A3A)
    static let ambientDisc = rgb(0x0078E8).opacity(0.11)
  }

  enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let page: CGFloat = 24
    static let controlHeight: CGFloat = 52
    static let logo: CGFloat = 72
  }

  enum Radius {
    static let control: CGFloat = 10
    static let card: CGFloat = 14
  }

  enum Text {
    static let title: CGFloat = 21
    static let body: CGFloat = 13
    static let button: CGFloat = 14
    static let readable: CGFloat = 12
    static let caption: CGFloat = 11
  }

  private static func rgb(_ hex: UInt32) -> Color {
    Color(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: 1)
  }
}
