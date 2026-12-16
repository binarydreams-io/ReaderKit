// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation

/// HTML video sources used by both extraction and standalone rendering.
package enum VideoSource {
  package static let objectFallbacks = "param[name=movie], param[name=src], embed[src]"

  package static func attribute(for tag: String) -> String {
    switch tag {
    case "object": "data"
    case "param": "value"
    default: "src"
    }
  }
}

/// A provider for a recognized web video URL. An unknown iframe can still
/// be displayed as a plain link when rendering standalone HTML.
package enum VideoProvider {
  case youTube
  case shortYouTube
  case other

  package init?(url: URL) {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
          var host = url.host?.lowercased() else { return nil }
    if host.hasPrefix("www.") {
      host.removeFirst(4)
    }
    if host.last == "." {
      host.removeLast()
    }
    switch host {
    case "youtube.com", "youtube-nocookie.com": self = .youTube
    case "youtu.be": self = .shortYouTube
    case "dailymotion.com", "player.vimeo.com", "v.qq.com", "bilibili.com", "live.bilibili.com",
         "archive.org", "upload.wikimedia.org", "player.twitch.tv":
      self = .other
    default: return nil
    }
  }
}

/// Slices into the original srcset preserve separators and descriptor spelling.
package struct ImageSource {
  package let url: Substring
  package let descriptor: Substring

  package static func candidates(in source: String) -> [ImageSource] {
    var candidates: [ImageSource] = []
    var rest = source[...]
    while !rest.isEmpty {
      rest = rest.drop(while: { $0 == "," || $0.isWhitespace })
      guard !rest.isEmpty else { break }
      // Commas inside a URL, notably a data URL, belong to the URL.
      var url = rest.prefix(while: { !$0.isWhitespace })
      rest = rest[url.endIndex...]
      if url.last == "," {
        while url.last == "," {
          url = url.dropLast()
        }
        candidates.append(ImageSource(url: url, descriptor: ""))
      } else {
        let suffix = rest.prefix(while: { $0 != "," })
        let descriptor = suffix.drop(while: \.isWhitespace).prefix(while: { !$0.isWhitespace })
        candidates.append(ImageSource(url: url, descriptor: descriptor))
        rest = rest[suffix.endIndex...]
      }
    }
    return candidates
  }

  package static func rewritingURLs(in source: String, with transform: (String) -> String) -> String {
    var result = ""
    var position = source.startIndex
    for candidate in candidates(in: source) {
      result += source[position ..< candidate.url.startIndex]
      result += transform(String(candidate.url))
      position = candidate.url.endIndex
    }
    return result + source[position...]
  }
}
