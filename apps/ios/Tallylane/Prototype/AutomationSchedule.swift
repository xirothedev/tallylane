import Foundation

/// Automation Schedule Error.
public enum AutomationScheduleError: Error, Equatable {
  case invalidTimeZone
  case invalidTime
  case invalidSchedule
  case onceHasPassed
  case intervalTooShort
}

/// Schedule Date.
public struct ScheduleDate: Equatable, Sendable, Codable {
  /// Year.
  public let year: Int
  /// Month.
  public let month: Int
  /// Day.
  public let day: Int

  /// Creates a value.
  public init(year: Int, month: Int, day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }
}

/// Interval Unit.
public enum IntervalUnit: String, Codable, Equatable, Sendable {
  case minutes, hours, days

  var seconds: TimeInterval {
    switch self {
    case .minutes: 60
    case .hours: 3_600
    case .days: 86_400
    }
  }
}

/// Time Of Day.
public struct TimeOfDay: Equatable, Sendable {
  /// Hour.
  public let hour: Int
  /// Minute.
  public let minute: Int

  /// Creates a value.
  public init(hour: Int, minute: Int) throws {
    guard (0...23).contains(hour), (0...59).contains(minute) else {
      throw AutomationScheduleError.invalidTime
    }
    self.hour = hour
    self.minute = minute
  }
}

/// A stored Automation schedule.
///
/// The time zone belongs to the schedule, not the device.
public struct AutomationSchedule: Equatable, Sendable {
  /// The schedule shape: once, interval, daily, weekly, or monthly.
  public enum Kind: Equatable, Sendable {
    case once(ScheduleDate, TimeOfDay)
    case interval(amount: Int, unit: IntervalUnit, anchorAt: Date)
    case daily(TimeOfDay)
    case weekly(weekday: Int, TimeOfDay)
    case monthly(day: Int, TimeOfDay)
  }

  /// Minimum Interval.
  public static let minimumInterval: TimeInterval = 15 * 60

  /// Kind.
  public let kind: Kind
  /// Time Zone Identifier.
  public let timeZoneIdentifier: String
  /// Time Zone.
  public let timeZone: TimeZone

  /// Creates a value.
  public init(dailyAt time: TimeOfDay, timeZone: String) throws {
    try self.init(kind: .daily(time), timeZone: timeZone)
  }

  /// `weekday` uses the Gregorian calendar numbering: 1 is Sunday and 7 is Saturday.
  public init(weeklyOn weekday: Int, at time: TimeOfDay, timeZone: String) throws {
    try self.init(kind: .weekly(weekday: weekday, time), timeZone: timeZone)
  }

  /// Creates a value.
  public init(onceOn date: ScheduleDate, at time: TimeOfDay, timeZone: String) throws {
    try self.init(kind: .once(date, time), timeZone: timeZone)
  }

  /// Creates a value.
  public init(every amount: Int, _ unit: IntervalUnit, anchorAt: Date, timeZone: String) throws {
    try self.init(
      kind: .interval(amount: amount, unit: unit, anchorAt: anchorAt), timeZone: timeZone)
  }

  /// Creates a value.
  public init(monthlyOn day: Int, at time: TimeOfDay, timeZone: String) throws {
    try self.init(kind: .monthly(day: day, time), timeZone: timeZone)
  }

  /// The only way to build a schedule: a stored kind is validated before it exists.
  public init(kind: Kind, timeZone: String) throws {
    guard let zone = Self.timeZone(timeZone) else { throw AutomationScheduleError.invalidTimeZone }
    try Self.validate(kind)
    self.kind = kind
    self.timeZoneIdentifier = timeZone
    self.timeZone = zone
  }

  private static func validate(_ kind: Kind) throws {
    switch kind {
    case .daily:
      return
    case .once(let date, _):
      guard (1...12).contains(date.month), (1...31).contains(date.day) else {
        throw AutomationScheduleError.invalidSchedule
      }
    case .interval(let amount, let unit, _):
      guard amount > 0, Double(amount) * unit.seconds >= minimumInterval else {
        throw AutomationScheduleError.intervalTooShort
      }
    case .weekly(let weekday, _):
      guard (1...7).contains(weekday) else { throw AutomationScheduleError.invalidSchedule }
    case .monthly(let day, _):
      guard (1...31).contains(day) else { throw AutomationScheduleError.invalidSchedule }
    }
  }

  private static func timeZone(_ identifier: String) -> TimeZone? {
    identifier.isEmpty ? nil : TimeZone(identifier: identifier)
  }

  /// Next Occurrence.
  public func nextOccurrence(after instant: Date) throws -> Date {
    switch kind {
    case .once(let date, let time):
      let candidates = localCandidates(
        year: date.year, month: date.month, day: date.day, hour: time.hour, minute: time.minute)
      guard let next = candidates.first(where: { $0 > instant }) else {
        throw AutomationScheduleError.onceHasPassed
      }
      return next
    case .interval(let amount, let unit, let anchor):
      let duration = Double(amount) * unit.seconds
      if instant < anchor { return anchor }
      let elapsed = instant.timeIntervalSince(anchor)
      return anchor.addingTimeInterval((elapsed / duration).rounded(.down) * duration + duration)
    case .daily(let time):
      return try nextCalendarOccurrence(time, after: instant) { _ in true }
    case .weekly(let weekday, let time):
      return try nextCalendarOccurrence(time, after: instant) { $0.weekday == weekday }
    case .monthly(let day, let time):
      return try nextCalendarOccurrence(time, after: instant) { $0.day == day }
    }
  }

