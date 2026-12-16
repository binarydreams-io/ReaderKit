// Copyright 2026 Binary Dreams, LLC.
// SPDX-License-Identifier: Apache-2.0

import Foundation
@testable import Readability
import SwiftSoup
import Testing

@Suite("Site cleanup boundaries")
struct SiteCleanupTests {
  private func clean(_ html: String, on host: String, phase: ArticleCleanerSiteRulePhase = .unwantedElements) throws -> Element {
    let doc = try SwiftSoup.parse(html, "https://\(host)/story")
    let body = try #require(doc.body())
    try SiteRuleRegistry(document: doc).applyArticleCleanerRules(phase: phase, to: body)
    return body
  }

  @Test(arguments: ["www.nytimes.com", "nytimes.com.example.org"])
  func `related links keep distinct card and section limits`(host: String) throws {
    let link = "<a href='/more?module=RelatedLinks&amp;pgtype=Article'>Related article</a>"
    let html = """
      <div><div id="card">\(link)</div>
      <div id="mixed">\(link)<a href="/reference">Other</a></div>
      <div id="photo"><img src="photo.jpg">\(link)</div></div>
      <section><div id="links">\(link)\(link)</div><div id="headed"><h2>Section</h2>\(link)</div></section>
      """
    let body = try clean(html, on: host, phase: .preConversion)
    let matches = host == "www.nytimes.com"
    #expect(try body.select("#card, #links").count == (matches ? 0 : 2))
    #expect(try body.select("#mixed, #headed").count == 2)
    #expect(try body.select("#photo img").count == 1)
  }

  @Test(arguments: ["fabiensanglard.net", "example.org"])
  func `only a leading author banner is eligible`(host: String) throws {
    let heading = "<br><center><a href='/'>Fabien Sanglard</a></center><br><p>Date</p><hr>"
    let article = "<p>Body</p>"
    let leading = try clean(heading + article, on: host)
    #expect(try leading.text().contains("Date") == (host != "fabiensanglard.net"))
    #expect(try leading.text().contains("Body"))
    let middle = try clean(article + heading + "<p>More</p>", on: host)
    #expect(try middle.text().contains("Body"))
  }

  @Test(arguments: ["www.macrumors.com", "macrumors.com.example.org"])
  func `a newsletter form cannot remove a parent with article text`(host: String) throws {
    let html = """
      <div><p>Context before the form</p>
        <form id="mc-embedded-subscribe-form">Leave this field empty</form>
        <p>Context after the form</p></div>
      """
    let body = try clean(html, on: host)
    #expect(try body.select("form").isEmpty() == (host == "www.macrumors.com"))
    #expect(try body.select("p").count == 2)
  }

  @Test(arguments: ["theverge.com", "example.org"])
  func `only identical zoom wrappers are duplicates`(host: String) throws {
    let a = "<div><figure><img data-nimg='1' src='image.jpg'><figcaption>A</figcaption></figure></div>"
    let b = a.replacingOccurrences(of: ">A<", with: ">B<")
    let body = try clean("<div class='gallery'>\(a)\(a)\(b)</div>", on: host, phase: .postProcess)
    #expect(try body.select("figcaption").map { try $0.text() } == (host == "theverge.com" ? ["A", "B"] : ["A", "A", "B"]))
  }

  @Test(arguments: ["engadget.com", "example.org"])
  func `a slideshow icon can go without removing text next to a price`(host: String) throws {
    let html = """
      <div>Before<p>From $10</p>After</div>
      <div><svg><use xlink:href="#icon-slideshow"></use></svg>7</div>
      """
    let body = try clean(html, on: host)
    #expect(try body.text().contains("Before"))
    #expect(try body.text().contains("After"))
    #expect(try body.select("svg").isEmpty() == (host == "engadget.com"))
  }

