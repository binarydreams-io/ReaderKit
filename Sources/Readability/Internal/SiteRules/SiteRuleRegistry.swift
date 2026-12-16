// SPDX-License-Identifier: Apache-2.0
// Contains material adapted from Mozilla Readability or Neo Lee's swift-readability.
// Modified by Binary Dreams, LLC.

import Foundation
import SwiftSoup

/// One immutable rule selection for the entire document, including detached
/// subtrees and all retries. Within each phase, declaration order is significant.
final class SiteRuleRegistry {
  /// One position in an article-cleaner phase list: either a bespoke rule
  /// type or a data-driven `DeclarativeSiteRule`. Both kinds are interleaved
  /// in the same ordered table because phase order is significant.
  private enum ArticleCleanerRuleEntry {
    case bespoke(ArticleCleanerSiteRule.Type)
    case declarative(DeclarativeSiteRule)

    func appliesTo(host: String?, matches: (SiteRule.Type) -> Bool) -> Bool {
      switch self {
      case let .bespoke(type): matches(type)
      case let .declarative(rule): rule.appliesTo(host: host)
      }
    }

    func apply(to articleContent: Element) throws {
      switch self {
      case let .bespoke(type): try type.clean(articleContent)
      case let .declarative(rule): try rule.apply(to: articleContent)
      }
    }
  }

  struct SiblingInclusionDecision {
    let ruleID: String
    let include: Bool
  }

  struct SiblingExtractionResult {
    let ruleID: String
    let element: Element
  }

  /// The URL supplied by the caller is authoritative. The HTML base is
  /// reserved for links. Only absolute web metadata can identify a cached page.
  private static func sourceURL(for document: Document) -> URL? {
    if let url = URL(string: document.location()), url.host?.isEmpty == false {
      return url
    }
    for tag in ["link", "meta"] {
      let (key, expected, target) = tag == "link" ? ("rel", "canonical", "href") : ("property", "og:url", "content")
      guard let elements = try? document.getElementsByTag(tag) else { continue }
      for element in elements {
        guard let marker = try? element.attr(key).trimmingCharacters(in: .whitespacesAndNewlines),
              marker.lowercased() == expected,
              let value = try? element.attr(target), let url = webURL(value) else { continue }
        return url
      }
    }
    return nil
  }

  private static func webURL(_ raw: String) -> URL? {
    guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
          let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
          url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
    return url
  }

  private let sourceURL: URL?
  private let inspectionContext: InspectionContext?
  private let cleanup: [ArticleCleanerSiteRulePhase: [ArticleCleanerRuleEntry]]
  private let documentRules: [PreExtractionDocumentRule.Type]
  private let serializationRules: [SerializationSiteRule.Type]
  private let bylineRules: [BylineSiteRule.Type]
  private let metadataBylineRules: [MetadataBylineSiteRule.Type]
  private let excerptRules: [ExcerptSiteRule.Type]
  private let textlessRules: [TextlessArticleContentSiteRule.Type]
  private let recoveryRules: [ShortContentFallbackSiteRule.Type]
  private let promotionRules: [CandidatePromotionSiteRule.Type]
  private let protectionRules: [CandidateProtectionSiteRule.Type]
  private let bylineRetentionRules: [BylineContainerRetentionSiteRule.Type]
  private let retentionRules: [UnlikelyCandidateRetentionSiteRule.Type]
  private let headlineRules: [HeadlineTimestampRetentionSiteRule.Type]
  private let rescueRules: [NoContentContainerRescueSiteRule.Type]
  private let siblingRules: [SiblingInclusionSiteRule.Type]
  private let extractionRules: [SiblingExtractSiteRule.Type]
  private let semanticPromotions: [CandidatePromotionSiteRule.Type]

