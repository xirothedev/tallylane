import Foundation

// Synthetic, fixed records for the UI prototype. No imported or persisted user data.
@MainActor enum PrototypeFixtures {
  static let sources: [PrototypeSource] = [
    .init(
      id: "rent-oct", titleKey: "source.rent.oct", noteKey: "source.rent.note",
      amountVND: 3_200_000, date: Date(timeIntervalSince1970: 1_790_838_000),
      importSourceKey: "source.import.sample.bank", accountKey: "source.account.sample",
      categoryKey: "source.category.rent"),
    .init(
      id: "rent-nov", titleKey: "source.rent.nov", noteKey: "source.rent.note",
      amountVND: 3_200_000, date: Date(timeIntervalSince1970: 1_793_516_400),
      importSourceKey: "source.import.sample.bank", accountKey: "source.account.sample",
      categoryKey: "source.category.rent"),
    .init(
      id: "rent-dec", titleKey: "source.rent.dec", noteKey: "source.rent.note",
      amountVND: 3_200_000, date: Date(timeIntervalSince1970: 1_796_108_400),
      importSourceKey: "source.import.sample.bank", accountKey: "source.account.sample",
      categoryKey: "source.category.rent"),
    .init(
      id: "uncategorized", titleKey: "source.uncategorized", noteKey: "source.uncategorized.note",
      amountVND: 120_000, date: Date(timeIntervalSince1970: 1_796_367_600),
      importSourceKey: "source.import.sample.manual"),
  ]
  static let rentSources = ["rent-oct", "rent-nov", "rent-dec"]

  static let work: [PrototypeWorkItem] = [
    .init(
      id: "rent-draft", section: .automations, titleKey: "fixture.rent.title",
      summaryKey: "fixture.rent.summary", status: .awaitingApproval,
      sourceIDs: rentSources, originInboxID: "rent-proposal"),
    .init(
      id: "weekly-check", section: .automations, titleKey: "fixture.weekly.title",
      summaryKey: "fixture.weekly.summary", status: .approvedDemo, sourceIDs: rentSources,
      scheduleKey: "draft.schedule.weekly"),
    .init(
      id: "subscriptions", section: .automations, titleKey: "fixture.subscription.title",
      summaryKey: "fixture.subscription.summary", status: .paused),
    .init(
      id: "source-review", section: .automations, titleKey: "fixture.sources.title",
      summaryKey: "fixture.sources.summary", status: .draft, scheduleKey: "draft.schedule.missing"),
    .init(
      id: "review-category", section: .suggested, titleKey: "fixture.category.title",
      summaryKey: "fixture.category.summary", status: .suggested,
      sourceIDs: ["uncategorized"], originInboxID: "review-item"),
    .init(
      id: "review-cash", section: .suggested, titleKey: "fixture.cash.title",
      summaryKey: "fixture.cash.summary", status: .suggested, originInboxID: "suggestion-cash"),
    .init(
      id: "review-recurring", section: .suggested, titleKey: "fixture.recurring.title",
      summaryKey: "fixture.recurring.summary", status: .suggested, sourceIDs: rentSources,
      originInboxID: "suggestion-recurring"),
    .init(
      id: "review-coverage", section: .suggested, titleKey: "fixture.coverage.title",
      summaryKey: "fixture.coverage.summary", status: .suggested,
      originInboxID: "suggestion-coverage"),
    .init(
      id: "check-source", section: .tasks, titleKey: "fixture.check.title",
      summaryKey: "fixture.check.summary", status: .todo, sourceIDs: ["uncategorized"],
      originInboxID: "task-check"),
    .init(
      id: "set-period", section: .tasks, titleKey: "fixture.period.title",
      summaryKey: "fixture.period.summary", status: .inProgress, originInboxID: "task-period"),
    .init(
      id: "review-draft", section: .tasks, titleKey: "fixture.draft.title",
      summaryKey: "fixture.draft.summary", status: .completed, sourceIDs: rentSources,
      originInboxID: "task-draft"),
    .init(
      id: "check-notes", section: .tasks, titleKey: "fixture.notes.title",
      summaryKey: "fixture.notes.summary", status: .todo),
  ]

  static func inbox(now: Date, calendar: Calendar = .current) -> [PrototypeInboxItem] {
    func daysAgo(_ days: Int) -> Date {
      calendar.date(byAdding: .day, value: -days, to: now) ?? now
    }
    return [
      .init(
        id: "task-check", kind: .task, titleKey: "fixture.check.title",
        bodyKey: "fixture.check.summary", sourceIDs: ["uncategorized"], workID: "check-source",
        publishedAt: now.addingTimeInterval(-30)),
      .init(
        id: "task-period", kind: .task, titleKey: "fixture.period.title",
        bodyKey: "fixture.period.summary", sourceIDs: [], workID: "set-period",
        publishedAt: daysAgo(1)),
      .init(
        id: "task-draft", kind: .task, titleKey: "fixture.draft.title",
        bodyKey: "fixture.draft.summary", sourceIDs: rentSources, workID: "review-draft",
        isRead: true, publishedAt: daysAgo(3)),
      .init(
        id: "rent-proposal", kind: .draft, titleKey: "inbox.rent.title",
        bodyKey: "inbox.rent.body", sourceIDs: rentSources, workID: "rent-draft",
        publishedAt: daysAgo(5)),
      .init(
        id: "spending-finding", kind: .finding, titleKey: "inbox.finding.title",
        bodyKey: "inbox.finding.body", sourceIDs: rentSources, publishedAt: daysAgo(8)),
      .init(
        id: "review-item", kind: .review, titleKey: "inbox.review.title",
        bodyKey: "inbox.review.body", sourceIDs: ["uncategorized"], workID: "review-category",
        publishedAt: daysAgo(13)),
      .init(
        id: "suggestion-cash", kind: .review, titleKey: "fixture.cash.title",
        bodyKey: "fixture.cash.summary", sourceIDs: [], workID: "review-cash",
        publishedAt: daysAgo(2)),
      .init(
        id: "suggestion-recurring", kind: .review, titleKey: "fixture.recurring.title",
        bodyKey: "fixture.recurring.summary", sourceIDs: rentSources, workID: "review-recurring",
        publishedAt: daysAgo(4)),
      .init(
        id: "suggestion-coverage", kind: .review, titleKey: "fixture.coverage.title",
        bodyKey: "fixture.coverage.summary", sourceIDs: [], workID: "review-coverage",
        publishedAt: daysAgo(6)),
      .init(
        id: "sample-result", kind: .result, titleKey: "inbox.result.title",
        bodyKey: "inbox.result.body", sourceIDs: rentSources, workID: "weekly-check",
        isRead: true, publishedAt: daysAgo(32)),
    ]
  }
}