  @Test(arguments: ["www.nytimes.com", "example.org"])
  func `news collections retain distinct summaries and later lists`(host: String) throws {
    let summary = "<div><h2><a href='/story'>Title</a></h2><p>First line</p><p>Second line</p></div>"
    let list = "<ol><li><article><figure><img src='photo.jpg'></figure>\(summary)</article></li></ol>"
    let html = """
      <section><header><h2>Opinión</h2></header>\(list)</section>
      <section id="collection-highlights-container"><div><h2>News</h2>\(list)</div>
      <div><ol><li>Extra item</li></ol></div></section>
      """
    let body = try clean(html, on: host, phase: .postProcess)
    #expect(try body.select("article p").count == 4)
    #expect(try body.text().contains("Extra item"))
    #expect(try body.select("div#collection-highlights-container").count == (host == "example.org" ? 0 : 1))
  }

  @Test
  func `article content cannot be rebuilt from a remembered example`() throws {
    let city = try clean("""
      <div><meta itemprop="mainEntityOfPage" content="https://citylab.com/news">
      <section id="article-section-4"><p>First</p><p>Second</p></section></div>
      """, on: "citylab.com", phase: .postProcess)
    #expect(try city.text() == "First Second")

    let wiki = try clean("""
      <h2>Hermitian matrix</h2><p>The Hermitian complex</p>
      <ul><li>If n orthonormal eigenvectors are known</li>
      <li>For an arbitrary complex valued vector</li></ul>
      """, on: "en.wikipedia.org", phase: .postProcess)
    #expect(try wiki.select("li").count == 2)
  }

  @Test(arguments: ["cnet.com", "example.org"])
  func `a playlist can be removed without deleting articles with inline links`(host: String) throws {
    let html = """
      <div class='playlist overlay'>Video controls</div>
      <div><p>I read <a href='/book'>a book</a>.</p><p>My <a href='/notes'>notes</a> follow.</p><img src='photo.jpg'></div>
      """
    let body = try clean(html, on: host)
    #expect(try body.select("p").count == 2)
    #expect(try body.select("img").count == 1)
    #expect(try body.select(".playlist").count == (host == "cnet.com" ? 0 : 1))
  }

  @Test
  func `intentionally repeated images on either side of another block stay in place`() throws {
    let card = "<div><figure><img data-nimg='1' src='photo.jpg'></figure></div>"
    let body = try clean("<div class='gallery'>\(card)<p>Between images</p>\(card)Note\(card)</div>", on: "theverge.com", phase: .postProcess)
    #expect(try body.select("img").count == 3)
  }

  @Test(arguments: [
    ("berthub.eu", "<nav id='main-menu' aria-label='Main Menu'><a class='screen-reader-text' href='#content'>Skip</a></nav>", "#main-menu a"),
    ("mozilla.org", "<div id='main-content'><div id='intro'></div><div id='customizers-wrapper'></div><div id='sync' class='ga-section' data-ga-label='sync'></div></div>", "#sync"),
    ("seattletimes.com", "<div data-section='rail'><ul><li><a>One</a></li><li><a>Two</a></li><li><a>Three</a></li></ul></div>", "[data-section]"),
    ("yahoo.com", "<section id='mediacontentbreakingnews'><div class='bd'>Breaking</div></section><ul id='topics'></ul>", "div.bd, #topics"),
    ("webmd.com", "<div class='reviewedBy_fmt'>Reviewed by</div><div class='slideshow_links_rdr'>Slides</div>", ".reviewedBy_fmt, .slideshow_links_rdr"),
    ("folha.uol.com.br", "<div><div class='js-gallery-widget'><figure class='gallery-widget-pre'>Teaser</figure></div></div>", ".gallery-widget-pre"),
    ("washingtonpost.com", "<div><p><a href='map_graphic.html'><img src='map.jpg'></a><a href='map_graphic.html'>View graphic</a></p></div>", "img")
  ])
  func `only the matching publication loses its navigation or promo`(host: String, markup: String, selector: String) throws {
    try verifyRemoval(host: host, markup: markup, selector: selector, phase: .unwantedElements)
  }

