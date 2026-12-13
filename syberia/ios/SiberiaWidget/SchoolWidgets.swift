import SwiftUI
import WidgetKit

// MARK: - Data written by the app

/// A test or a piece of homework, on the day it is due.
struct SchoolItem: Decodable, Hashable {
  let subject: String
  let title: String
  let type: String?
  let day: Double
  let lesson: Int?

  var date: Date { Date(timeIntervalSince1970: day / 1000) }
}

struct SchoolGrade: Decodable, Hashable {
  let subject: String
  let value: String
  /// The grade's value as the app counts it; nil for "np", "+" and the like.
  let n: Double?
  let day: Double

  var date: Date { Date(timeIntervalSince1970: day / 1000) }
}

struct SchoolAverage: Decodable {
  let overall: Double
  let weekAgo: Double?
  let semester: Int?
  let lowestSubject: String?
  let lowest: Double?
}

struct SchoolMail: Decodable {
  struct Latest: Decodable {
    let sender: String
    let subject: String
    let at: Double
  }

  let unread: Int
  let announcements: Int
  let latest: Latest?
}

struct SchoolAttendance: Decodable {
  let percent: Double
  let unexcused: Int
}

struct SchoolBreak: Decodable, Hashable {
  let name: String
  let from: Double
  let to: Double

  var start: Date { Date(timeIntervalSince1970: from / 1000) }
  var end: Date { Date(timeIntervalSince1970: to / 1000) }
}

struct SchoolLucky: Decodable {
  let number: Int
  let day: Double

  var date: Date { Date(timeIntervalSince1970: day / 1000) }
}

/// Everything the app writes for the widgets. Every part is optional, so a
/// payload from an older version of the app still loads.
struct SchoolPayload: Decodable {
  var locale: String?
  var labels: [String: String]?
  var lessons: [WidgetLesson]?
  var tests: [SchoolItem]?
  var homework: [SchoolItem]?
  var lucky: SchoolLucky?
  var grades: [SchoolGrade]?
  var average: SchoolAverage?
  var mail: SchoolMail?
  var attendance: SchoolAttendance?
  var breaks: [SchoolBreak]?

  static func load() -> SchoolPayload? {
    guard let raw = HomeWidgetStore.read() else { return nil }
    return decode(raw)
  }

  static func decode(_ raw: String) -> SchoolPayload? {
    guard let data = raw.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(SchoolPayload.self, from: data)
  }
}

// MARK: - Timeline

struct SchoolEntry: TimelineEntry {
  let date: Date
  /// Nil until the app has written anything, e.g. right after installing.
  let payload: SchoolPayload?

  private var calendar: Calendar { .current }

  var locale: Locale { payload?.locale.map { Locale(identifier: $0) } ?? .current }

  private var language: String { locale.language.languageCode?.identifier ?? "pl" }

  /// The app's text for [key], or [fallback] before the app has written one.
  func label(_ key: String, _ fallback: String = "") -> String {
    if let value = payload?.labels?[key], !value.isEmpty { return value }
    return fallback
  }