  private func nextCalendarOccurrence(
    _ time: TimeOfDay, after instant: Date, matches: (DateComponents) -> Bool
  ) throws -> Date {
    let calendar = localCalendar
    var day = calendar.startOfDay(for: instant)
    for _ in 0..<Self.maximumSearchDays {
      let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: day)
      if let year = parts.year, let month = parts.month, let dayOfMonth = parts.day, matches(parts)
      {
        let candidates = localCandidates(
          year: year, month: month, day: dayOfMonth, hour: time.hour, minute: time.minute)
        if let first = candidates.first, !candidates.contains(where: { $0 <= instant }) {
          return first
        }
      }
      guard let next = calendar.date(byAdding: .day, value: 1, to: day) else {
        throw AutomationScheduleError.invalidSchedule
      }
      day = next
    }
    throw AutomationScheduleError.invalidSchedule
  }

  private static let maximumSearchDays = 366 * 5

  private var localCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar
  }

  private var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }

  /// Local times that do not exist (a DST gap) move forward to the next valid time.
  private func localCandidates(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> [Date] {
    let start =
      utcCalendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
      ?? Date.distantPast
    for step in 0...(3 * 60) {
      let naive = start.addingTimeInterval(Double(step) * 60)
      let parts = utcCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: naive)
      let candidates = exactCandidates(
        year: parts.year ?? year, month: parts.month ?? month, day: parts.day ?? day,
        hour: parts.hour ?? hour, minute: parts.minute ?? minute)
      if !candidates.isEmpty { return candidates }
    }
    return []
  }

  /// All instants whose local representation is exactly the requested one, sorted.
  ///
  /// A DST fold returns two; a gap returns none.
  private func exactCandidates(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> [Date] {
    let approximate =
      utcCalendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
      ?? Date.distantPast
    var offsets: Set<Int> = []
    for hours in [-18, 0, 18] {
      let instant = approximate.addingTimeInterval(Double(hours) * 3_600)
      offsets.insert(timeZone.secondsFromGMT(for: instant))
    }
    let calendar = localCalendar
    var result: [Date] = []
    for offset in offsets {
      let candidate = approximate.addingTimeInterval(Double(-offset))
      let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: candidate)
      if parts.year == year, parts.month == month, parts.day == day, parts.hour == hour,
        parts.minute == minute
      {
        result.append(candidate)
      }
    }
    return result.sorted()
  }
}

/// Missed Occurrences.
public struct MissedOccurrences: Equatable, Sendable {
  /// Count.
  public let count: Int
  /// Truncated.
  public let truncated: Bool
  /// Last.
  public let last: Date
  /// Previous.
  public let previous: Date?
  /// Next.
  public let next: Date

  /// Whether the window contains no occurrence.
  public var isEmpty: Bool { count < 1 }
}

extension AutomationSchedule {
  private static let missedWalkLimit = 10_000
  private static let missedWindows: [TimeInterval?] = [
    3_600, 86_400, 32 * 86_400, 400 * 86_400, nil,
  ]

  /// Occurrences at or after `first` and at or before `now`, with the latest one and the next one.
  ///
  /// The count is bounded; a long dormancy reports a truncated count and still finds the newest.
  public func missedOccurrences(from first: Date, until now: Date) -> MissedOccurrences {
    guard now >= first else {
      return MissedOccurrences(count: 0, truncated: false, last: first, previous: nil, next: first)
    }
    var previous: Date?
    var last = first
    var count = 1
    guard var next = try? nextOccurrence(after: last) else {
      return MissedOccurrences(
        count: count, truncated: false, last: last, previous: previous, next: last)
    }
    while next <= now, count < Self.missedWalkLimit {
      previous = last
      last = next
      count += 1
      guard let following = try? nextOccurrence(after: last) else { break }
      next = following
    }
    if next > now {
      return MissedOccurrences(
        count: count, truncated: false, last: last, previous: previous, next: next)
    }
    for window in Self.missedWindows {
      let start = max(last, window.map { now.addingTimeInterval(-$0) } ?? last)
      var newest: Date? = start == last ? last : nil
      var before: Date? = start == last ? previous : nil
      var cursor = start
      while let following = try? nextOccurrence(after: cursor), following <= now {
        before = newest
        newest = following
        cursor = following
      }
      if let newest, let before {
        let next = (try? nextOccurrence(after: newest)) ?? now
        return MissedOccurrences(
          count: count, truncated: true, last: newest, previous: before, next: next)
      }
    }
    return MissedOccurrences(
      count: count, truncated: true, last: last, previous: previous, next: next)
  }

  /// The occurrence to catch up once, and the next one after it.
  public func collapseMissedOccurrences(
    from first: Date, until now: Date
  ) throws -> (scheduledFor: Date, nextRunAt: Date) {
    let missed = missedOccurrences(from: first, until: now)
    guard !missed.isEmpty else { return (first, first) }
    return (missed.last, missed.next)
  }
}
