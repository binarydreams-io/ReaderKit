// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
@testable import Readability
import SwiftSoup
import Testing

/// Tests for ArticleCleaner functionality
@Suite("Article Cleaner Tests")
struct ArticleCleanerTests {

  // MARK: - setNodeTag Tests

  @Test
  func `setNodeTag changes tag name`() throws {
    let html = "<div class='test' id='myid'>Content</div>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let div = try #require(doc.select("div").first())

    let p = try DOMHelpers.setNodeTag(div, newTag: "p")

    #expect(p.tagName().lowercased() == "p")
    #expect(p.hasClass("test"))
    #expect(p.id() == "myid")
    #expect(try p.text() == "Content")
  }

  @Test
  func `setNodeTag preserves mixed child node order without duplication`() throws {
    let html = "<div id='x'>A<span>1</span><!--note--><em>2</em>B</div>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let div = try #require(doc.select("div").first())

    let p = try DOMHelpers.setNodeTag(div, newTag: "p")

    #expect(p.tagName().lowercased() == "p")
    #expect(p.id() == "x")
    let childNodes = p.getChildNodes()
    #expect(childNodes.map { $0.nodeName() } == ["#text", "span", "#comment", "em", "#text"])
    #expect((childNodes[0] as? TextNode)?.getWholeText() == "A")
    #expect((childNodes[4] as? TextNode)?.getWholeText() == "B")
  }

  // MARK: - prepArticle Tests

  @Test
  func `prepArticle removes scripts`() throws {
    let html = "<article><p>Text</p><script>alert('x')</script></article>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let scripts = try article.select("script")
    #expect(scripts.isEmpty())
  }

  @Test
  func `prepArticle removes hidden elements`() throws {
    // Test with hidden attribute
    let html = "<article><p>Text</p><p hidden>Hidden</p><p aria-hidden='true'>Aria Hidden</p></article>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let paragraphs = try article.select("p")
    #expect(paragraphs.count == 1)
  }

  @Test
  func `prepArticle strictly removes aria-hidden fallback-image elements`() throws {
    let html = "<article><p>Text</p><p aria-hidden='true' class='fallback-image'>Math</p></article>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let paragraphs = try article.select("p")
    #expect(paragraphs.count == 1)
    #expect(try paragraphs.first()?.text() == "Text")
  }

  @Test
  func `prepArticle removes short role-note main-article callout`() throws {
    let html = """
    <article>
      <p>Lead paragraph with enough text to survive cleanup and extraction behavior.</p>
      <div role="note"><p>Main article: <a href="/wiki/Firefox">Firefox</a></p></div>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    #expect(try (article.select("div[role=note]").isEmpty()) == true)
    #expect(try (article.select("a[href=/wiki/Firefox]").isEmpty()) == true)
  }

  @Test
  func `prepArticle removes mksite leading publication cluster before lead media`() throws {
    let html = """
    <html>
    <head>
      <meta name="generator" content="mksite.c and my keyboard">
    </head>
    <body>
      <main>
        <b title="Publication"><time>2026-04-18</time></b> (<a href="/tags/programming/">Programming</a>)
        <p></p>
        <img src="/projects/mcufont/demo.png" alt="Some example text in this font.">
        <center><a href="/projects/mcufont/mcufont.h">Font data (C header)</a></center>
        <p>All characters fit within a 5 pixel square, and are intended to be drawn on a 6x6 grid. The design is based off of a compact pixel font and provides enough prose, commas, and descriptive detail to survive cleanup.</p>
        <p>Five by five is actually big enough to draw most lowercase letters one pixel shorter, making them visually distinct from uppercase while keeping the fixture realistic.</p>
      </main>
    </body>
    </html>
    """
    let doc = try SwiftSoup.parse(html, "https://maurycyz.com/projects/mcufont/")
    let article = try #require(doc.select("main").first())

    let cleaner = ArticleCleaner(options: .default, rules: SiteRuleRegistry(document: doc))
    try cleaner.prepArticle(article)

    #expect(try (article.select("b[title=Publication]").isEmpty()) == true)
    #expect(try (article.select("a[href*=tags]").isEmpty()) == true)
    #expect(try (article.select("img[src=\"/projects/mcufont/demo.png\"]").isEmpty()) == false)
    #expect(try (article.select("center a[href=\"/projects/mcufont/mcufont.h\"]").isEmpty()) == false)
    #expect(article.children().first?.tagName().lowercased() == "img")
  }

  @Test
  func `prepArticle converts divs without block children to p`() throws {
    let html = "<article><div>Just text content</div></article>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let divs = try article.select("div")
    let ps = try article.select("p")

    #expect(divs.isEmpty())
    #expect(ps.count == 1)
    #expect(try ps.first()?.text() == "Just text content")
  }

  @Test
  func `prepArticle wraps mixed phrasing runs without reordering`() throws {
    let html = "<article><div>alpha <span>beta</span><h2>head</h2> gamma <em>delta</em></div></article>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let div = try #require(article.select("div").first())
    let blockChildren = div.children()
    #expect(blockChildren.count == 3)
    #expect(blockChildren[0].tagName().lowercased() == "p")
    #expect(blockChildren[1].tagName().lowercased() == "h2")
    #expect(blockChildren[2].tagName().lowercased() == "p")

    #expect(try blockChildren[0].text() == "alpha beta")
    #expect(try blockChildren[1].text() == "head")
    #expect(try blockChildren[2].text() == "gamma delta")
    #expect(try div.text() == "alpha beta head gamma delta")
  }

  @Test
  func `prepArticle removes teads in-read ad shell`() throws {
    let html = """
    <article>
        <div id="storytext">
            <p>Paragraph one</p>
            <div class="teads-inread">
                <span>ADVERTISING</span>
                <span>inRead</span>
                <span>invented by Teads</span>
            </div>
            <p>Paragraph two</p>
        </div>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default, rules: SiteRuleRegistry(sourceURL: URL(string: "https://www.cnn.com/2026/01/01/example/index.html")))
    try cleaner.prepArticle(article)

