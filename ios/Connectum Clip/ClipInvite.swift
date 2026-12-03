import Foundation

// A validated invitation link. Mirrors ConnectLinkParser (lib/core/utils/
// connect_code.dart) for the https form only: scheme https, host connectum.app,
// path /connect/<code>, optional ?org= and ?branch=. The original text is kept
// exactly as received; nothing is re-encoded. No identity is resolved here.
struct ClipInvite: Equatable {
  /// The full link exactly as received. This is what is saved and copied.
  let url: String
  let code: String
  let org: String?
  let branch: String?

  /// The enterprise the link points at: the org of a person's link, else the code.
  var enterpriseCode: String { org ?? code }

  static let alphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
  static let codeLength = 8
  static let maxLength = 300
  static let maxBranchLength = 60
  static let host = "connectum.app"

  static func display(_ code: String) -> String {
    "\(code.prefix(4))-\(code.dropFirst(4))"
  }

  static func parse(_ url: URL?) -> ClipInvite? {
    guard let url = url else { return nil }
    let text = url.absoluteString
    guard !text.isEmpty, text.count <= maxLength, !hasControl(text) else { return nil }
    guard let parts = URLComponents(string: text),
      parts.scheme?.lowercased() == "https",
      parts.host?.lowercased() == host,
      (parts.user ?? "").isEmpty, (parts.password ?? "").isEmpty,
      parts.port == nil || parts.port == 443
    else { return nil }

    var segments = parts.percentEncodedPath.components(separatedBy: "/")
    if segments.first == "" { segments.removeFirst() }
    if segments.last == "" { segments.removeLast() }
    guard segments.count == 2, segments[0] == "connect",
      let segment = segments[1].removingPercentEncoding,
      let code = normalize(segment)
    else { return nil }

    let values = queryValues(parts.percentEncodedQuery)
    let org = normalize(values["org"] ?? "")
    return ClipInvite(
      url: text,
      code: code,
      org: org == code ? nil : org,
      branch: branchLabel(values["branch"]))
  }

  /// Case, spaces and dashes ignored; exactly 8 characters of the alphabet.
  static func normalize(_ text: String) -> String? {
    let chars = text.uppercased().filter { !$0.isWhitespace && $0 != "-" }
    guard chars.count == codeLength, chars.allSatisfy({ alphabet.contains($0) }) else {
      return nil
    }
    return chars
  }

  private static func branchLabel(_ value: String?) -> String? {
    let text = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || text.count > maxBranchLength || hasControl(text) { return nil }
    return text
  }

  private static func hasControl(_ text: String) -> Bool {
    text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
  }

  /// First value per key, decoded like Dart's `queryParameters` (+ is a space).
  private static func queryValues(_ query: String?) -> [String: String] {
    var result: [String: String] = [:]
    for pair in (query ?? "").split(separator: "&", omittingEmptySubsequences: true) {
      let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      guard let key = decode(String(kv[0])) else { continue }
      let value = kv.count > 1 ? decode(String(kv[1])) : ""
      if result[key] == nil, let value = value { result[key] = value }
    }
    return result
  }

  private static func decode(_ text: String) -> String? {
    text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding
  }
}
