// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
import ReaderKitMedia
import SwiftSoup

extension RichText {
  func embedBlock(from element: Element) throws -> ArticleBlock? {
    let tag = element.tagName().lowercased()
    guard let source = try videoSource(in: element, tag: tag) else { return nil }

    let title = try element.attr("title").trimmingCharacters(in: .whitespacesAndNewlines)
    let provider = VideoProvider(url: source)
    let kind: ArticleEmbed.Kind
    if tag == "video" || provider != nil {
      let poster = try youTubePosterURL(from: source, provider: provider) ?? url(for: "poster", in: element)
      kind = .video(posterURL: poster)
    } else {
      kind = .link
    }
    return .embed(ArticleEmbed(url: source, kind: kind, title: title.isEmpty ? nil : title))
  }

  private func videoSource(in element: Element, tag: String) throws -> URL? {
    if let primary = try url(for: VideoSource.attribute(for: tag), in: element) {
      return primary
    }
    guard tag == "video" || tag == "object" else { return nil }
    let selector = tag == "video" ? "source[src]" : VideoSource.objectFallbacks
    for child in try element.select(selector) {
      if let source = try url(for: VideoSource.attribute(for: child.tagName()), in: child) {
        return source
      }
    }
    return nil
  }

  private func youTubePosterURL(from url: URL, provider: VideoProvider?) -> URL? {
    let videoID: String?
    switch provider {
    case .shortYouTube:
      videoID = url.pathComponents.dropFirst().first
    case .youTube:
      if url.path.hasPrefix("/embed/") {
        videoID = url.pathComponents.dropFirst(2).first
      } else {
        videoID = URLComponents(url: url, resolvingAgainstBaseURL: false)?
          .queryItems?.first(where: { $0.name == "v" })?.value
      }
    default:
      return nil
    }
    guard let id = videoID, id.wholeMatch(of: /[a-zA-Z0-9_-]+/) != nil else { return nil }
    return URL(string: "https://img.youtube.com/vi/\(id)/hqdefault.jpg")
  }
}