  init(document: Document? = nil, sourceURL: URL? = nil, inspectionContext: InspectionContext? = nil) {
    let source = sourceURL ?? document.flatMap(Self.sourceURL)
    self.sourceURL = source
    self.inspectionContext = inspectionContext
    let host = source?.host

    func matches(_ rule: SiteRule.Type) -> Bool {
      guard SiteRuleHostMatching.matches(rule.hosts, host) else { return false }
      return document.map(rule.matchesLayout) ?? true
    }

    self.cleanup = Catalog.cleanup.mapValues { entries in
      entries.filter { $0.appliesTo(host: host, matches: matches) }
    }
    self.documentRules = Catalog.documentRules.filter(matches)
    self.serializationRules = Catalog.serializationRules.filter(matches)
    self.bylineRules = Catalog.bylineRules.filter(matches)
    self.metadataBylineRules = Catalog.metadataBylineRules.filter(matches)
    self.excerptRules = Catalog.excerptRules.filter(matches)
    self.textlessRules = Catalog.textlessRules.filter(matches)
    self.recoveryRules = Catalog.recoveryRules.filter(matches)
    self.promotionRules = Catalog.promotionRules.filter(matches)
    self.protectionRules = Catalog.protectionRules.filter(matches)
    self.bylineRetentionRules = Catalog.bylineRetentionRules.filter(matches)
    self.retentionRules = Catalog.retentionRules.filter(matches)
    self.headlineRules = Catalog.headlineRules.filter(matches)
    self.rescueRules = Catalog.rescueRules.filter(matches)
    self.siblingRules = Catalog.siblingRules.filter(matches)
    self.extractionRules = Catalog.extractionRules.filter(matches)
    self.semanticPromotions = Catalog.semanticPromotions.filter(matches)
  }

  func applyPreExtractionDocumentRules(to document: Document) throws {
    for rule in documentRules {
      if try rule.apply(to: document, sourceURL: sourceURL) {
        inspectionContext?.recordSiteRuleDecision(
          phase: "pre-extraction", ruleID: rule.id, target: document.body() ?? document,
          action: "apply", reason: "document-changed"
        )
      }
    }
  }

  func applySerializationRules(to articleContent: Element) throws {
    for rule in serializationRules {
      try rule.apply(to: articleContent)
    }
  }

  func applyBylineRules(_ byline: String?, document: Document) throws -> String? {
    try bylineRules.reduce(byline) { value, rule in
      try rule.apply(byline: value, sourceURL: sourceURL, document: document)
    }
  }

  func applyMetadataBylineRules(_ byline: String?, document: Document) throws -> String? {
    try metadataBylineRules.reduce(byline) { value, rule in
      try rule.apply(currentByline: value, document: document)
    }
  }

  func applyExcerptRules(_ excerpt: String?, articleContent: Element) throws -> String? {
    try excerptRules.reduce(excerpt) { value, rule in
      try rule.apply(currentExcerpt: value, articleContent: articleContent)
    }
  }

  func shouldKeepTextlessArticleContent(_ content: Element) throws -> Bool {
    try textlessRules.contains { try $0.shouldKeepTextlessArticleContent(content) }
  }

  func shortContentFallbackArticle(in document: Document) throws -> Element? {
    for rule in recoveryRules {
      if let fallback = try rule.fallbackArticleContent(in: document, sourceURL: sourceURL) {
        inspectionContext?.recordSiteRuleDecision(
          phase: "short-content-fallback", ruleID: rule.id, target: fallback,
          action: "recover", reason: "site-specific-short-article"
        )
        return fallback
      }
    }
    return nil
  }

  func promotedCandidate(from candidate: Element) -> Element? {
    for rule in promotionRules {
      if let promoted = rule.promotedCandidate(from: candidate) {
        inspectionContext?.recordSiteRuleDecision(
          phase: "candidate-promotion", ruleID: rule.id, target: candidate,
          action: "promote", result: promoted, reason: "site-structure"
        )
        return promoted
      }
    }
    return nil
  }

