// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: MIT

import Foundation
@testable import ReaderKit
import Testing

@Suite("Article responses")
struct ReaderLoaderTests {
  private let original = URL(string: "https://example.org/news/post")!
  private let redirected = URL(string: "https://example.com/archive/page")!
  private let article = """
  <article><p>This is an article with a useful description, details and an <a href="next">additional link</a>.</p>
  <figure><img src="photo.jpg"></figure></article>
  """

  private func decode(_ data: Data, status: Int = 200, type: String = "text/html") throws -> [ArticleBlock] {
    let response = try #require(HTTPURLResponse(
      url: redirected, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": type]
    ))
    return try ReaderLoader.blocks(data: data, response: response, requestedURL: original)
  }

  @Test
  func `a cancelled load stops before starting the request`() async {
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try await ReaderLoader.load(from: URL(fileURLWithPath: "/cancelled.html"))
    }
    await #expect(throws: CancellationError.self) { try await task.value }
  }

  @Test(arguments: [301, 404, 503])
  func `an HTTP error body cannot become an article`(status: Int) {
    #expect(throws: URLError.self) { try decode(Data(article.utf8), status: status) }
  }

  @Test
  func `an empty response is unavailable before extraction`() {
    #expect(throws: URLError.self) { try decode(Data(), status: 204) }
  }

  @Test(arguments: ["", "<base href='/photos/'>"])
  func `links and images use the response URL and respect the document base`(head: String) throws {
    let blocks = try decode(Data((head + article).utf8))
    let base = head.isEmpty ? "https://example.com/archive/" : "https://example.com/photos/"
    guard case let .paragraph(text) = blocks.first, case let .image(image) = blocks.last else {
      Issue.record("Expected an article paragraph followed by its image")
      return
    }
    #expect(text.runs.contains { $0.link?.absoluteString == base + "next" })
    #expect(image.url.absoluteString == base + "photo.jpg")
  }

  @Test(arguments: [true, false])
  func `decode a legacy charset from the header or a meta tag`(useHeader: Bool) throws {
    let head = useHeader ? "" : "<meta charset='windows-1251'>"
    let type = useHeader ? "text/html; charset=windows-1251" : "text/html"
    let html = head + article.replacingOccurrences(of: "This", with: "Привет")
    let blocks = try decode(#require(html.data(using: .windowsCP1251)), type: type)
    guard case let .paragraph(text) = blocks.first else {
      Issue.record("Expected a decoded paragraph")
      return
    }
    #expect(String(text.characters).hasPrefix("Привет"))
  }
}