  /// [template] with each "%d" or "%s" replaced by the next of [values].
  func fill(_ template: String, _ values: [String]) -> String {
    var result = template
    for value in values {
      let d = result.range(of: "%d")
      let s = result.range(of: "%s")
      guard let range = [d, s].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound })
      else { break }
      result.replaceSubrange(range, with: value)
    }
    return result
  }

  /// "3 dni", in the form the language needs.
  func days(_ n: Int) -> String {
    let few = (2...4).contains(n % 10) && !(12...14).contains(n % 100)
    let key: String
    switch language {
    case "ru", "uk":
      key = n % 10 == 1 && n % 100 != 11 ? "daysOne" : few ? "daysFew" : "daysMany"
    case "pl":
      key = n == 1 ? "daysOne" : few ? "daysFew" : "daysMany"
    default:
      key = n == 1 ? "daysOne" : "daysMany"
    }
    return fill(label(key, "%d"), ["\(n)"])
  }

  /// "7 lekcji", or nil for a single lesson.
  func lessons(_ n: Int) -> String? {
    guard n > 1 else { return nil }
    let few = (2...4).contains(n % 10) && !(12...14).contains(n % 100)
    let template = label(few ? "lessonsFew" : "lessonsMany")
    return template.isEmpty ? nil : fill(template, ["\(n)"])
  }

  /// "Dziś", "Jutro" or "śr 16", for the day of [day].
  func dayName(_ day: Date) -> String {
    if calendar.isDate(day, inSameDayAs: date) { return label("today", "Dziś") }
    if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date),
      calendar.isDate(day, inSameDayAs: tomorrow)
    {
      return label("tomorrow", "Jutro")
    }
    let weekday = day.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated))
    let number = day.formatted(Date.FormatStyle(locale: locale).day())
    return "\(weekday) \(number)"
  }

  /// "Dziś" or "11 gru", for something that already happened.
  func pastDay(_ day: Date) -> String {
    if calendar.isDate(day, inSameDayAs: date) { return label("today", "Dziś") }
    return shortDate(day)
  }

  func weekday(_ day: Date) -> String {
    let name = day.formatted(Date.FormatStyle(locale: locale).weekday(.wide))
    return name.prefix(1).uppercased() + name.dropFirst()
  }

  func shortDate(_ day: Date) -> String {
    day.formatted(Date.FormatStyle(locale: locale).day().month(.abbreviated))
  }

  func time(_ value: Date) -> String {
    value.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
  }

  func number(_ value: Double, digits: Int = 2) -> String {
    value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
  }

  func daysUntil(_ day: Date) -> Int {
    calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: day))
      .day ?? 0
  }

  // Lessons

  var allLessons: [WidgetLesson] {
    (payload?.lessons ?? []).sorted { $0.start < $1.start }
  }

  /// The day the plan shows: today while it has lessons left, else the next
  /// day with lessons.
  var planDay: Date? {
    let lessons = allLessons
    if lessons.contains(where: { calendar.isDate($0.startDate, inSameDayAs: date) && $0.endDate > date }) {
      return date
    }
    return lessons.first(where: { $0.startDate > date })?.startDate
  }

  func lessons(on day: Date) -> [WidgetLesson] {
    allLessons.filter { calendar.isDate($0.startDate, inSameDayAs: day) }
  }

  /// The first day after today with lessons.
  var nextSchoolDay: Date? {
    let tomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: date) ?? date)
    return allLessons.first(where: { $0.startDate >= tomorrow })?.startDate
  }

  func tests(on day: Date) -> [SchoolItem] {
    (payload?.tests ?? []).filter { calendar.isDate($0.date, inSameDayAs: day) }
  }

  /// The test written in [lesson], the [index]th of its day.
  func test(for lesson: WidgetLesson, index: Int, among dayTests: [SchoolItem]) -> SchoolItem? {
    if let numbered = dayTests.first(where: { $0.lesson == index + 1 }) { return numbered }
    return dayTests.first(where: { $0.lesson == nil && $0.subject == lesson.subject })
  }

  // Others

  var upcomingTests: [SchoolItem] {
    let today = calendar.startOfDay(for: date)
    return (payload?.tests ?? []).filter { $0.date >= today }
  }

  var upcomingHomework: [SchoolItem] {
    let today = calendar.startOfDay(for: date)
    return (payload?.homework ?? []).filter { $0.date >= today }
  }

  /// The next days off, or the ones going on.
  var nextBreak: SchoolBreak? {
    let today = calendar.startOfDay(for: date)
    return (payload?.breaks ?? []).first { $0.end >= today }
  }

  var luckyToday: SchoolLucky? {
    guard let lucky = payload?.lucky, calendar.startOfDay(for: lucky.date) >= calendar.startOfDay(for: date)
    else { return nil }
    return lucky
  }

  /// What to say when the app has not written anything yet.
  var openAppText: String {
    if !HomeWidgetStore.canShare { return WidgetStrings.noSharedStorage }
    return SchoolWidgetText.openApp
  }
}

struct SchoolProvider: TimelineProvider {
  func placeholder(in context: Context) -> SchoolEntry {
    SchoolEntry(date: Date(), payload: SchoolPayload.sample())
  }

  func getSnapshot(in context: Context, completion: @escaping (SchoolEntry) -> Void) {
    let payload = SchoolPayload.load()
    completion(SchoolEntry(date: Date(), payload: context.isPreview && payload == nil ? SchoolPayload.sample() : payload))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<SchoolEntry>) -> Void) {
    let now = Date()
    let payload = SchoolPayload.load()
    let calendar = Calendar.current
    // A new entry at every lesson start and end and at midnight keeps the
    // plan and the "today" and "tomorrow" labels right without the app.
    var dates = Set<Date>()
    for lesson in payload?.lessons ?? [] {
      dates.insert(lesson.startDate)
      dates.insert(lesson.endDate)
    }
    if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) {
      dates.insert(midnight)
    }
    let ahead = [now] + dates.filter { $0 > now }.sorted().prefix(40)
    let entries = ahead.map { SchoolEntry(date: $0, payload: payload) }
    // Re-read shared storage regularly: background syncs write it too.
    let refresh = now.addingTimeInterval(payload == nil ? 5 * 60 : 30 * 60)
    completion(Timeline(entries: entries, policy: .after(refresh)))
  }
}

extension SchoolPayload {
  /// What the widget gallery shows before the app has written anything.
  static func sample(now: Date = Date()) -> SchoolPayload {
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: now)
    func day(_ offset: Int) -> Double {
      (calendar.date(byAdding: .day, value: offset, to: today) ?? today).timeIntervalSince1970 * 1000
    }
    func lesson(_ subject: String, _ room: String, _ minutes: Double, substitution: Bool = false)
      -> WidgetLesson
    {
      let start = now.addingTimeInterval(minutes * 60).timeIntervalSince1970 * 1000
      return WidgetLesson(
        subject: subject, room: room, teacher: "", start: start, end: start + 45 * 60_000,
        substitution: substitution)
    }
    return SchoolPayload(
      locale: nil,
      labels: nil,
      lessons: [
        lesson("Język polski", "14", -110), lesson("Historia", "21", -55),
        lesson("Matematyka", "12", -30), lesson("Fizyka", "30", 35, substitution: true),
        lesson("Angielski", "8", 90), lesson("Chemia", "31", 145),
      ],
      tests: [
        SchoolItem(subject: "Chemia", title: "Wiązania chemiczne", type: "Kartkówka", day: day(0), lesson: 6),
        SchoolItem(subject: "Matematyka", title: "Funkcja kwadratowa", type: "Sprawdzian", day: day(1), lesson: nil),
        SchoolItem(subject: "Angielski", title: "Unit 4", type: "Test", day: day(4), lesson: nil),
      ],
      homework: [
        SchoolItem(subject: "Fizyka", title: "Zadania 4–7", type: nil, day: day(1), lesson: nil),
        SchoolItem(subject: "Polski", title: "Rozprawka", type: nil, day: day(1), lesson: nil),
        SchoolItem(subject: "Biologia", title: "Notatka", type: nil, day: day(3), lesson: nil),
      ],
      lucky: SchoolLucky(number: 17, day: day(0)),
      grades: [
        SchoolGrade(subject: "Matematyka", value: "5", n: 5, day: day(0)),
        SchoolGrade(subject: "Angielski", value: "4+", n: 4.5, day: day(0)),
        SchoolGrade(subject: "Historia", value: "3", n: 3, day: day(-3)),
        SchoolGrade(subject: "WF", value: "6", n: 6, day: day(-4)),
      ],
      average: SchoolAverage(overall: 4.52, weekAgo: 4.44, semester: 1, lowestSubject: "Fizyka", lowest: 3.4),
      mail: SchoolMail(
        unread: 2, announcements: 1,
        latest: SchoolMail.Latest(sender: "A. Nowak", subject: "Wycieczka do Krakowa", at: now.timeIntervalSince1970 * 1000)),
      attendance: SchoolAttendance(percent: 94.2, unexcused: 2),
      breaks: [SchoolBreak(name: "Przerwa świąteczna", from: day(9), to: day(17))])
  }
}

