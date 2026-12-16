// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// A React article can split its lead and body across sibling segments.
/// Only promote within the selected story.
enum QuantaLeadCandidatePromotionRule: CandidatePromotionSiteRule {
  static let id = "quanta-lead-candidate"
  static let hosts: [String]? = ["quantamagazine.org"]

  static func promotedCandidate(from candidate: Element) -> Element? {
    for segment in [candidate] + DOMTraversal.getNodeAncestors(candidate) where containsProse(segment) {
      guard let container = segment.parent(),
            ["article", "section", "div"].contains(container.tagName()) else { continue }
      let preceding = container.children().prefix(while: { $0 !== segment })
      if preceding.contains(where: containsProse) {
        return container
      }
    }
    return nil
  }

  private static func containsProse(_ segment: Element) -> Bool {
    guard segment.tagName() == "div", segment.hasAttr("data-reactid"),
          let paragraph = try? segment.select("p").first(), paragraph.hasText() else { return false }
    return ((try? DOMHelpers.getLinkDensity(segment)) ?? 1) < 0.25
  }
}

enum BreitbartArticleCandidatePromotionRule: CandidatePromotionSiteRule {
  static let id = "breitbart-article-candidate"
  static let hosts: [String]? = ["breitbart.com"]

  static func promotedCandidate(from candidate: Element) -> Element? {
    guard candidate.tagName().uppercased() == "DIV" else { return nil }
    let className = ((try? candidate.className()) ?? "").lowercased()
    guard className.contains("entry-content"),
          let article = candidate.parent(),
          article.tagName().uppercased() == "ARTICLE"
    else {
      return nil
    }

    let articleClass = ((try? article.className()) ?? "").lowercased()
    guard articleClass.contains("the-article") || articleClass.contains("post-") else {
      return nil
    }

    let hasFeaturedFigure = (try? article.select("> header figure.figurearticlefeatured").isEmpty()) == false
    let publishedTimeCount = (try? article.select("> header time[datetime]").count) ?? 0
    guard hasFeaturedFigure, publishedTimeCount >= 2 else {
      return nil
    }

    return article
  }
}

enum FirefoxNightlyContainerCandidatePromotionRule: CandidatePromotionSiteRule {
  static let id = "firefox-nightly-container-candidate"
  static let hosts: [String]? = ["nightly.mozilla.org"]

  static func promotedCandidate(from candidate: Element) -> Element? {
    let chain = [candidate] + DOMTraversal.getNodeAncestors(candidate, maxDepth: 8)
    for node in chain {
      let tag = node.tagName().uppercased()
      guard tag == "MAIN" || tag == "DIV",
            node.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "content",
            let article = (try? node.select("> div.content > article[id^=post-]").first()) ?? nil
      else {
        continue
      }
      let hasNightlyMarkers = ((try? article.select("a[href*=\"bugzilla.mozilla.org\"], a[href*=\"blog.nightly.mozilla.org\"]").isEmpty()) == false)
      guard hasNightlyMarkers else { continue }
      return node
    }
    return nil
  }
}

enum CityLabArticleContainerCandidateRule: CandidatePromotionSiteRule, CandidateProtectionSiteRule {
  static let id = "citylab-article-container-candidate"
  static let hosts: [String]? = ["citylab.com"]

  static func promotedCandidate(from candidate: Element) -> Element? {
    let section: Element
    if candidate.tagName().lowercased() == "div", candidate.children().count == 1,
       let child = candidate.children().first
    {
      section = child
    } else {
      section = candidate
    }
    guard section.tagName().lowercased() == "section",
          section.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "article-section-1",
          let parent = candidate.parent(), parent.tagName().lowercased() == "article",
          (try? parent.attr("itemtype").lowercased().contains("newsarticle")) == true else { return nil }
    return parent
  }

  static func shouldKeepCandidate(_ current: Element) -> Bool {
    guard current.tagName().lowercased() == "article" else { return false }
    let itemtype = ((try? current.attr("itemtype")) ?? "").lowercased()
    guard itemtype.contains("newsarticle") else {
      return false
    }

    return (try? current.select("> section#article-section-1").isEmpty()) == false
  }
}

enum SimonWillisonBeatCandidatePromotionRule: CandidatePromotionSiteRule {
  static let id = "simonwillison-beat-candidate"
  static let hosts: [String]? = ["simonwillison.net"]

  static func promotedCandidate(from candidate: Element) -> Element? {
    for element in [candidate] + DOMTraversal.getNodeAncestors(candidate) {
      if element.hasClass("beat"), let parent = element.parent(),
         parent.hasClass("entry"), parent.hasClass("entryPage"),
         element.children().contains(where: { $0.hasClass("beat-content") })
      {
        return element
      }
      if element.hasClass("entry"), element.hasClass("entryPage") {
        return try? element.select("> div.beat:has(> div.beat-content)").first()
      }
    }
    return nil
  }
}

/// Keeps NYTimes's `article#story` container from being promoted into an outer
/// layout wrapper by standard alternative-ancestor/single-child promotion.
///
/// SiteRule Metadata:
/// - Scope: NYTimes article pages
/// - Phase: candidate protection
/// - Trigger: `article#story`
/// - Evidence: `realworld/nytimes-1` through `nytimes-4`
enum NYTimesArticleStoryCandidateProtectionRule: CandidateProtectionSiteRule {
  static let id = "nytimes-article-story-candidate"
  static let hosts: [String]? = ["nytimes.com"]

  static func shouldKeepCandidate(_ current: Element) -> Bool {
    guard current.tagName().uppercased() == "ARTICLE" else { return false }
    let id = current.id().trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return id == "story"
  }
}
