// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
import Readability
import RichText

enum ReaderLoader {
  @concurrent
  static func load(from link: URL) async throws -> [ArticleBlock] {
    try Task.checkCancellation()
    let url = ReaderFetchURL.fetchURL(for: link)
    let (data, response) = try await URLSession.shared.data(from: url)
    return try blocks(data: data, response: response, requestedURL: url)
  }

  static func blocks(data: Data, response: URLResponse, requestedURL: URL) throws -> [ArticleBlock] {
    try Task.checkCancellation()
    if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
      throw URLError(.badServerResponse)
    }
    guard !data.isEmpty else { throw URLError(.zeroByteResource) }
    guard let html = decodeHTML(data: data, response: response) else { throw ReadabilityError.invalidHTML }

    let pageURL = response.url ?? requestedURL
    let readable = try Readability(html: html, baseURL: pageURL).extractContent()
    return try RichText(content: readable.content, baseURL: pageURL).blocks()
  }

  /// Decodes fetched page bytes to text, since legacy sites still ship
  /// windows-1251/shift_jis/gb2312/etc. rather than UTF-8. Tries, in order:
  /// the server-declared `Content-Type` charset, a sniffed `<meta charset>`
  /// (safe to look for in a Latin-1 decode of a prefix, since the meta tag
  /// itself is always ASCII regardless of the document's real encoding),
  /// then UTF-8, then Latin-1 as a last-resort decode that never fails.
  private static func decodeHTML(data: Data, response: URLResponse) -> String? {
    if let name = (response as? HTTPURLResponse)?.textEncodingName,
       let encoding = stringEncoding(fromIANACharSetName: name),
       let html = String(data: data, encoding: encoding)
    {
      return html
    }

    if let prefix = String(data: data.prefix(4096), encoding: .isoLatin1),
       let sniffedName = sniffedMetaCharset(in: prefix),
       let encoding = stringEncoding(fromIANACharSetName: sniffedName),
       let html = String(data: data, encoding: encoding)
    {
      return html
    }

    return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
  }

  private static func stringEncoding(fromIANACharSetName name: String) -> String.Encoding? {
    let cfEncoding = CFStringConvertIANACharSetNameToEncoding(name as CFString)
    guard cfEncoding != kCFStringEncodingInvalidId else { return nil }
    return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
  }

  private static func sniffedMetaCharset(in headPrefix: String) -> String? {
    let pattern = "<meta[^>]+charset\\s*=\\s*[\"']?\\s*([a-zA-Z0-9_\\-]+)"
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
      return nil
    }
    let range = NSRange(headPrefix.startIndex..., in: headPrefix)
    guard let match = regex.firstMatch(in: headPrefix, options: [], range: range),
          match.numberOfRanges > 1,
          let charsetRange = Range(match.range(at: 1), in: headPrefix)
    else {
      return nil
    }
    return String(headPrefix[charsetRange])
  }
}
