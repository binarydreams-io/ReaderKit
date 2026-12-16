// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Site-specific serialization")
struct SiteSerializationTests {
  @Test(arguments: ["telegraph.co.uk", "example.org"])
  func `removing a caption shell preserves adjacent media and named wrappers`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <article>
        <p><img src="first.jpg"></p>
        <figure><figcaption><span itemprop="caption">Text</span><span itemprop="copyrightHolder">Credit</span></figcaption></figure>
        <p>&nbsp;</p><div id="target"><p></p></div>
        <div><p><img src="second.jpg"></p></div>
      </article>
      """, "https://\(host)/news")
    let article = try #require(doc.select("article").first())
    try SiteRuleRegistry(document: doc).applySerializationRules(to: article)
    #expect(try article.select("figure").isEmpty() == (host == "telegraph.co.uk"))
    #expect(try article.select("#target").count == 1)
    #expect(try article.select("img").count == 2)
  }

  @Test(arguments: [
    ("maurycyz.com", "mksite 2", true),
    ("maurycyz.com", "", true),
    ("maurycyz.com", "Another generator", false),
    ("example.org", "mksite 2", false)
  ])
  func `Mksite publication and figure rules share the page generator`(host: String, generator: String, expected: Bool) throws {
    let meta = generator.isEmpty ? "" : "<meta name='generator' content='\(generator)'>"
    let doc = try SwiftSoup.parse(meta + "<body></body>", "https://\(host)/news")
    let rules = SiteRuleRegistry(document: doc)
    let article = try doc.createElement("article")
    try article.html("<b title='Publication'><time>2026</time></b><em>[Photo]</em><img src='photo.jpg'>")
    try rules.applyArticleCleanerRules(phase: .unwantedElements, to: article)
    #expect(try article.select("time").isEmpty() == expected)
    try article.html("<div id='readability-page-1' class='page'><img src='photo.jpg'><center><a href='/photo'>Caption</a></center></div>")
    try rules.applySerializationRules(to: article)
    #expect(try article.select("figure img").count == (expected ? 1 : 0))
  }

  @Test(arguments: ["buzzfeed.com", "example.org"])
  func `a unique image card keeps its picture and credit`(host: String) throws {
    let card = """
      <div class="buzz_superlist_item_image">
      <img rel:bf_image_src="photo.jpg" src="photo.jpg">
      <p class="article_caption_w_attr"><span class="sub_buzz_source_via">Credit</span></p>
      </div>
      """
    let html = "<article><div id='superlist_1'><h2>Photo</h2>\(card)\(card)</div></article>"
    let doc = try SwiftSoup.parse(html, "https://\(host)/news")
    let body = try #require(doc.body())
    try SiteRuleRegistry(document: doc).applySerializationRules(to: body)
    #expect(try body.select("img").count == (host == "buzzfeed.com" ? 1 : 2))
    #expect(try body.text().contains("Credit"))
  }

  @Test
  func `React IDs alone cannot identify disposable article segments`() throws {
    let segments = ["243", "391", "401", "406", "417"].map {
      "<div data-reactid='\($0)'><p>Original segment \($0)</p></div>"
    }.joined()
    let doc = try SwiftSoup.parse("<div id='readability-page-1'>\(segments)</div>", "https://www.quantamagazine.org/news")
    let body = try #require(doc.body())
    try SiteRuleRegistry(document: doc).applySerializationRules(to: body)
    #expect(try body.select("p").count == 5)
    #expect(try body.text().contains("Original segment 243"))
  }

  @Test(arguments: ["arstechnica.com", "example.org"])
  func `an intro wrapper cannot discard adjacent media or caption text`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <article><p id='intro'></p><div itemprop='articleBody'><p><img src='photo.jpg'></p>
      <figure><figcaption>Kevin</figcaption></figure></div></article>
      """, "https://\(host)/news")
    let article = try #require(doc.select("article").first())
    let intro = try #require(article.select("#intro").first())
    // The article cleaner can create an intro paragraph containing headings.
    try intro.appendElement("h2").attr("itemprop", "description").text("Introduction")
    try SiteRuleRegistry(document: doc).applySerializationRules(to: article)
    #expect(try article.select("header h2").count == (host == "arstechnica.com" ? 1 : 0))
    #expect(try article.select("img").count == 1)
    #expect(try article.select("figcaption").text() == "Kevin")
  }

  @Test
  func `encyclopedia captions and case-sensitive links survive serialization`() throws {
    let doc = try SwiftSoup.parse("""
      <h2>Government and politics</h2><div>
        <div><p><a href="/portraits"><img src="first.jpg"></a></p><p>First caption</p></div>
        <div><p><a href="/portraits"><img src="second.jpg"></a></p><p>Second caption</p></div>
      </div>
      <a href="https://example.org/TeAra.govt.nz">Reference</a>
      """, "https://en.wikipedia.org/wiki/article")
    let body = try #require(doc.body())
    try SiteRuleRegistry(document: doc).applySerializationRules(to: body)
    #expect(try body.text().contains("First caption"))
    #expect(try body.text().contains("Second caption"))
    #expect(try body.select("a").last()?.attr("href") == "https://example.org/TeAra.govt.nz")
  }

  @Test(arguments: ["xkcd.com", "example.org"])
  func `comic rules choose a high resolution source without the footer`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <div id="middleContainer"><ul class="comicNav"><li>Previous</li></ul>
        <div id="comic"><img src="/comics/a.png" alt="Caption" srcset="/comics/a.png, /comics/b.png 2x"></div>
        <p>Permanent link to this comic</p></div>
      <div id="bottom"><div id="comicLinks">Navigation</div></div>
      """, "https://\(host)/7")
    let matches = host == "xkcd.com"
    let rules = SiteRuleRegistry(document: doc)
    let middle = try #require(doc.select("#middleContainer").first())
    let footer = try #require(doc.select("#bottom").first())
    let image = try #require(doc.select("img").first())
    #expect((rules.promotedCandidate(from: image) === middle) == matches)
    #expect(try rules.siblingInclusionDecision(footer, topCandidate: middle)?.include == (matches ? false : nil))
    try rules.applyArticleCleanerRules(phase: .postProcess, to: middle)
    #expect(try middle.text().isEmpty == matches)
    #expect(try rules.shouldKeepTextlessArticleContent(middle) == matches)
    #expect(try rules.applyExcerptRules(nil, articleContent: middle) == (matches ? "" : nil))
    try rules.applySerializationRules(to: middle)
    #expect(try image.attr("src") == (matches ? "/comics/b.png" : "/comics/a.png"))
  }

  @Test(arguments: ["1a23.com", "example.org"])
  func `a gallery fallback only includes the featured image and credit`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <figure class='wp-block-post-featured-image'><img src='hero.jpg'></figure>
      <div class='entry-content'><p>Photo by Sam. Typefaces: Example.</p><p>Unrelated</p></div>
      """, "https://\(host)/works/gallery/7")
    let rules = SiteRuleRegistry(document: doc)
    let result = try rules.shortContentFallbackArticle(in: doc)
    let matches = host == "1a23.com"
    #expect((result != nil) == matches)
    let body = try #require(doc.body())
    let page = try body.appendElement("div").attr("id", "readability-page-1").addClass("page")
    for child in try doc.select("figure, .entry-content > p:first-child") {
      try page.appendChild(child)
    }
    try rules.applySerializationRules(to: body)
    #expect(try page.select("> div > figure").count == (matches ? 1 : 0))
    if let result {
      #expect(try result.select("img").count == 1)
      #expect(try result.text() == "Photo by Sam. Typefaces: Example.")
    }
  }

  @Test(arguments: ["hukumusume.com", "example.org"])
  func `legacy drive repair cannot rewrite unrelated web addresses`(host: String) throws {
    let web = "https://example.org/Documents%2520and%2520Settings/photo.jpg"
    let file = "file:///C%7C/Documents%2520and%2520Settings/photo.jpg"
    let doc = try SwiftSoup.parse("<img id='web' src='\(web)'><img id='local' src='\(file)'>", "https://\(host)/article")
    try SiteRuleRegistry(document: doc).applySerializationRules(to: #require(doc.body()))
    #expect(try doc.select("#web").attr("src") == web)
    let fixed = "file:///C:/Documents%20and%20Settings/photo.jpg"
    #expect(try doc.select("#local").attr("src") == (host == "hukumusume.com" ? fixed : file))
  }

  @Test(arguments: ["qq.com", "example.org"])
  func `vote markers keep existing container identities`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <div><p><span id='test'>Vote</span></p></div>
      <div id='original'><p><span id='test'>Other</span></p></div>
      """, "https://\(host)/poll")
    try SiteRuleRegistry(document: doc).applySerializationRules(to: #require(doc.body()))
    #expect(try doc.select("div#vote").count == (host == "qq.com" ? 1 : 0))
    #expect(try doc.select("div#original").count == 1)
  }

  @Test(arguments: ["breitbart.com", "example.org"])
  func `featured media formatting preserves other sections and captions`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <article id="post-7">
        <header><figure><div><img src="photo.jpg"><div class="attribution"><a href="/photographer">Credit</a></div></div></figure>
          <time datetime="2026-09-10">September 10</time></header>
        <div class="entry-content"><p>One</p><p>Two</p><p>Three</p></div>
        <section><p>Afterword</p></section>
      </article>
      """, "https://\(host)/story")
    let body = try #require(doc.body())
    try SiteRuleRegistry(document: doc).applySerializationRules(to: body)
    #expect(try body.select("figure p img").count == (host == "breitbart.com" ? 1 : 0))
    #expect(try body.select("time").count == 1)
    #expect(try body.text().contains("Afterword"))
    #expect(try body.select("a[href=/photographer]").text() == "Credit")
  }

  @Test(arguments: ["citylab.com", "example.org"])
  func `only dedicated feed lists are removed beside a published headline`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <article><meta itemprop='datePublished' content='2025-03-20T14:12:00+03:00'>
      <p id='wrap'></p><ul><li><a href='/feeds/author/name'>Feed</a></li></ul>
      <ul><li><a href='/feeds/author/name'>Feed</a></li><li>Useful reference</li></ul></article>
      """, "https://\(host)/post")
    let wrapper = try #require(doc.select("#wrap").first())
    try wrapper.appendElement("h2").attr("itemprop", "headline").text("Headline")
    let body = try #require(doc.body())
    try SiteRuleRegistry(document: doc).applySerializationRules(to: body)
    #expect(try body.select("ul").count == (host == "citylab.com" ? 1 : 2))
    #expect(try body.text().contains("Useful reference"))
    #expect(try body.select("time").text() == (host == "citylab.com" ? "2:12 PM +03:00" : ""))
    #expect(try body.text().contains("Headline"))
  }

  @Test(arguments: ["en.wikipedia.org", "example.org"])
  func `a formula wrapper must not change inline math or a gallery`(host: String) throws {
    let references = String(repeating: "<a href='/wiki/reference'>Ref</a>", count: 20)
    let math = "<img src='/media/math/render/svg/1'>"
    let doc = try SwiftSoup.parse("""
      \(references)
      <article><p>\(math)</p><p>Inline \(math)</p><p>\(math)<img src='diagram.jpg'></p><div><p>\(math)</p></div></article>
      """, "https://\(host)/post")
    let body = try #require(doc.body())
    let rules = SiteRuleRegistry(document: doc)
    try rules.applySerializationRules(to: body)
    let first = try body.html()
    try rules.applySerializationRules(to: body)
    #expect(try body.html() == first)
    #expect(try body.select("article > div > p").count == (host == "en.wikipedia.org" ? 2 : 1))
    #expect(try body.select("img").count == 5)
  }
}
