// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Site candidate boundaries")
struct SiteCandidateTests {
  @Test(arguments: [true, false])
  func `CityLab promotes a news section with or without a single wrapper`(wrapped: Bool) throws {
    let section = "<section id='article-section-1'>Content</section>"
    let markup = wrapped ? "<div>\(section)</div>" : section
    let html = """
      <meta property='og:site_name' content='CityLab'>
      <article itemtype='https://schema.org/NewsArticle'>\(markup)</article>
      """
    for host in ["www.citylab.com", "example.org"] {
      let doc = try SwiftSoup.parse(html, "https://\(host)/news")
      let article = try #require(doc.select("article").first())
      let candidate = try #require(article.children().first)
      let promoted = SiteRuleRegistry(document: doc).promotedCandidate(from: candidate)
      #expect((promoted === article) == (host == "www.citylab.com"))
    }
  }

  @Test(arguments: ["devblogs.microsoft.com", "example.org"])
  func `DevBlogs theme drives promotion and footer rejection on the same host`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <body class="wp-theme-devblogs-evo"><div id="single-wrapper" class="container-three-column-post">
      <p>Article</p></div><div id="tail" class="container-three-column-post"><a data-bi-area="body_category">Category</a></div></body>
      """, "https://\(host)/news")
    let paragraph = try #require(doc.select("p").first())
    let wrapper = try #require(paragraph.parent())
    let footer = try #require(doc.select("#tail").first())
    let rules = SiteRuleRegistry(document: doc)
    let matched = host == "devblogs.microsoft.com"
    #expect((rules.promotedCandidate(from: paragraph) === wrapper) == matched)
    let decision = try rules.siblingInclusionDecision(footer, topCandidate: wrapper)
    #expect(decision?.include == (matched ? false : nil))
  }

  @Test(arguments: ["macrumors.com", "example.org"])
  func `MacRumors protects its main article only on the correct host`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <main id="maincontent"><article><div data-io-article-url="/news">Story</div></article></main>
      """, "https://\(host)/news")
    let main = try #require(doc.select("main").first())
    #expect(SiteRuleRegistry(document: doc).shouldKeepCandidate(main) == (host == "macrumors.com"))
  }

  @Test(arguments: [
    ("quantamagazine.org", true), ("www.quantamagazine.org", true),
    ("quantamagazine.org.example.org", false)
  ])
  func `Quanta promotes an article with sibling text segments regardless of their IDs`(host: String, expected: Bool) throws {
    let doc = try SwiftSoup.parse("""
      <article id='story'>
        <div data-reactid='12'><p>The first paragraph provides context for the rest of the feature.</p></div>
        <div data-reactid='99'><p id='selected'>The second paragraph carries the main discussion of the discovery.</p></div>
      </article>
      """, "https://\(host)/news")
    let candidate = try #require(doc.select("#selected").first())
    let article = try #require(doc.select("article").first())
    let promoted = SiteRuleRegistry(document: doc).promotedCandidate(from: candidate)
    #expect((promoted === article) == expected)
  }

  @Test
  func `a different story in the document cannot replace the selected candidate`() throws {
    let doc = try SwiftSoup.parse("""
      <meta property='og:site_name' content='Quanta Magazine'>
      <article><div data-reactid="253"><p>A little over half a century ago, chaos started spilling out of a famous experiment.</p></div></article>
      <article><p id='current'>An entirely different story.</p></article>
      """, "https://quantamagazine.org/news")
    let candidate = try #require(doc.select("#current").first())
    #expect(SiteRuleRegistry(document: doc).promotedCandidate(from: candidate) == nil)
  }

  @Test(arguments: ["simonwillison.net", "example.org"])
  func `a beat is selected within its entry`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <div class='entry entryPage'><div class='beat'><div class='beat-content'>Another entry</div></div></div>
      <div class='entry entryPage'><div class='beat' id='actual'><div class='beat-content'><p>Entry</p></div></div></div>
      """, "https://\(host)/news")
    let candidate = try #require(doc.select("p").first())
    let selected = SiteRuleRegistry(document: doc).promotedCandidate(from: candidate)
    #expect(selected?.id() == (host == "simonwillison.net" ? "actual" : nil))
  }

  @Test(arguments: ["blog.nightly.mozilla.org", "example.org"])
  func `Nightly layout rules recognize one post across phases`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <div id="content"><div class="content">
        <article id="post-7"><a href="https://bugzilla.mozilla.org/">A bug</a></article>
        <div id="comments">Discussion</div>
      </div></div>
      """, "https://\(host)/post")
    let rules = SiteRuleRegistry(document: doc)
    let article = try #require(doc.select("article").first())
    let comments = try #require(doc.select("#comments").first())
    let matches = host != "example.org"
    #expect(rules.shouldKeepUnlikelyCandidate(comments) == matches)
    #expect(rules.promotedCandidate(from: article)?.id() == (matches ? "content" : nil))
    try rules.applySerializationRules(to: #require(doc.body()))
    #expect(try article.select("> header").count == (matches ? 1 : 0))
  }

  @Test(arguments: ["theverge.com", "example.org"])
  func `a newsletter exception requires two checkout links`(host: String) throws {
    let link = "<a href='https://subs.theverge.com/checkout?plan=one'>One</a>"
    let doc = try SwiftSoup.parse("""
      <div class="newsletter-wrapper">\(link)\(link)</div>
      <div class="newsletter-wrapper">\(link)</div>
      """, "https://\(host)/article")
    let rules = SiteRuleRegistry(document: doc)
    let wrappers = try doc.select("div")
    try #require(wrappers.count == 2)
    #expect(rules.shouldKeepUnlikelyCandidate(wrappers[0]) == (host == "theverge.com"))
    #expect(!rules.shouldKeepUnlikelyCandidate(wrappers[1]))
  }

  @Test(arguments: ["seangoedecke.com", "example.org"])
  func `a preview label only excludes the relevant sibling`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <article>Post</article><p>If you liked this post</p><p id='label'>Here's a preview of a related post that shares tags with this one.</p>
      """, "https://\(host)/note")
    let article = try #require(doc.select("article").first())
    let label = try #require(doc.select("#label").first())
    let result = try SiteRuleRegistry(document: doc).siblingInclusionDecision(label, topCandidate: article)
    #expect(result?.include == (host == "seangoedecke.com" ? false : nil))
  }

  @Test(arguments: ["xeiaso.net", "other.example"])
  func `the prose article remains the fallback after removing site navigation`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <header><nav>Menu</nav></header>
      <article class='prose'><p id='lead'>Story</p><hr><div id='sharebutton'>Share</div></article>
      <footer>Links</footer>
      """, "https://\(host)/article")
    let rules = SiteRuleRegistry(document: doc)
    try rules.applyPreExtractionDocumentRules(to: doc)
    let matches = host == "xeiaso.net"
    let article = try #require(doc.select("article").first())
    let lead = try #require(doc.select("#lead").first())
    #expect(try doc.select("header, footer, #sharebutton").count == (matches ? 0 : 3))
    #expect((rules.promotedCandidate(from: lead) === article) == matches)
    #expect(rules.shouldKeepCandidate(article) == matches)
    #expect(try (rules.shortContentFallbackArticle(in: doc) === article) == matches)
    try rules.applyArticleCleanerRules(phase: .postProcess, to: article)
    try rules.applySerializationRules(to: article)
    #expect(try article.text().contains("Story"))
  }

  @Test
  func `Ghost excludes only article chrome belonging to the selected post`() throws {
    let doc = try SwiftSoup.parse("""
      <article><header class='article-header'>By an author</header><section class='gh-content'>Post</section>
      <div class='studio-cta'>Subscribe</div><div class='reference'>More reading</div></article>
      <article><div class='content-cta'>Other post</div></article>
      """)
    let candidate = try #require(doc.select("section").first())
    let rules = SiteRuleRegistry(document: doc)
    for selector in ["header", ".studio-cta", ".reference", ".content-cta"] {
      let sibling = try #require(doc.select(selector).first())
      let decision = try rules.siblingInclusionDecision(sibling, topCandidate: candidate)
      #expect(decision?.include == (selector == "header" || selector == ".studio-cta" ? false : nil))
    }
  }
}