    #expect(try article.text().contains("Paragraph one"))
    #expect(try article.text().contains("Paragraph two"))
    #expect(try (article.text().lowercased().contains("invented by teads")) == false)
  }

  @Test
  func `prepArticle removes Washington Post gallery embeds`() throws {
    let html = """
    <article>
        <div id="gallery-embed_1417452270618_709">interactive gallery</div>
        <p>Body paragraph</p>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    #expect(try article.select("div[id^=gallery-embed_]").isEmpty())
    #expect(try article.text().contains("Body paragraph"))
  }

  @Test
  func `prepArticle removes Substack discussion and subscribe footer modules`() throws {
    let html = """
    <article>
        <div>
            <p>Main body paragraph.</p>
        </div>
        <div id="discussion">
            <h4>Discussion about this post</h4>
            <div id="substack-comments">
                <div data-test-id="comment-input">
                    <form></form>
                </div>
                <div role="article" aria-label="Comment by reader">
                    <p>This should not survive extraction.</p>
                </div>
            </div>
            <a class="more-comments" href="https://example.substack.com/p/example/comments">53 more comments...</a>
        </div>
        <div>
            <h3>Ready for more?</h3>
            <form action="/api/v1/free?nojs=true" method="post">
                <input type="hidden" name="source" value="subscribe_footer">
                <input type="email" name="email">
            </form>
        </div>
        <div aria-label="Top Posts Footer" role="region">
            <p class="portable-archive-empty">No posts</p>
        </div>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default, rules: SiteRuleRegistry(sourceURL: URL(string: "https://example.substack.com/p/example")))
    try cleaner.prepArticle(article)

    #expect(try (article.select("div#discussion").isEmpty()) == true)
    #expect(try (article.text().contains("This should not survive extraction.")) == false)
    #expect(try (article.text().contains("53 more comments")) == false)
    #expect(try (article.text().contains("Ready for more?")) == false)
    #expect(try (article.text().contains("No posts")) == false)
    #expect(try (article.select("form[action*=\"/api/v1/free?nojs=true\"]").isEmpty()) == true)
    #expect(try (article.select("div[aria-label=\"Top Posts Footer\"]").isEmpty()) == true)
    #expect(try article.text().contains("Main body paragraph."))
  }

  @Test
  func `postProcessArticle normalizes Substack Twitter2ToDOM widgets`() throws {
    let html = """
    <article>
      <a href="https://x.com/sample/status/7" data-component-name="Twitter2ToDOM">
        <div data-attrs='{"full_text":"The garden is in bloom.","username":"sample","name":"Example Author","date":"2026-04-09T10:57:18.000Z","photos":[{"img_url":"https://cdn.example/flowers.jpg"}]}'>
          <p>Example Author @sample</p>
          <p>The garden is in bloom.</p>
          <p><img src="https://cdn.example/flowers.jpg"></p>
          <p>83 Views · 5 Reposts</p>
        </div>
      </a>
    </article>
    """
    let doc = try SwiftSoup.parse(html, "https://example.substack.com/p/example")
    let article = try #require(doc.select("article").first())
    let cleaner = ArticleCleaner(options: .default, rules: SiteRuleRegistry(document: doc))
    try cleaner.postProcessArticle(article)

    let blockquote = try #require(article.select("blockquote").first())
    #expect(try article.select("a[data-component-name=Twitter2ToDOM]").isEmpty())
    #expect(try blockquote.attr("cite") == "https://x.com/sample/status/7")
    #expect(try blockquote.text().contains("The garden is in bloom."))
    #expect(try blockquote.text().contains("Example Author (@sample) on X, Apr 9, 2026"))
    #expect(try !article.text().contains("83 Views"))
    #expect(try !article.text().contains("5 Reposts"))
    #expect(try blockquote.select("img").attr("src") == "https://cdn.example/flowers.jpg")
  }

  @Test
  func `prepArticle removes view-graphic promo block after gallery cleanup`() throws {
    let html = """
    <article>
        <div>
            <p>
                <a href="http://www.washingtonpost.com/world/example_graphic.html"><img src="https://example.com/a.jpg"></a>
                <a href="http://www.washingtonpost.com/world/example_graphic.html">View Graphic</a>
            </p>
        </div>
        <p><span>Map: Flow of foreign fighters to Syria</span></p>
    </article>
    """
    let doc = try SwiftSoup.parse(html, "https://www.washingtonpost.com/news")
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default, rules: SiteRuleRegistry(document: doc))
    try cleaner.prepArticle(article)

    #expect(try (article.text().lowercased().contains("view graphic")) == false)
    #expect(try article.text().contains("Map: Flow of foreign fighters to Syria"))
  }

  @Test
  func `prepArticle promotes floated paragraph-leading image to figure`() throws {
    let html = """
    <article>
        <p><img src="https://example.com/lead.jpg" style="float: left; margin: 0 12px 12px 0;">Leading text.</p>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let children = article.children()
    #expect(children.count == 2)
    #expect(children[0].tagName().lowercased() == "figure")
    #expect(children[1].tagName().lowercased() == "p")
    #expect(try (article.select("figure > img[src=\"https://example.com/lead.jpg\"]").isEmpty()) == false)
    #expect(try children[1].text() == "Leading text.")
  }

  @Test
  func `prepArticle splits paragraph around floated middle image`() throws {
    let html = """
    <article>
        <p>Before <img src="https://example.com/middle.jpg" style="display:block; float:right; margin-left: 12px;"> after.</p>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let children = article.children()
    #expect(children.count == 3)
    #expect(children[0].tagName().lowercased() == "p")
    #expect(children[1].tagName().lowercased() == "figure")
    #expect(children[2].tagName().lowercased() == "p")
    #expect(try children[0].text() == "Before")
    #expect(try children[2].text() == "after.")
    #expect(try (article.select("figure > img[src=\"https://example.com/middle.jpg\"]").isEmpty()) == false)
  }

  @Test
  func `prepArticle preserves inline wrappers when promoting floated image`() throws {
    let html = """
    <article>
        <p><strong><img src="https://example.com/name.jpg" style="float: left;">John Calhoun:</strong>&nbsp;Hello world.</p>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let children = article.children()
    #expect(children.count == 2)
    #expect(children[0].tagName().lowercased() == "figure")
    #expect(children[1].tagName().lowercased() == "p")
    #expect(try (children[1].select("strong").first()?.text()) == "John Calhoun:")
    let normalizedText = try children[1].text()
      .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    #expect(normalizedText == "John Calhoun: Hello world.")
  }

  @Test
  func `prepArticle promotes floated paragraph-trailing image to figure`() throws {
    let html = """
    <article>
        <p>Trailing text <img src="https://example.com/end.jpg" style="float:right"></p>
    </article>
    """
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    let children = article.children()
    #expect(children.count == 2)
    #expect(children[0].tagName().lowercased() == "p")
    #expect(children[1].tagName().lowercased() == "figure")
    #expect(try children[0].text() == "Trailing text")
    #expect(try (article.select("figure > img[src=\"https://example.com/end.jpg\"]").isEmpty()) == false)
  }

  // MARK: - cleanStyles Tests

  @Test
  func `cleanStyles removes presentational attributes`() throws {
    let html = "<p style='color:red' align='center'>Text</p>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let p = try #require(doc.select("p").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(p)

    #expect(!p.hasAttr("style"))
    #expect(!p.hasAttr("align"))
  }

  @Test
  func `cleanStyles preserves classes when preservesClasses is true`() throws {
    let html = "<p class='content main'>Text</p>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let p = try #require(doc.select("p").first())

    let options = ReadabilityOptions(preservesClasses: true)
    let cleaner = ArticleCleaner(options: options)
    try cleaner.prepArticle(p)

    #expect(try p.className() == "content main")
  }

  // MARK: - fixLazyImages Tests

  @Test
  func `fixLazyImages converts data-src to src`() throws {
    let html = "<img data-src='image.jpg' alt='Test'>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let img = try #require(doc.select("img").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(img)

    let src = try img.attr("src")
    #expect(src == "image.jpg")
  }

  // MARK: - simplifyNestedElements Tests

  @Test
  func `simplifyNestedElements removes empty elements`() throws {
    let html = "<article><div></div><p>Content</p></article>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let article = try #require(doc.select("article").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.prepArticle(article)

    // Empty div should be removed
    let divs = try article.select("div:empty")
    #expect(divs.isEmpty())
  }

  // MARK: - handleSingleCellTables Tests

  @Test
  func `handleSingleCellTables converts single cell tables`() throws {
    let html = "<table><tr><td>Cell content</td></tr></table>"
    let doc = try SwiftSoup.parseBodyFragment(html)
    let table = try #require(doc.select("table").first())

    let cleaner = ArticleCleaner(options: .default)
    try cleaner.handleSingleCellTables(table)

    // Table should be replaced with p or div
    let tables = try doc.select("table")
    #expect(tables.isEmpty())
  }

  @Test(arguments: [
    ("<td rowspan='10'>A</td><td>B</td>", true),
    ("<td colspan='5'>A</td><td>B</td>", true),
    ("<td colspan='\(Int.max)'>A</td><td rowspan='\(Int.max)'>B</td>", true),
    ("<td colspan='-4'>A</td><td rowspan='invalid'>B</td>", false)
  ])
  func `table classification uses only valid spans from cells`(cells: String, isData: Bool) throws {
    let doc = try SwiftSoup.parseBodyFragment("<table><tr>\(cells)</tr><tr><td>C</td></tr></table>")
    let table = try #require(doc.select("table").first())
    let cleaner = ArticleCleaner(options: .default)
    try cleaner.markDataTables(doc)
    #expect(cleaner.dataTableNodeIDs.contains(ObjectIdentifier(table)) == isData)
  }

  @Test(arguments: [("example[.]org/video", true), ("example[.]org/audio", false), ("[", false)])
  func `custom video patterns match only source attributes and reject malformed patterns`(pattern: String, kept: Bool) throws {
    let doc = try SwiftSoup.parseBodyFragment("<iframe src='https://example.org/video' title='example.org/audio'></iframe>")
    let cleaner = ArticleCleaner(options: .init(allowedVideoURLPattern: pattern))
    try cleaner.removeDisallowedEmbeds(doc)
    #expect(try doc.select("iframe").isEmpty() != kept)
  }

  @Test(arguments: [10, 500, 3000])
  func `share controls disappear without losing nested media or captions`(threshold: Int) throws {
    let doc = try SwiftSoup.parseBodyFragment("""
    <article>
      <div class="share-photo"><figure><img src="pic.jpg"><figcaption>Photo</figcaption></figure></div>
      <div class="share-buttons"><a href="send">Send</a></div>
    </article>
    """)
    let article = try #require(doc.select("article").first())
    let cleaner = ArticleCleaner(options: .init(minimumCharacterCount: threshold))
    try cleaner.prepArticle(article)
    #expect(try article.select("img[src=pic.jpg]").count == 1)
    #expect(try article.text() == "Photo")
  }

  @Test(arguments: [("en.wikipedia.org", false), ("wikipedia.org.example.org", true), ("example.org", true)])
  func `Wikipedia short notes stay on unrelated hosts and media survives`(host: String, keepNote: Bool) throws {
    let doc = try SwiftSoup.parse("""
      <article><p>First</p><div role="note">Main article: Test</div>
      <div role="note">See also: Image<img src="image.jpg"></div><p>Last</p></article>
      """, "https://\(host)/story")
    let article = try #require(doc.select("article").first())
    let cleaner = ArticleCleaner(options: .default, allowConditionalCleaning: false, rules: SiteRuleRegistry(document: doc))
    try cleaner.prepArticle(article)
    let text = try article.text()
    #expect(text.contains("Main article: Test") == keepNote)
    #expect(text.contains("See also: Image"))
    #expect(try article.select("img").count == 1)
  }

  @Test
  func `lazy figures transfer every source to one image and keep existing images`() throws {
    let doc = try SwiftSoup.parseBodyFragment("""
      <figure id="a" data-src="photo.jpg" data-srcset="small.jpg, large.jpg 2x"></figure>
      <figure id="b" data-src="other.jpg"><img src="first.jpg"></figure>
      <figure id="c" data-srcset="fallback.jpg 1x, full.jpg 2x"></figure>
      """)
    let cleaner = ArticleCleaner(options: .default)
    try cleaner.fixLazyImages(doc)
    try cleaner.fixLazyImages(doc)
    #expect(try doc.select("img").count == 3)
    #expect(try doc.select("#a img").attr("src") == "photo.jpg")
    #expect(try doc.select("#a img").attr("srcset") == "small.jpg, large.jpg 2x")
    #expect(try doc.select("#b img").attr("src") == "first.jpg")
    #expect(try doc.select("#c img").attr("srcset") == "fallback.jpg 1x, full.jpg 2x")
  }

  @Test
  func `a tiny placeholder needs a usable alternate source`() throws {
    let doc = try SwiftSoup.parseBodyFragment("""
      <img id="a" src="data:image/gif;base64,AB" alt="photo.jpg">
      <img id="b" src="data:image/gif;base64,AB" data-src="photo.jpg">
      <img id="c" src="data:image/svg+xml;base64,AB" data-src="photo.jpg">
      <img id="d" src="data:image/gif;base64,AB" srcset="photo.jpg 1x">
      """)
    try ArticleCleaner(options: .default).fixLazyImages(doc)
    #expect(try doc.select("#a").attr("src") == "data:image/gif;base64,AB")
    #expect(try doc.select("#b").attr("src") == "photo.jpg")
    #expect(try doc.select("#c").attr("src") == "data:image/svg+xml;base64,AB")
    #expect(try doc.select("#d").attr("src").isEmpty)
    #expect(try doc.select("#d").attr("srcset") == "photo.jpg 1x")
  }

  @Test(arguments: [true, false])
  func `trimming never crosses the inner edge of a boundary wrapper`(leading: Bool) throws {
    let edge = "<div><hr><section><p>First</p><br></section><hr></div>"
    let middle = "<p>Other paragraph</p>"
    let html = leading ? edge + middle : middle + edge
    let doc = try SwiftSoup.parseBodyFragment(html)
    let root = try #require(doc.body())
    try ArticleCleaner(options: .default).trimBoundaryNonContent(root)
    #expect(try root.select("hr").count == 1)
    #expect(try root.select("br").count == (leading ? 1 : 0))
    #expect(try root.select("p").count == 2)
  }

  @Test
  func `boundary trimming preserves media and removes empty wrappers at both ends`() throws {
    let residue = "<div><header><!-- x --><br><span> </span></header><aside><h3> </h3></aside></div>"
    let html = residue + "<p><img src='hero.jpg'></p><hr><p><video src='movie.mp4'></video></p>" + residue
    let doc = try SwiftSoup.parseBodyFragment(html)
    let root = try #require(doc.body())
    let cleaner = ArticleCleaner(options: .default)
    try cleaner.trimBoundaryNonContent(root)
    let once = try root.html()
    try cleaner.trimBoundaryNonContent(root)
    #expect(try root.html() == once)
    #expect(try root.select("div, header, aside").isEmpty())
    #expect(try root.select("img, video, hr").count == 3)
  }
}