// MARK: - Look

/// Grade colours, from a red 1 to a deep 6.
func gradeColors(_ value: Double?) -> (Color, Color) {
  func rgb(_ hex: UInt32) -> Color {
    Color(
      red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }
  guard let value else { return (Color.white.opacity(0.22), .white) }
  switch Int(value.rounded(.down)) {
  case ...1: return (rgb(0xD9363E), .white)
  case 2: return (rgb(0xE8762B), .white)
  case 3: return (rgb(0xE0B12A), rgb(0x2A1E00))
  case 4: return (rgb(0x8CBF3F), rgb(0x10220A))
  case 5: return (rgb(0x2F9E44), .white)
  default: return (rgb(0x1F7A8C), .white)
  }
}

/// The brand look the new widgets share with the Next lesson widget.
private struct SchoolBackground: View {
  @Environment(\.colorScheme) private var scheme
  var body: some View { WidgetPalette.of(.brand, scheme).background }
}

private struct WidgetHeader: View {
  let title: String
  var trailing: String = ""
  let palette: WidgetPalette

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
      Spacer(minLength: 4)
      if !trailing.isEmpty {
        Text(trailing).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.secondary)
          .lineLimit(1)
      }
    }
  }
}

private struct Badge: View {
  @Environment(\.widgetRenderingMode) private var renderingMode
  let text: String
  let palette: WidgetPalette

  var body: some View {
    let fullColor = renderingMode == .fullColor
    Text(text)
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(fullColor ? Color(red: 0x1A / 255, green: 0x12 / 255, blue: 0) : palette.text)
      .padding(.horizontal, 7)
      .padding(.vertical, 1)
      .background(fullColor ? palette.warning : palette.text.opacity(0.2), in: Capsule())
      .widgetAccentable()
  }
}

private struct EmptyText: View {
  let text: String
  let palette: WidgetPalette

