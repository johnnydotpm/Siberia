import ActivityKit
import Foundation

/// The lesson Live Activity on the lock screen and in the Dynamic Island.
/// Built into the app, which starts and updates it, and into the widget
/// extension, which draws it.
@available(iOS 16.1, *)
struct LessonActivityAttributes: ActivityAttributes {
  /// One stretch of the school day, as the app last wrote it. The activity
  /// cannot read the clock itself, so a lesson or break is shown until the
  /// app writes the next one; the timers in it run on their own meanwhile.
  struct ContentState: Codable, Hashable {
    /// "lesson" while a lesson goes on, "break" before the lesson below.
    var phase: String
    /// The lesson going on, or in a break the one coming.
    var subject: String
    var room: String
    var start: Double
    var end: Double
    var substitution: Bool
    /// What the countdown counts down to the end of, in ms since 1970.
    var from: Double
    var to: Double
    /// The first lesson's start and the last one's end today.
    var dayStart: Double
    var dayEnd: Double
    /// The lesson's place in the day, from 1.
    var index: Int
    var count: Int
    var nextSubject: String?
    var nextRoom: String?
    var nextStart: Double?
    /// Texts in the app's language: now, break, next, endsIn, startsIn,
    /// lessonOf, substitution.
    var labels: [String: String]

    var isBreak: Bool { phase == "break" }
    var startDate: Date { Date(timeIntervalSince1970: start / 1000) }
    var endDate: Date { Date(timeIntervalSince1970: end / 1000) }
    var fromDate: Date { Date(timeIntervalSince1970: from / 1000) }
    var toDate: Date { Date(timeIntervalSince1970: max(to, from + 1000) / 1000) }
    var dayStartDate: Date { Date(timeIntervalSince1970: dayStart / 1000) }
    var dayEndDate: Date { Date(timeIntervalSince1970: max(dayEnd, dayStart + 1000) / 1000) }
    var nextStartDate: Date? { nextStart.map { Date(timeIntervalSince1970: $0 / 1000) } }

    func label(_ key: String, _ fallback: String) -> String {
      guard let text = labels[key], !text.isEmpty else { return fallback }
      return text
    }
  }

  /// The profile whose lessons are shown; another profile starts anew.
  var profile: String
}
