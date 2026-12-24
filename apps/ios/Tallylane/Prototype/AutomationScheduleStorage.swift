import Foundation

extension TimeOfDay: Codable {
  private enum CodingKeys: String, CodingKey {
    case hour, minute
  }

  /// Creates a value.
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    try self.init(
      hour: container.decode(Int.self, forKey: .hour),
      minute: container.decode(Int.self, forKey: .minute))
  }

  /// Encode.
  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(hour, forKey: .hour)
    try container.encode(minute, forKey: .minute)
  }
}

/// Normalized storage shape.
///
/// Unknown versions and kinds fail closed; the validated initializers are the only way to build a
/// schedule from stored values.
extension AutomationSchedule: Codable {
  private enum CodingKeys: String, CodingKey {
    case version, kind, timeZone, time, date, weekday, day, amount, unit, anchorAt
  }

  private static let storageVersion = 1

  /// Creates a value.
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    guard try container.decode(Int.self, forKey: .version) == Self.storageVersion else {
      throw AutomationScheduleError.invalidSchedule
    }
    let kind = try container.decode(String.self, forKey: .kind)
    let timeZone = try container.decode(String.self, forKey: .timeZone)
    switch kind {
    case "once":
      try self.init(
        onceOn: container.decode(ScheduleDate.self, forKey: .date),
        at: container.decode(TimeOfDay.self, forKey: .time), timeZone: timeZone)
    case "interval":
      try self.init(
        every: container.decode(Int.self, forKey: .amount),
        container.decode(IntervalUnit.self, forKey: .unit),
        anchorAt: container.decode(Date.self, forKey: .anchorAt), timeZone: timeZone)
    case "daily":
      try self.init(
        dailyAt: container.decode(TimeOfDay.self, forKey: .time), timeZone: timeZone)
    case "weekly":
      try self.init(
        weeklyOn: container.decode(Int.self, forKey: .weekday),
        at: container.decode(TimeOfDay.self, forKey: .time), timeZone: timeZone)
    case "monthly":
      try self.init(
        monthlyOn: container.decode(Int.self, forKey: .day),
        at: container.decode(TimeOfDay.self, forKey: .time), timeZone: timeZone)
    default:
      throw AutomationScheduleError.invalidSchedule
    }
  }

  /// Encode.
  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(Self.storageVersion, forKey: .version)
    try container.encode(timeZoneIdentifier, forKey: .timeZone)
    switch kind {
    case .once(let date, let time):
      try container.encode("once", forKey: .kind)
      try container.encode(date, forKey: .date)
      try container.encode(time, forKey: .time)
    case .interval(let amount, let unit, let anchor):
      try container.encode("interval", forKey: .kind)
      try container.encode(amount, forKey: .amount)
      try container.encode(unit, forKey: .unit)
      try container.encode(anchor, forKey: .anchorAt)
    case .daily(let time):
      try container.encode("daily", forKey: .kind)
      try container.encode(time, forKey: .time)
    case .weekly(let weekday, let time):
      try container.encode("weekly", forKey: .kind)
      try container.encode(weekday, forKey: .weekday)
      try container.encode(time, forKey: .time)
    case .monthly(let day, let time):
      try container.encode("monthly", forKey: .kind)
      try container.encode(day, forKey: .day)
      try container.encode(time, forKey: .time)
    }
  }
}