  var body: some View {
    Text(text)
      .font(.footnote.weight(.semibold))
      .foregroundStyle(palette.secondary)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

private func brandWidget<Content: View>(
  kind: String, families: [WidgetFamily], name: String, description: String,
  @ViewBuilder content: @escaping (SchoolEntry) -> Content
) -> some WidgetConfiguration {
  StaticConfiguration(kind: kind, provider: SchoolProvider()) { entry in
    content(entry).containerBackground(for: .widget) { SchoolBackground() }
  }
  .configurationDisplayName(name)
  .description(description)
  .supportedFamilies(families)
}

// MARK: - Day plan

struct DayPlanView: View {
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    Group {
      if let day = entry.planDay {
        plan(day)
      } else {
        VStack(alignment: .leading, spacing: 8) {
          WidgetHeader(title: entry.weekday(entry.date), palette: palette)
          EmptyText(
            text: entry.payload == nil ? entry.openAppText : entry.label("noLessons"), palette: palette)
        }
      }
    }
    .foregroundStyle(palette.text)
  }

  private func plan(_ day: Date) -> some View {
    let lessons = Array(entry.lessons(on: day).prefix(9))
    let dayTests = entry.tests(on: day)
    let current = lessons.firstIndex(where: { $0.endDate > entry.date })
    let isToday = Calendar.current.isDate(day, inSameDayAs: entry.date)
    let title = isToday ? entry.weekday(day) : "\(entry.dayName(day)) · \(entry.weekday(day))"
    let trailing: String = {
      if isToday, let current {
        return entry.fill(entry.label("lessonOf", "%d / %d"), ["\(current + 1)", "\(lessons.count)"])
      }
      return entry.lessons(lessons.count) ?? ""
    }()
    return VStack(alignment: .leading, spacing: 0) {
      WidgetHeader(title: title, trailing: trailing, palette: palette)
      HStack(spacing: 3) {
        ForEach(lessons.indices, id: \.self) { index in
          Capsule()
            .fill(isToday && lessons[index].endDate <= entry.date ? palette.text : palette.line)
            .frame(height: 4)
        }
      }
      .padding(.top, 6)
      .padding(.bottom, 8)
      ForEach(lessons.indices, id: \.self) { index in
        row(
          lessons[index], test: entry.test(for: lessons[index], index: index, among: dayTests),
          past: isToday && lessons[index].endDate <= entry.date,
          now: isToday && lessons[index].startDate <= entry.date && lessons[index].endDate > entry.date)
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func row(_ lesson: WidgetLesson, test: SchoolItem?, past: Bool, now: Bool) -> some View {
    HStack(spacing: 10) {
      Text(entry.time(lesson.startDate))
        .font(.system(size: 13, weight: .medium)).monospacedDigit()
        .foregroundStyle(palette.secondary)
        .frame(width: 42, alignment: .leading)
      Text(lesson.subject).font(.system(size: 14, weight: .semibold)).lineLimit(1)
      if let test {
        Text(test.type?.isEmpty == false ? test.type! : entry.label("tests", "Sprawdzian"))
          .font(.system(size: 10, weight: .semibold))
          .lineLimit(1)
          .foregroundStyle(palette.warning)
          .padding(.horizontal, 5)
          .padding(.vertical, 1)
          .background(palette.warning.opacity(0.2), in: RoundedRectangle(cornerRadius: 5))
          .fixedSize()
      }
      Spacer(minLength: 4)
      if now {
        Text(lesson.endDate, style: .timer)
          .font(.system(size: 12, weight: .semibold)).monospacedDigit()
          .multilineTextAlignment(.trailing)
          .frame(width: 48, alignment: .trailing)
      } else if lesson.substitution {
        Text(entry.label("substitution", "Zastępstwo"))
          .font(.system(size: 12)).foregroundStyle(palette.warning).lineLimit(1)
      } else if !lesson.room.isEmpty {
        Text("s. \(lesson.room)").font(.system(size: 12)).foregroundStyle(palette.secondary)
          .lineLimit(1)
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
    .background(now ? palette.pill : .clear, in: RoundedRectangle(cornerRadius: 10))
    .opacity(past ? 0.45 : 1)
  }
}

struct DayPlanWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "DayPlanWidget", families: [.systemLarge],
      name: SchoolWidgetText.name(.dayPlan), description: SchoolWidgetText.description(.dayPlan)
    ) { DayPlanView(entry: $0) }
  }
}

// MARK: - Tests

struct TestsView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    switch family {
    case .accessoryRectangular: rectangular
    case .systemMedium: list(limit: 3).foregroundStyle(palette.text)
    default: list(limit: 2).foregroundStyle(palette.text)
    }
  }

  @ViewBuilder private var rectangular: some View {
    if let test = entry.upcomingTests.first {
      VStack(alignment: .leading, spacing: 1) {
        Text(entry.dayName(test.date)).font(.caption2.weight(.semibold)).widgetAccentable()
        Text(test.subject).font(.headline).lineLimit(1)
        Text([test.type ?? "", test.title].filter { !$0.isEmpty }.joined(separator: " · "))
          .font(.caption).lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      Text(entry.payload == nil ? entry.openAppText : entry.label("noTests")).font(.caption)
    }
  }

  private func list(limit: Int) -> some View {
    let tests = Array(entry.upcomingTests.prefix(limit))
    let small = family == .systemSmall
    return VStack(alignment: .leading, spacing: 0) {
      WidgetHeader(
        title: entry.label("tests", SchoolWidgetText.name(.tests)),
        trailing: small || entry.upcomingTests.isEmpty ? "" : "\(entry.upcomingTests.count)",
        palette: palette)
      if tests.isEmpty {
        EmptyText(
          text: entry.payload == nil ? entry.openAppText : entry.label("noTests"), palette: palette
        )
        .padding(.top, 6)
      } else {
        ForEach(tests.indices, id: \.self) { index in
          if index > 0 { Rectangle().fill(palette.line).frame(height: 1) }
          row(tests[index], small: small)
        }
        Spacer(minLength: 0)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func row(_ test: SchoolItem, small: Bool) -> some View {
    let soon = entry.daysUntil(test.date) <= 1
    let kind = test.type ?? ""
    return HStack(spacing: 10) {
      if !small {
        Text(entry.dayName(test.date))
          .font(.system(size: 13, weight: .bold))
          .foregroundStyle(soon ? palette.warning : palette.text)
          .lineLimit(1).minimumScaleFactor(0.7)
          .frame(width: 52, alignment: .leading)
      }
      VStack(alignment: .leading, spacing: 1) {
        if small {
          Text(entry.dayName(test.date))
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(soon ? palette.warning : palette.secondary)
        }
        Text(kind.isEmpty || small ? test.subject : "\(test.subject) · \(kind.lowercased())")
          .font(.system(size: 13, weight: .semibold)).lineLimit(1)
        Text(test.title).font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1)
      }
    }
    .padding(.vertical, 4)
  }
}

struct TestsWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "TestsWidget", families: [.systemSmall, .systemMedium, .accessoryRectangular],
      name: SchoolWidgetText.name(.tests), description: SchoolWidgetText.description(.tests)
    ) { TestsView(entry: $0) }
  }
}

// MARK: - Homework

struct HomeworkView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    let items = entry.upcomingHomework
    return HStack(alignment: .top, spacing: 14) {
      VStack(alignment: .leading, spacing: 0) {
        WidgetHeader(title: entry.label("homework", SchoolWidgetText.name(.homework)), palette: palette)
        if entry.payload == nil {
          EmptyText(text: entry.openAppText, palette: palette).padding(.top, 6)
        } else if items.isEmpty {
          EmptyText(text: entry.label("noHomework"), palette: palette).padding(.top, 6)
        } else {
          Text("\(items.count)").font(.system(size: 44, weight: .bold)).monospacedDigit()
            .padding(.top, 2)
          Text(entry.label("toDo")).font(.system(size: 12)).foregroundStyle(palette.secondary)
          Spacer(minLength: 4)
          if family == .systemSmall {
            ForEach(items.prefix(2), id: \.self) { item in
              Text("\(item.subject) · \(entry.dayName(item.date).lowercased())")
                .font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
          }
        }
      }
      .frame(maxHeight: .infinity, alignment: .topLeading)
      if family == .systemMedium, !items.isEmpty {
        Rectangle().fill(palette.line).frame(width: 1)
        VStack(alignment: .leading, spacing: 6) {
          ForEach(items.prefix(4), id: \.self) { item in
            VStack(alignment: .leading, spacing: 1) {
              Text(entry.dayName(item.date))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(entry.daysUntil(item.date) <= 1 ? palette.warning : palette.secondary)
              Text("\(item.subject): \(item.title)").font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            }
          }
          Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    }
    .foregroundStyle(palette.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct HomeworkWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "HomeworkWidget", families: [.systemSmall, .systemMedium],
      name: SchoolWidgetText.name(.homework), description: SchoolWidgetText.description(.homework)
    ) { HomeworkView(entry: $0) }
  }
}

// MARK: - Lucky number

struct LuckyView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    let lucky = entry.luckyToday
    switch family {
    case .accessoryCircular:
      ZStack {
        AccessoryWidgetBackground()
        VStack(spacing: 0) {
          Text(lucky.map { "\($0.number)" } ?? "–").font(.system(size: 22, weight: .bold))
            .widgetAccentable()
          if let lucky, !Calendar.current.isDate(lucky.date, inSameDayAs: entry.date) {
            Text(entry.dayName(lucky.date)).font(.system(size: 9)).lineLimit(1)
          }
        }
      }
    case .accessoryInline:
      Text(lucky.map { "\(entry.label("lucky", "Numerek")): \($0.number)" } ?? entry.label("noLucky", "SiberiaGB"))
    default:
      VStack(spacing: 0) {
        WidgetHeader(title: entry.label("lucky", SchoolWidgetText.name(.lucky)), palette: palette)
        Spacer(minLength: 0)
        if let lucky {
          Text("\(lucky.number)").font(.system(size: 60, weight: .bold)).monospacedDigit()
            .minimumScaleFactor(0.6)
          Text(entry.dayName(lucky.date)).font(.system(size: 13)).foregroundStyle(palette.secondary)
        } else {
          Text("–").font(.system(size: 52, weight: .bold))
          Text(entry.payload == nil ? entry.openAppText : entry.label("noLucky"))
            .font(.system(size: 12)).foregroundStyle(palette.secondary)
            .multilineTextAlignment(.center)
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(palette.text)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

struct LuckyWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "LuckyNumberWidget", families: [.systemSmall, .accessoryCircular, .accessoryInline],
      name: SchoolWidgetText.name(.lucky), description: SchoolWidgetText.description(.lucky)
    ) { LuckyView(entry: $0) }
  }
}

// MARK: - Grades

struct GradesView: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.widgetRenderingMode) private var renderingMode
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    let grades = Array((entry.payload?.grades ?? []).prefix(4))
    let fresh = (entry.payload?.grades ?? []).filter { entry.daysUntil($0.date) >= -1 }.count
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(entry.label("grades", SchoolWidgetText.name(.grades))).font(.system(size: 13, weight: .semibold))
        Spacer(minLength: 4)
        if fresh > 0 { Badge(text: entry.fill(entry.label("newGrades", "%d"), ["\(fresh)"]), palette: palette) }
      }
      if grades.isEmpty {
        EmptyText(text: entry.payload == nil ? entry.openAppText : entry.label("noGrades"), palette: palette)
      } else {
        HStack(alignment: .top, spacing: 8) {
          ForEach(grades.indices, id: \.self) { index in
            chip(grades[index]).frame(maxWidth: .infinity)
          }
        }
        Spacer(minLength: 0)
      }
    }
    .foregroundStyle(palette.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func chip(_ grade: SchoolGrade) -> some View {
    // Tinted and clear home screens draw every colour in one tint: a filled
    // square would hide the grade on it, so it gets an outline instead.
    let fullColor = renderingMode == .fullColor
    let colors = gradeColors(grade.n)
    return VStack(spacing: 3) {
      Text(grade.value)
        .font(.system(size: 20, weight: .bold))
        .lineLimit(1).minimumScaleFactor(0.5)
        .foregroundStyle(fullColor ? colors.1 : palette.text)
        .frame(width: 44, height: 44)
        .background(
          fullColor ? colors.0 : palette.text.opacity(0.12), in: RoundedRectangle(cornerRadius: 13)
        )
        .overlay {
          if !fullColor {
            RoundedRectangle(cornerRadius: 13).strokeBorder(palette.text.opacity(0.5), lineWidth: 1.5)
          }
        }
        .widgetAccentable()
      Text(grade.subject)
        .font(.system(size: 11, weight: .medium))
        .lineLimit(2).minimumScaleFactor(0.85)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      Text(entry.pastDay(grade.date)).font(.system(size: 10)).foregroundStyle(palette.secondary)
        .lineLimit(1)
    }
  }
}