  @Test(arguments: [
    ("johndcook.com", "<div><h2>Related Posts</h2><ul><li><a href='related'>Story</a></li></ul></div>", "h2, ul"),
    ("dfarq.homeip.net", "<div data-services='share' data-backendurl='/share_counts'>If you found this post informative or helpful, please share it!</div><div id='disqus'></div>", "div"),
    ("tomrenner.com", "<ul><li><a href='/tags/engineering'>Engineering</a></li></ul>", "ul"),
    ("simonwillison.net", "<div id='secondary'>This is a quotation collected by Simon Willison</div><div id='primary'><div><h2>Recent articles</h2></div></div>", "#primary h2"),
    ("yahoo.com", "<section id='mediacontentstory'><div class='book'><header>Title</header><div class='body'><p>Included</p></div></div></section>", "section#mediacontentstory, div.book")
  ])
  func `post processing uses both the site and the expected structure`(host: String, markup: String, selector: String) throws {
    try verifyRemoval(host: host, markup: markup, selector: selector, phase: .postProcess)
  }

  private func verifyRemoval(host: String, markup: String, selector: String, phase: ArticleCleanerSiteRulePhase) throws {
    let source = "<p>Body remains</p>" + markup
    for site in [host, host + ".example.org"] {
      let body = try clean(source, on: site, phase: phase)
      #expect(try body.select(selector).isEmpty() == (site == host))
      #expect(try body.text().contains("Body remains"))
    }
  }

  @Test
  func `widget cleanup cannot remove surrounding paragraphs or media`() throws {
    let gallery = try clean("""
      <div><p>First</p><div class='js-gallery-widget'><figure class='gallery-widget-pre'>Teaser</figure></div><p>Last</p></div>
      """, on: "folha.uol.com.br")
    #expect(try gallery.text() == "First Last")
    let graphic = try clean("""
      <div>Before <a href='map_graphic.html'>View graphic</a> after<img src='portrait.jpg'></div>
      """, on: "washingtonpost.com")
    #expect(try graphic.select("img").count == 1)
    #expect(try graphic.text().contains("Before"))
  }

  @Test(arguments: ["yahoo.com", "example.org"])
  func `only isolated provider credits are removed from stories`(host: String) throws {
    let source = """
      <div id='mediacontentstory'>
        <div><span class='provider-name'>Provider</span><p>Independent story</p></div>
        <div><span class='provider-name'>Credit</span></div>
        <div><span class='provider-name'>Caption</span><img src='photo.jpg'></div>
        <div class='book'><div class='body'><p>Included</p></div></div>
      </div>
      """
    let story = try clean(source, on: host, phase: .postProcess)
    #expect(try story.text().contains("Credit") == (host != "yahoo.com"))
    #expect(try story.text().contains("Independent story"))
    #expect(try story.text().contains("Included"))
    #expect(try story.select("img").count == 1)
    let breaking = try clean("""
      <div><p><a href='https://abcnews.go.com/GMA/'>Channel</a></p></div>
      <div><p><a href='https://abcnews.go.com/GMA/'>Read</a> the report.</p></div>
      """, on: host)
    #expect(try breaking.text().contains("Channel") == (host != "yahoo.com"))
    #expect(try breaking.text().contains("the report."))
  }

  @Test(arguments: ["engadget.com", "example.org"])
  func `hero and review transformations keep the original paragraphs`(host: String) throws {
    let markup = """
      <div data-eng-bang='1'><figure><img src='photo.jpg'><figcaption>Credit</figcaption></figure></div>
      <div><figure><img src='hero.jpg'></figure></div>
      <div><div>From $9</div><div><ul><li>Pro</li></ul><ul><li>Con</li></ul></div><p>As promised, the review.</p></div>
      """
    let body = try clean(markup, on: host, phase: .postProcess)
    #expect(try body.select("figcaption").text() == "Credit")
    #expect(try body.select("[data-engadget-breakout-type=e2ehero] img[src=hero.jpg]").count == (host == "engadget.com" ? 1 : 0))
    #expect(try body.select("div > div > p").count == (host == "engadget.com" ? 1 : 0))
    #expect(try body.text().contains("As promised"))
  }

