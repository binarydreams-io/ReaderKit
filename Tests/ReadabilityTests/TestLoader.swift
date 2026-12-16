// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import Testing

/// Loads article fixtures packaged with the test bundle.
enum TestLoader {
  private struct CaseMetadata: Decodable {
    let url: URL
  }

  private static let expectedHTMLModificationNotices = [
    "<!-- ReaderKit notice: Neo Lee's swift-readability commit 9f11fbea21c8c1f930b76964da8fa919faa17d08 removed <br id=\"br2\" /> from this Mozilla fixture. ReaderKit preserves that change. -->",
    "<!-- ReaderKit notice: Neo Lee's swift-readability commit 9f11fbea21c8c1f930b76964da8fa919faa17d08 removed <hr /> from this Mozilla fixture. ReaderKit preserves that change. -->"
  ]

  struct TestCase {
    let sourceHTML: String
    let expectedHTML: String
    let expectedMetadata: TestMetadata
    let sourceURL: URL?
  }

  struct TestMetadata: Decodable {
    let title: String?
    let byline: String?
    let dir: String?
    let lang: String?
    let excerpt: String?
    let siteName: String?
    let publishedTime: String?
  }

  static let widgetCases = ["telegram-post-photo", "telegram-post-text"]

  private static let directory = Bundle.module.url(forResource: "test-pages", withExtension: nil)

  static let fixtures: [String] = {
    guard let directory,
          let children = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey]) else { return [] }
    return children.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
      .map(\.lastPathComponent).sorted()
  }()

  static func loadTestCase(named name: String) throws -> TestCase {
    let page = try #require(directory).appendingPathComponent(name)
    let decoder = JSONDecoder()
    let source = try String(contentsOf: page.appendingPathComponent("source.html"), encoding: .utf8)
    let expected = try String(contentsOf: page.appendingPathComponent("expected.html"), encoding: .utf8)
    let metadata = try Data(contentsOf: page.appendingPathComponent("expected-metadata.json"))
    let info = page.appendingPathComponent("meta.json")
    let url = FileManager.default.fileExists(atPath: info.path) ? try decoder.decode(CaseMetadata.self, from: Data(contentsOf: info)).url : nil

    return try TestCase(
      sourceHTML: source,
      expectedHTML: removingExpectedHTMLModificationNotice(from: expected),
      expectedMetadata: decoder.decode(TestMetadata.self, from: metadata),
      sourceURL: url
    )
  }

  private static func removingExpectedHTMLModificationNotice(from html: String) -> String {
    for notice in expectedHTMLModificationNotices {
      let sentinel = notice + "\n"
      if html.hasPrefix(sentinel) {
        return String(html.dropFirst(sentinel.count))
      }
    }
    return html
  }
}