struct GradesWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "GradesWidget", families: [.systemMedium],
      name: SchoolWidgetText.name(.grades), description: SchoolWidgetText.description(.grades)
    ) { GradesView(entry: $0) }
  }
}

// MARK: - Average

struct AverageView: View {
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      WidgetHeader(title: entry.label("average", SchoolWidgetText.name(.average)), palette: palette)
      if let average = entry.payload?.average {
        Text(entry.number(average.overall))
          .font(.system(size: 40, weight: .bold)).monospacedDigit()
          .minimumScaleFactor(0.6).padding(.top, 4)
        if let before = average.weekAgo, abs(average.overall - before) >= 0.005 {
          let change = average.overall - before
          Text(entry.fill(entry.label("weekChange", "%s"), [(change > 0 ? "+" : "−") + entry.number(abs(change))]))
            .font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1)
        }
        Spacer(minLength: 4)
        if let subject = average.lowestSubject, let lowest = average.lowest {
          Text(entry.label("lowest")).font(.system(size: 11)).foregroundStyle(palette.secondary)
          Text("\(subject) \(entry.number(lowest))").font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
        }
      } else {
        EmptyText(text: entry.payload == nil ? entry.openAppText : entry.label("noGrades"), palette: palette)
          .padding(.top, 6)
      }
    }
    .foregroundStyle(palette.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct AverageWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "AverageWidget", families: [.systemSmall],
      name: SchoolWidgetText.name(.average), description: SchoolWidgetText.description(.average)
    ) { AverageView(entry: $0) }
  }
}