  /// Applied after schema promotion, with a density veto for link-heavy landing pages.
  func semanticAncestor(of candidate: Element) throws -> Element? {
    for rule in semanticPromotions {
      guard let main = rule.promotedCandidate(from: candidate) else { continue }
      let allowed = try DOMHelpers.getLinkDensity(main) <= 0.7
      inspectionContext?.recordSiteRuleDecision(
        phase: "semantic-promotion", ruleID: rule.id, target: candidate,
        action: allowed ? "promote" : "keep", result: allowed ? main : candidate,
        reason: allowed ? "semantic-ancestor" : "link-density"
      )
      if allowed {
        return main
      }
    }
    return nil
  }

  func shouldKeepCandidate(_ candidate: Element) -> Bool {
    protectionRules.contains { $0.shouldKeepCandidate(candidate) }
  }

  func shouldKeepBylineContainer(_ node: Element) throws -> Bool {
    for rule in bylineRetentionRules {
      if try rule.shouldKeepBylineContainer(node) {
        inspectionContext?.recordSiteRuleDecision(
          phase: "byline", ruleID: rule.id, target: node, action: "keep", reason: "author-container"
        )
        return true
      }
    }
    return false
  }

  func shouldKeepUnlikelyCandidate(_ element: Element) -> Bool {
    retentionRules.contains { $0.shouldKeepUnlikelyCandidate(element) }
  }

  func shouldPreserveHeadlineTimestampBlock(_ header: Element) -> Bool {
    headlineRules.contains { $0.shouldPreserveHeadlineTimestampBlock(header) }
  }

  func rescueFromNoContentContainer(_ container: Element) throws {
    for rule in rescueRules {
      try rule.rescue(from: container)
    }
  }

  func applyArticleCleanerRules(phase: ArticleCleanerSiteRulePhase, to content: Element) throws {
    for rule in cleanup[phase, default: []] {
      try rule.apply(to: content)
    }
  }

  /// Returns the explicit sibling inclusion decision, if any site rule produced one.
  func siblingInclusionDecision(
    _ sibling: Element,
    topCandidate: Element
  ) throws -> SiblingInclusionDecision? {
    for rule in siblingRules {
      if let decision = try rule.shouldIncludeSibling(sibling, topCandidate: topCandidate) {
        inspectionContext?.recordSiteRuleDecision(
          phase: SiblingMergeSiteRulePhase.siblingInclude.rawValue,
          ruleID: rule.id,
          target: sibling,
          action: decision ? "include" : "exclude",
          reason: "explicit-decision"
        )
        return SiblingInclusionDecision(ruleID: rule.id, include: decision)
      }
    }
    return nil
  }

  func siblingExtraction(_ sibling: Element, beforeRemoval: Bool = false) throws -> SiblingExtractionResult? {
    for rule in extractionRules {
      if let extracted = try rule.extract(from: sibling, beforeRemoval: beforeRemoval) {
        inspectionContext?.recordSiteRuleDecision(
          phase: beforeRemoval ? "unlikely-candidate" : SiblingMergeSiteRulePhase.leadingAssociatedContent.rawValue,
          ruleID: rule.id,
          target: sibling,
          action: "extract",
          result: extracted,
          reason: "sub-element-extracted"
        )
        return SiblingExtractionResult(ruleID: rule.id, element: extracted)
      }
    }
    return nil
  }
}