  @Test(arguments: ["nytimes.com", "example.org"])
  func `only a matching story continuation link is rescued`(host: String) throws {
    let doc = try SwiftSoup.parse("""
      <div id="story-continues-1"><div class="nocontent"><a href="#story-continues-2">Continue</a></div></div>
      """, "https://\(host)/news")
    let container = try #require(doc.select(".nocontent").first())
    try SiteRuleRegistry(document: doc).rescueFromNoContentContainer(container)
    try container.remove()
    #expect(try doc.select("p > a").count == (host == "nytimes.com" ? 1 : 0))
  }

  @Test(arguments: ["news.substack.com", "example.org"])
  func `only isolated share buttons are removed`(host: String) throws {
    let source = """
      <div class='body markup'>
      <p data-component-name='ButtonCreateButton' data-attrs='{"text":"Share","action":"share"}'>Share</p>
      <p data-component-name='ButtonCreateButton'><a href='?utm_content=share'>Share</a></p>
      <p data-component-name='ButtonCreateButton'><a href='?action=shareholder'>Share</a></p>
      <p data-component-name='ButtonCreateButton'><a href='?action=share'>Share<img src='chart.jpg'></a></p>
      <p data-component-name='ButtonCreateButton'>Subscribe</p>
      </div>
      """
    let body = try clean(source, on: host, phase: .preConversion)
    #expect(try body.select("p").count == (host == "news.substack.com" ? 3 : 5))
    #expect(try body.select("img").count == 1)
    #expect(try body.text().contains("Subscribe"))
  }

  @Test
  func `a navigation prompt cannot delete a whole article section`() throws {
    let prompt = "<a href='#after-mid1'>Continue reading the main story</a>"
    let paper = try clean("""
      <div id='mid1-wrapper'>\(prompt)</div>
      <div id='mid2-wrapper'>\(prompt)<p>Body remains.</p></div>
      <div id='mid3-wrapper' type='rank'>\(prompt)<img src='art.jpg'></div>
      """, on: "nytimes.com")
    #expect(try paper.select("#mid1-wrapper").isEmpty())
    #expect(try paper.text().contains("Body remains."))
    #expect(try paper.select("img").count == 1)
    let review = "Reviewed by <a href='https://www.webmd.com/reviewer'>Reviewer</a>"
    let health = try clean("""
      <div id='review'>\(review)</div><div>\(review)<p>Body remains.</p></div>
      """, on: "webmd.com")
    #expect(try health.select("#review").isEmpty())
    #expect(try health.text().contains("Body remains."))
  }

  @Test(arguments: ["ehow.com", "example.org"])
  func `profile formatting keeps author information and article paragraphs`(host: String) throws {
    let body = try clean("""
      <section id='FeaturedTombstone' data-module='rcp_tombstone'><h2>Related</h2><ul><li>Promo</li></ul></section>
      <div><h2 itemprop='headline'>Duplicate</h2>
      <div data-type='AuthorProfile'><a id='img-follow-tip'><img src='avatar.jpg'></a>
      <p>Biography</p><time datetime='2026-03-08'>March 8</time></div><div data-score='true'></div></div>
      <header><p>12 people found this helpful</p></header>
      """, on: host)
    let rules = SiteRuleRegistry(sourceURL: URL(string: "https://\(host)/post"))
    try rules.applySerializationRules(to: body)
    let matches = host == "ehow.com"
    #expect(try body.select("h2[itemprop=headline], #FeaturedTombstone ul").isEmpty() == matches)
    #expect(try body.select("header > div > p").count == (matches ? 1 : 0))
    #expect(try body.select("time").text() == "March 8")
    #expect(try body.select("img").count == 1)
    #expect(try body.text().contains("Biography"))
  }
}