// MARK: - Messages

struct MessagesView: View {
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    let mail = entry.payload?.mail
    return VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(entry.label("messages", SchoolWidgetText.name(.messages))).font(.system(size: 13, weight: .semibold))
        Spacer(minLength: 4)
        if let mail, mail.unread > 0 { Badge(text: "\(mail.unread)", palette: palette) }
      }
      if let latest = mail?.latest {
        Text("\(latest.sender) · \(entry.time(Date(timeIntervalSince1970: latest.at / 1000)))")
          .font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1).padding(.top, 6)
        Text(latest.subject).font(.system(size: 14, weight: .semibold)).lineLimit(3).padding(.top, 2)
      } else {
        EmptyText(text: entry.payload == nil ? entry.openAppText : entry.label("allRead"), palette: palette)
          .padding(.top, 6)
      }
      Spacer(minLength: 4)
      if let mail, mail.announcements > 0 {
        Rectangle().fill(palette.line).frame(height: 1)
        Text(entry.fill(entry.label("announcements", "%d"), ["\(mail.announcements)"]))
          .font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1).padding(.top, 5)
      }
    }
    .foregroundStyle(palette.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct MessagesWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "MessagesWidget", families: [.systemSmall],
      name: SchoolWidgetText.name(.messages), description: SchoolWidgetText.description(.messages)
    ) { MessagesView(entry: $0) }
  }
}

// MARK: - Days off

struct BreakView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    let next = entry.nextBreak
    let days = next.map { max(0, entry.daysUntil($0.start)) }
    let name = next.map { $0.name.isEmpty ? entry.label("daysOff") : $0.name } ?? ""
    switch family {
    case .accessoryInline:
      if let next, let days {
        Text(days == 0 ? entry.fill(entry.label("onBreak", "%s"), [entry.shortDate(next.end)]) : "\(entry.days(days)) · \(name)")
      } else {
        Text("SiberiaGB")
      }
    case .accessoryCircular:
      ZStack {
        AccessoryWidgetBackground()
        VStack(spacing: 0) {
          Text(days.map { "\($0)" } ?? "–").font(.system(size: 22, weight: .bold)).widgetAccentable()
          Text(entry.days(days ?? 0).replacingOccurrences(of: "\(days ?? 0)", with: "").trimmingCharacters(in: .whitespaces))
            .font(.system(size: 9)).lineLimit(1)
        }
      }
    default:
      VStack(alignment: .leading, spacing: 0) {
        WidgetHeader(title: entry.label("untilBreak", SchoolWidgetText.name(.breaks)), palette: palette)
        if let next, let days {
          if days == 0 {
            Text(entry.fill(entry.label("onBreak", "%s"), [entry.shortDate(next.end)]))
              .font(.system(size: 22, weight: .bold)).minimumScaleFactor(0.6).lineLimit(2).padding(.top, 4)
          } else {
            Text(entry.days(days)).font(.system(size: 40, weight: .bold)).monospacedDigit()
              .minimumScaleFactor(0.6).lineLimit(1).padding(.top, 2)
          }
          Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(2).padding(.top, 4)
          Spacer(minLength: 2)
          Text("\(entry.shortDate(next.start)) – \(entry.shortDate(next.end))")
            .font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1)
        } else {
          EmptyText(text: entry.payload == nil ? entry.openAppText : entry.label("noBreaks"), palette: palette)
            .padding(.top, 6)
        }
      }
      .foregroundStyle(palette.text)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }
}

struct BreakWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "BreakCountdownWidget", families: [.systemSmall, .accessoryCircular, .accessoryInline],
      name: SchoolWidgetText.name(.breaks), description: SchoolWidgetText.description(.breaks)
    ) { BreakView(entry: $0) }
  }
}

// MARK: - Attendance