/// Lists are kept in execution order. Each array only accepts the corresponding
/// phase protocol, so an incorrectly placed rule is a compile-time error.
extension SiteRuleRegistry {
  private enum Catalog {
    static let documentRules: [PreExtractionDocumentRule.Type] = [
      StandardDiscussionModuleRule.self,
      XeiasoArticleRule.self,
      TelegramPostRule.self
    ]
    static let serializationRules: [SerializationSiteRule.Type] = [
      AntirezProsePreRule.self,
      OneA23GalleryWrapperRule.self,
      MksiteLeadImageFigureRule.self,
      TelegraphCaptionOnlyFigureRule.self,
      CityLabHeadlineTimestampRule.self,
      BuzzFeedLeadImageSuperlistRule.self,
      ArsIntroHeaderWrapperRule.self,
      FirefoxNightlyHeaderPlaceholderRule.self,
      WikipediaMathDisplayBlockRule.self,
      EHowFoundHelpfulHeaderRule.self,
      QQVoteContainerRule.self,
      BreitbartHeaderMediaRule.self,
      QuantaTopReactIDRule.self,
      HukumusumeLegacyFileURLRule.self,
      XkcdComicImageSourceRule.self,
      XeiasoArticleRule.self,
      NYTimesSplitPrintInfoRule.self
    ]
    static let bylineRules: [BylineSiteRule.Type] = [
      WebMDBylineRule.self,
      QuantaBylineDateRule.self,
      HeraldSunUppercaseBylineRule.self,
      YahooBylineTimeRule.self,
      RoyalRoadFollowAuthorBylineRule.self,
      TumblrBlogHandleBylineRule.self,
      WikiaBylineTimeSuffixRule.self,
      XkcdBylineRule.self
    ]
    static let metadataBylineRules: [MetadataBylineSiteRule.Type] = [
      AntirezBylineRule.self,
      FirefoxNightlyBylineRule.self,
      TelegramPostRule.self
    ]
    static let excerptRules: [ExcerptSiteRule.Type] = [
      AntirezExcerptRule.self,
      XkcdComicExcerptRule.self
    ]
    static let textlessRules: [TextlessArticleContentSiteRule.Type] = [
      XkcdTextlessComicContentRule.self,
      TelegramPostRule.self
    ]
    static let recoveryRules: [ShortContentFallbackSiteRule.Type] = [
      OneA23GalleryShortArticleRule.self,
      XeiasoArticleRule.self,
      TelegramPostRule.self
    ]
    static let promotionRules: [CandidatePromotionSiteRule.Type] = [
      XkcdComicCandidateRule.self,
      QuantaLeadCandidatePromotionRule.self,
      BreitbartArticleCandidatePromotionRule.self,
      FirefoxNightlyContainerCandidatePromotionRule.self,
      CityLabArticleContainerCandidateRule.self,
      XeiasoArticleRule.self,
      SimonWillisonBeatCandidatePromotionRule.self,
      DevBlogsArticleCandidateRule.self
    ]
    static let protectionRules: [CandidateProtectionSiteRule.Type] = [
      CityLabArticleContainerCandidateRule.self,
      MacRumorsMainContentCandidateRule.self,
      XeiasoArticleRule.self,
      NYTimesArticleStoryCandidateProtectionRule.self
    ]
    static let bylineRetentionRules: [BylineContainerRetentionSiteRule.Type] = [
      EHowAuthorProfileBylineRetentionRule.self,
      WebMDAuthorBylineRetentionRule.self
    ]
    static let retentionRules: [UnlikelyCandidateRetentionSiteRule.Type] = [
      FirefoxNightlyLayoutRetentionRule.self,
      TheVergeNewsletterModuleRetentionRule.self
    ]
    static let headlineRules: [HeadlineTimestampRetentionSiteRule.Type] = [
      CityLabHeadlineTimestampRetentionRule.self
    ]
    static let rescueRules: [NoContentContainerRescueSiteRule.Type] = [
      NYTimesStoryContinueLinkRescueRule.self
    ]
    static let siblingRules: [SiblingInclusionSiteRule.Type] = [
      XkcdFooterSiblingRule.self,
      WordPressFeaturedImageRule.self,
      SeanGoedeckePostFooterRule.self,
      GhostArticleChromeRule.self,
      DevBlogsPostFooterRule.self
    ]
    static let extractionRules: [SiblingExtractSiteRule.Type] = [
      WordPressFeaturedImageExtractRule.self
    ]
    static let semanticPromotions: [CandidatePromotionSiteRule.Type] = [MozillaFeatureLandingCandidatePromotionRule.self]
    static let cleanup: [ArticleCleanerSiteRulePhase: [ArticleCleanerRuleEntry]] = [
      .unwantedElements: [
        .declarative(DeclarativeSiteRules.antirezDisqusFooter),
        .bespoke(AntirezLeadingInfoRule.self),
        .bespoke(WashingtonPostGalleryEmbedRule.self),
        .declarative(DeclarativeSiteRules.yahooSlideshowModal),
        .bespoke(YahooBreakingNewsModuleRule.self),
        .declarative(DeclarativeSiteRules.bbcVideoPlaceholder),
        .declarative(DeclarativeSiteRules.aktualneTwitterEmbed),
        .declarative(DeclarativeSiteRules.aktualneInlinePhoto),
        .declarative(DeclarativeSiteRules.qqSharePanel),
        .declarative(DeclarativeSiteRules.heraldSunReadMoreLink),
        .declarative(DeclarativeSiteRules.liberationRelatedAside),
        .declarative(DeclarativeSiteRules.liberationAuthorsContainer),
        .declarative(DeclarativeSiteRules.nytimesLivePanels),
        .bespoke(SeattleTimesSectionRailRule.self),
        .bespoke(NYTimesContinueReadingWrapperRule.self),
        .bespoke(WashingtonPostViewGraphicPromoRule.self),
        .declarative(DeclarativeSiteRules.cnnLegacyStoryTop),
        .declarative(DeclarativeSiteRules.medicalNewsTodayRelatedInline),
        .bespoke(CNETPlaylistOverlayRule.self),
        .declarative(DeclarativeSiteRules.cityLabPromoSignup),
        .bespoke(MacRumorsArticleChromeRule.self),
        .bespoke(BerthubNavigationChromeRule.self),
        .bespoke(EngadgetSlideshowIconRule.self),
        .declarative(DeclarativeSiteRules.wikipediaLeadMetaNoise),
        .bespoke(MksiteLeadingPublicationRule.self),
        .declarative(DeclarativeSiteRules.firefoxNightlyCommentForm),
        .bespoke(SubstackDiscussionFooterRule.self),
        .bespoke(MozillaCustomizeSyncSectionRule.self),
        .bespoke(EHowAuthorProfileRule.self),
        .bespoke(FabienSanglardLeadingChromeRule.self),
        .declarative(DeclarativeSiteRules.simplyFoundMediaContainer),
        .bespoke(FolhaGalleryWidgetRule.self),
        .declarative(DeclarativeSiteRules.pixnetArticleKeyword),
        .bespoke(WebMDReviewedByRule.self)
      ],
      .preConversion: [
        .bespoke(NYTimesRelatedLinkCardsRule.self),
        .bespoke(SubstackInlineButtonCTARule.self)
      ],
      .beforeConditionalCleanup: [.bespoke(WikipediaShortRoleNoteCalloutRule.self)],
      .shareCleanup: [
        .bespoke(GuardianShareElementsRule.self)
      ],
      .postProcess: [
        .bespoke(NYTimesCollectionHighlightsRule.self),
        .bespoke(NYTimesSpanishCardSummaryRule.self),
        .declarative(DeclarativeSiteRules.nytimesPhotoViewerWrapper),
        .declarative(DeclarativeSiteRules.engadgetBuyLink),
        .bespoke(EngadgetBreakoutTypeRule.self),
        .bespoke(EngadgetReviewSummaryWrapperRule.self),
        .bespoke(YahooStoryContainerRule.self),
        .bespoke(TheVergeZoomWrapperAccessibilityRule.self),
        .declarative(DeclarativeSiteRules.liberationArticleBodyWrapper),
        .bespoke(DFarqShareAuthorTailRule.self),
        .bespoke(SubstackTwitterEmbedRule.self),
        .bespoke(XeiasoArticleRule.self),
        .bespoke(WordPressPrevNextNavigationRule.self),
        .bespoke(JohnDCookRelatedPostsRule.self),
        .declarative(DeclarativeSiteRules.mercurialExampleSection),
        .bespoke(SimonWillisonRecentArticlesRule.self),
        .bespoke(TomRennerTagListRule.self),
        .declarative(DeclarativeSiteRules.ebbPreviousLink),
        .bespoke(XkcdComicChromeCleanupRule.self)
      ]
    ]
  }
}
