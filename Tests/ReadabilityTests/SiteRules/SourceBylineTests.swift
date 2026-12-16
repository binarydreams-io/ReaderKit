// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Bylines from the source document")
struct SourceBylineTests {
  @Test(arguments: [
    ("royalroad.com", "/chapter/1", "Sam", "<button data-title='Follow Author'>Follow</button>", "Sam"),
    ("royalroad.com", "/chapter/1", nil, "", nil),
    ("royalroad.com", "/chapter/1", "Follow Author", "<a rel='author'>Taylor</a>", "Taylor"),
    ("heraldsun.com.au", "/news", "Laurie Oakes", "<a id='read-more-link'>More</a>", "Laurie Oakes"),
    ("heraldsun.com.au", "/news", nil, "<article><em class='byline'>A WRITER</em></article>", "A WRITER"),
    ("yahoo.com", "/news", "Reporter May 2, 2025", "<p>A separate event at 3:46 PM.</p>", "Reporter May 2, 2025"),
    ("yahoo.com", "/news", "Reporter May 2, 2025", "<cite class='byline'><abbr>May 2, 2025 4:55 PM</abbr></cite>", "Reporter May 2, 2025 4:55 PM"),
    ("yahoo.com", "/news", "Reporter May 2, 2025", "<cite class='byline'><abbr>May 3, 2025 4:55 PM</abbr></cite>", "Reporter May 2, 2025"),
    ("quantamagazine.org", "/news", "A Writer March 1, 2025", "", "A Writer"),
    ("quantamagazine.org.example.org", "/news", "A Writer March 1, 2025", "", "A Writer March 1, 2025")
  ] as [(String, String, String?, String, String?)])
  func `bylines cannot acquire a different author or an unrelated timestamp`(
    host: String, path: String, byline: String?, html: String, expected: String?
  ) throws {
    let doc = try SwiftSoup.parse(html, "https://\(host)\(path)")
    let rules = SiteRuleRegistry(document: doc)
    #expect(try rules.applyBylineRules(byline, document: doc) == expected)
  }

  @Test(arguments: [
    ("webmd.com", "<div class='author_fmt'>By <a rel='author'><strong>Jay</strong> &amp; Kim</a><br>WebMD Health News</div>", "By Jay & Kim\nWebMD Health News"),
    ("royalroad.com", "<meta name='author' content='Follow Author'><a rel='author'>Taylor</a>", "Taylor"),
    ("yahoo.com", "<cite class='byline'>Reporter <abbr>May 2, 2025 4:55 PM</abbr></cite>", "Reporter May 2, 2025 4:55 PM")
  ])
  func `bylines are resolved while the source markup is still available`(host: String, markup: String, expected: String) throws {
    let paragraph = "<p>Example reporting with enough context and details for a complete and readable article.</p>"
    let html = "<article>\(markup)\(String(repeating: paragraph, count: 8))</article>"
    let result = try Readability(html: html, baseURL: URL(string: "https://\(host)/news")).parse()
    #expect(result.byline == expected)
  }

  @Test(arguments: [
    ("<link rel='canonical' href='/relative'><link rel='canonical' href='https://royalroad.com/story'>", true),
    ("<meta property='og:url' content='relative'><meta property='og:url' content='https://royalroad.com/story'>", true),
    ("<base href='https://royalroad.com/'><link rel='canonical' href='/relative'>", false),
    ("<link rel='canonical' href='https://example.org/'><meta property='og:url' content='https://royalroad.com/'>", false)
  ])
  func `cached pages use the first valid absolute source in priority order`(head: String, matched: Bool) throws {
    let doc = try SwiftSoup.parse("<head>\(head)</head><body><a rel='author'>Taylor</a></body>")
    let result = try SiteRuleRegistry(document: doc).applyBylineRules("Follow Author", document: doc)
    #expect(result == (matched ? "Taylor" : "Follow Author"))
  }

  @Test(arguments: ["blog.nightly.mozilla.org", "example.org"])
  func `the source host determines whether Nightly markup is eligible`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <title>Firefox Nightly</title>
      <main id='content'><a rel='author'>Taylor</a></main>
      """, "https://\(host)/news")
    let rules = SiteRuleRegistry(document: doc)
    #expect(try rules.applyMetadataBylineRules(nil, document: doc) == (host == "example.org" ? nil : "Taylor"))
  }

  @Test(arguments: [
    ("writer.tumblr.com", "@writer", "", nil),
    ("writer.tumblr.com", "A different name", "", "A different name"),
    ("xkcd.com", "About", "xkcd", nil),
    ("example.fandom.com", "A writer • 8h", "Fandom", "A writer"),
    ("example.wikia.com", "A writer • Coauthor • 2d", "Wikia", "A writer • Coauthor"),
    ("example.wikia.com", "A writer • Coauthor", "Wikia", "A writer • Coauthor")
  ] as [(String, String, String, String?)])
  func `only a known navigation label or relative time can be stripped`(
    host: String, byline: String, site: String, expected: String?
  ) throws {
    for name in [host, host + ".example.org"] {
      let doc = try SwiftSoup.parse("<meta property='og:site_name' content='\(site)'>", "https://\(name)/article")
      let result = try SiteRuleRegistry(document: doc).applyBylineRules(byline, document: doc)
      #expect(result == (host == name ? expected : byline))
    }
  }

  @Test(arguments: ["webmd.com", "example.org"])
  func `a byline is plain text even when the name contains markup`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <div class='author_fmt'>By <a rel='author'><strong>Jay</strong> &amp; Kim</a><br>WebMD Health News</div>
      """, "https://\(host)/news")
    let rules = SiteRuleRegistry(document: doc)
    let byline = try #require(doc.select(".author_fmt").first())
    let matches = host == "webmd.com"
    #expect(try rules.shouldKeepBylineContainer(byline) == matches)
    #expect(try rules.applyBylineRules("Jay", document: doc) == (matches ? "By Jay & Kim\nWebMD Health News" : "Jay"))
  }

  @Test(arguments: ["antirez.com", "example.org"])
  func `preformatted articles use the author and first prose segment before cleanup`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <article id='7-' data-comment-id='7-'>
      <span class='info'><span class='username'><a href='/user/sam'>Sam</a></span></span>
      <pre>The first line.
      Continuation.

      A separate paragraph.</pre></article>
      """, "https://\(host)/article")
    let body = try #require(doc.body())
    let rules = SiteRuleRegistry(document: doc)
    let matches = host == "antirez.com"
    #expect(try rules.applyMetadataBylineRules(nil, document: doc) == (matches ? "Sam" : nil))
    try rules.applyArticleCleanerRules(phase: .unwantedElements, to: body)
    #expect(try body.select("span.info").isEmpty() == matches)
    #expect(try rules.applyExcerptRules(nil, articleContent: body) == (matches ? "The first line.\nContinuation." : nil))
    try rules.applySerializationRules(to: body)
    #expect(try body.select("pre[data-readability-pre-type=markdown]").count == (matches ? 1 : 0))
  }
}