struct AttendanceView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    let attendance = entry.payload?.attendance
    let share = (attendance?.percent ?? 0) / 100
    let percent = attendance.map { "\(entry.number($0.percent, digits: 0))%" } ?? "–"
    switch family {
    case .accessoryCircular:
      Gauge(value: share) { Text("%") } currentValueLabel: { Text(percent).font(.system(size: 12, weight: .bold)) }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    default:
      VStack(spacing: 0) {
        WidgetHeader(title: entry.label("attendance", SchoolWidgetText.name(.attendance)), palette: palette)
        if let attendance {
          ZStack {
            Circle().stroke(palette.line, lineWidth: 7)
            Circle().trim(from: 0, to: share)
              .stroke(palette.text, style: StrokeStyle(lineWidth: 7, lineCap: .round))
              .rotationEffect(.degrees(-90))
            Text(percent).font(.system(size: 17, weight: .bold)).monospacedDigit()
          }
          .frame(width: 70, height: 70)
          .padding(.top, 6)
          Spacer(minLength: 4)
          Text(
            attendance.unexcused > 0
              ? entry.fill(entry.label("unexcused", "%d"), ["\(attendance.unexcused)"])
              : entry.label("allExcused")
          )
          .font(.system(size: 12))
          .foregroundStyle(attendance.unexcused > 0 ? palette.warning : palette.secondary)
          .multilineTextAlignment(.center).lineLimit(2)
        } else {
          EmptyText(text: entry.payload == nil ? entry.openAppText : "–", palette: palette).padding(.top, 6)
        }
      }
      .foregroundStyle(palette.text)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
  }
}

struct AttendanceWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "AttendanceWidget", families: [.systemSmall, .accessoryCircular],
      name: SchoolWidgetText.name(.attendance), description: SchoolWidgetText.description(.attendance)
    ) { AttendanceView(entry: $0) }
  }
}

// MARK: - Tomorrow

struct TomorrowView: View {
  @Environment(\.colorScheme) private var scheme
  let entry: SchoolEntry
  private var palette: WidgetPalette { .of(.brand, scheme) }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let day = entry.nextSchoolDay {
        let lessons = entry.lessons(on: day)
        let tests = entry.tests(on: day)
        WidgetHeader(
          title: entry.dayName(day), trailing: entry.daysUntil(day) == 1 ? entry.weekday(day) : "",
          palette: palette)
        if let first = lessons.first, let last = lessons.last {
          Text(entry.time(first.startDate)).font(.system(size: 36, weight: .bold)).monospacedDigit()
            .minimumScaleFactor(0.6).padding(.top, 2)
          Text(
            [entry.lessons(lessons.count), entry.fill(entry.label("until", "%s"), [entry.time(last.endDate)])]
              .compactMap { $0 }.joined(separator: ", ")
          )
          .font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1)
          Spacer(minLength: 4)
          Text(first.room.isEmpty ? first.subject : "\(first.subject) · s. \(first.room)")
            .font(.system(size: 13, weight: .semibold)).lineLimit(1)
          if let test = tests.first {
            Text([test.type ?? "", test.subject].filter { !$0.isEmpty }.joined(separator: ": "))
              .font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.warning).lineLimit(1)
          }
        }
      } else {
        WidgetHeader(title: entry.label("tomorrow", "Jutro"), palette: palette)
        EmptyText(
          text: entry.payload == nil ? entry.openAppText : entry.label("freeTomorrow"), palette: palette
        )
        .padding(.top, 6)
      }
    }
    .foregroundStyle(palette.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct TomorrowWidget: Widget {
  var body: some WidgetConfiguration {
    brandWidget(
      kind: "TomorrowWidget", families: [.systemSmall],
      name: SchoolWidgetText.name(.tomorrow), description: SchoolWidgetText.description(.tomorrow)
    ) { TomorrowView(entry: $0) }
  }
}

// MARK: - Bundle

/// The widgets besides Next lesson. A bundle takes at most ten at a time.
struct SchoolWidgets: WidgetBundle {
  var body: some Widget {
    DayPlanWidget()
    TestsWidget()
    HomeworkWidget()
    LuckyWidget()
    GradesWidget()
    AverageWidget()
    MessagesWidget()
    BreakWidget()
    AttendanceWidget()
    TomorrowWidget()
  }
}

// MARK: - Texts

/// Names and descriptions in the widget gallery, which the system shows
/// before the app has written anything.
enum SchoolWidgetText {
  enum Kind {
    case dayPlan, tests, homework, lucky, grades, average, messages, breaks, attendance, tomorrow
  }

  private static var language: String {
    Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "pl"
  }

  private static func pick(_ values: [String: String]) -> String {
    values[language] ?? values["pl"] ?? ""
  }

  static var openApp: String {
    pick([
      "pl": "Otwórz SiberiaGB, aby pobrać dane",
      "en": "Open SiberiaGB to load your data",
      "ru": "Откройте SiberiaGB, чтобы загрузить данные",
      "uk": "Відкрийте SiberiaGB, щоб завантажити дані",
      "de": "Öffne SiberiaGB, um die Daten zu laden",
    ])
  }

  static func name(_ kind: Kind) -> String {
    switch kind {
    case .dayPlan:
      return pick(["pl": "Plan dnia", "en": "Day plan", "ru": "План дня", "uk": "План дня", "de": "Tagesplan"])
    case .tests:
      return pick(["pl": "Sprawdziany", "en": "Tests", "ru": "Контрольные", "uk": "Контрольні", "de": "Prüfungen"])
    case .homework:
      return pick([
        "pl": "Zadania domowe", "en": "Homework", "ru": "Домашние задания", "uk": "Домашні завдання",
        "de": "Hausaufgaben",
      ])
    case .lucky:
      return pick([
        "pl": "Szczęśliwy numerek", "en": "Lucky number", "ru": "Счастливый номер", "uk": "Щасливий номер",
        "de": "Glückszahl",
      ])
    case .grades:
      return pick([
        "pl": "Ostatnie oceny", "en": "Latest grades", "ru": "Последние оценки", "uk": "Останні оцінки",
        "de": "Neueste Noten",
      ])
    case .average:
      return pick(["pl": "Średnia", "en": "Average", "ru": "Средний балл", "uk": "Середній бал", "de": "Durchschnitt"])
    case .messages:
      return pick(["pl": "Wiadomości", "en": "Messages", "ru": "Сообщения", "uk": "Повідомлення", "de": "Nachrichten"])
    case .breaks:
      return pick([
        "pl": "Do wolnego", "en": "Until the break", "ru": "До каникул", "uk": "До канікул",
        "de": "Bis zu den Ferien",
      ])
    case .attendance:
      return pick([
        "pl": "Frekwencja", "en": "Attendance", "ru": "Посещаемость", "uk": "Відвідуваність", "de": "Anwesenheit",
      ])
    case .tomorrow:
      return pick(["pl": "Jutro", "en": "Tomorrow", "ru": "Завтра", "uk": "Завтра", "de": "Morgen"])
    }
  }

  static func description(_ kind: Kind) -> String {
    switch kind {
    case .dayPlan:
      return pick([
        "pl": "Wszystkie lekcje dnia z salami, zastępstwami i sprawdzianami.",
        "en": "All of the day's lessons with rooms, substitutions and tests.",
        "ru": "Все уроки дня с кабинетами, заменами и контрольными.",
        "uk": "Усі уроки дня з кабінетами, замінами й контрольними.",
        "de": "Alle Stunden des Tages mit Räumen, Vertretungen und Prüfungen.",
      ])
    case .tests:
      return pick([
        "pl": "Najbliższe sprawdziany i kartkówki.",
        "en": "The next tests and quizzes.",
        "ru": "Ближайшие контрольные и самостоятельные.",
        "uk": "Найближчі контрольні та самостійні.",
        "de": "Die nächsten Prüfungen und Tests.",
      ])
    case .homework:
      return pick([
        "pl": "Zadania do zrobienia, od najbliższego terminu.",
        "en": "Homework to do, soonest first.",
        "ru": "Домашние задания по сроку сдачи.",
        "uk": "Домашні завдання за терміном здачі.",
        "de": "Offene Hausaufgaben, die nächste zuerst.",
      ])
    case .lucky:
      return pick([
        "pl": "Dzisiejszy szczęśliwy numerek z dziennika.",
        "en": "Today's lucky number from the diary.",
        "ru": "Сегодняшний счастливый номер из дневника.",
        "uk": "Сьогоднішній щасливий номер із щоденника.",
        "de": "Die heutige Glückszahl aus dem Klassenbuch.",
      ])
    case .grades:
      return pick([
        "pl": "Cztery ostatnie oceny w kolorach.",
        "en": "Your four latest grades in colour.",
        "ru": "Четыре последние оценки в цвете.",
        "uk": "Чотири останні оцінки в кольорі.",
        "de": "Die vier neuesten Noten in Farbe.",
      ])
    case .average:
      return pick([
        "pl": "Średnia z przedmiotów, zmiana od tygodnia i najniższa średnia.",
        "en": "The average of your subjects, its change this week and the lowest one.",
        "ru": "Средний балл по предметам, изменение за неделю и самый низкий.",
        "uk": "Середній бал з предметів, зміна за тиждень і найнижчий.",
        "de": "Der Durchschnitt der Fächer, die Änderung seit einer Woche und der niedrigste.",
      ])
    case .messages:
      return pick([
        "pl": "Nieprzeczytane wiadomości i ogłoszenia.",
        "en": "Unread messages and announcements.",
        "ru": "Непрочитанные сообщения и объявления.",
        "uk": "Непрочитані повідомлення й оголошення.",
        "de": "Ungelesene Nachrichten und Mitteilungen.",
      ])
    case .breaks:
      return pick([
        "pl": "Ile dni zostało do najbliższych dni wolnych.",
        "en": "How many days are left until the next days off.",
        "ru": "Сколько дней осталось до ближайших выходных.",
        "uk": "Скільки днів лишилося до найближчих вихідних.",
        "de": "Wie viele Tage bis zu den nächsten freien Tagen bleiben.",
      ])
    case .attendance:
      return pick([
        "pl": "Frekwencja i godziny do usprawiedliwienia.",
        "en": "Attendance and absences still to excuse.",
        "ru": "Посещаемость и пропуски без уважительной причины.",
        "uk": "Відвідуваність і пропуски без поважної причини.",
        "de": "Anwesenheit und noch unentschuldigte Fehlstunden.",
      ])
    case .tomorrow:
      return pick([
        "pl": "Kiedy zaczynasz i kończysz następnego dnia i co cię czeka.",
        "en": "When the next school day starts and ends, and what is on it.",
        "ru": "Когда начинается и заканчивается следующий учебный день.",
        "uk": "Коли починається й закінчується наступний навчальний день.",
        "de": "Wann der nächste Schultag beginnt und endet und was ansteht.",
      ])
    }
  }
}
