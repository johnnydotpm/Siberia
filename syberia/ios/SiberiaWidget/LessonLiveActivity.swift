import ActivityKit
import SwiftUI
import WidgetKit

// MARK: - Lesson Live Activity

private let liveAccent = Color(red: 0x5F / 255, green: 0xC4 / 255, blue: 0xEC / 255)
private let liveAmber = Color(red: 1, green: 0xC4 / 255, blue: 0x6B / 255)

private func liveTime(_ date: Date) -> String {
  date.formatted(Date.FormatStyle(date: .omitted, time: .shortened))
}

/// "koniec za 12:34": the label around the live countdown.
private func liveCountdown(_ state: LessonActivityAttributes.ContentState) -> Text {
  let template = state.isBreak
    ? state.label("startsIn", "%s") : state.label("endsIn", "%s")
  let parts = template.components(separatedBy: "%s")
  let timer = Text(timerInterval: state.fromDate...state.toDate, countsDown: true)
  return Text(parts.first ?? "") + timer + Text(parts.count > 1 ? parts[1] : "")
}

private func liveTitle(_ state: LessonActivityAttributes.ContentState) -> String {
  state.isBreak ? state.label("break", "Przerwa") : state.label("now", "Teraz")
}

private func liveLessonOf(_ state: LessonActivityAttributes.ContentState) -> String {
  var text = state.label("lessonOf", "%d / %d")
  for value in ["\(state.index)", "\(state.count)"] {
    guard let range = text.range(of: "%d") else { break }
    text.replaceSubrange(range, with: value)
  }
  return text
}

/// The lock screen banner: the lesson, its countdown, the day's progress and
/// the lesson after it.
private struct LessonLockScreenView: View {
  let state: LessonActivityAttributes.ContentState
  let stale: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        Text(liveTitle(state).uppercased())
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(state.isBreak ? liveAmber : liveAccent)
        Spacer(minLength: 8)
        Text(liveLessonOf(state))
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.secondary)
      }
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(state.subject)
          .font(.system(size: 20, weight: .bold))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        if state.substitution {
          Text(state.label("substitution", "Zastępstwo"))
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color(red: 0x3D / 255, green: 0x2A / 255, blue: 0))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(liveAmber, in: Capsule())
            .lineLimit(1)
        }
        Spacer(minLength: 4)
        if !state.room.isEmpty {
          Text(state.room)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      HStack(alignment: .firstTextBaseline) {
        Text("\(liveTime(state.startDate))–\(liveTime(state.endDate))")
          .foregroundStyle(.secondary)
        Spacer(minLength: 8)
        if !stale {
          liveCountdown(state)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .fontWeight(.semibold)
        }
      }
      .font(.system(size: 14))
      if !stale {
        ProgressView(timerInterval: state.fromDate...state.toDate, countsDown: false) {
          EmptyView()
        } currentValueLabel: {
          EmptyView()
        }
        .tint(state.isBreak ? liveAmber : liveAccent)
      }
      if let next = state.nextSubject, let start = state.nextStartDate {
        HStack(spacing: 4) {
          Text(state.label("next", "Następna lekcja") + ":")
            .foregroundStyle(.secondary)
          Text(next).fontWeight(.semibold).lineLimit(1)
          Spacer(minLength: 4)
          Text([liveTime(start), state.nextRoom ?? ""].filter { !$0.isEmpty }
            .joined(separator: " · "))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .font(.system(size: 13))
      }
    }
    .padding(16)
  }
}

@available(iOS 16.2, *)
struct LessonLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LessonActivityAttributes.self) { context in
      LessonLockScreenView(state: context.state, stale: context.isStale)
        .activityBackgroundTint(Color.black.opacity(0.55))
        .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      let state = context.state
      let tint = state.isBreak ? liveAmber : liveAccent
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          VStack(alignment: .leading, spacing: 2) {
            Text(liveTitle(state)).font(.system(size: 12, weight: .semibold))
              .foregroundStyle(tint)
            Text(liveLessonOf(state)).font(.system(size: 11)).foregroundStyle(.secondary)
          }
          .padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.trailing) {
          if !context.isStale {
            Text(timerInterval: state.fromDate...state.toDate, countsDown: true)
              .monospacedDigit()
              .font(.system(size: 20, weight: .semibold))
              .foregroundStyle(tint)
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: 80, alignment: .trailing)
              .padding(.trailing, 4)
          }
        }
        DynamicIslandExpandedRegion(.center) {
          HStack(spacing: 6) {
            Text(state.subject).font(.system(size: 17, weight: .bold)).lineLimit(1)
            if !state.room.isEmpty {
              Text(state.room).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1)
            }
          }
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 6) {
            if !context.isStale {
              ProgressView(timerInterval: state.fromDate...state.toDate, countsDown: false) {
                EmptyView()
              } currentValueLabel: {
                EmptyView()
              }
              .tint(tint)
            }
            if let next = state.nextSubject, let start = state.nextStartDate {
              HStack {
                Text(state.label("next", "Następna lekcja") + ": " + next).lineLimit(1)
                Spacer(minLength: 4)
                Text(liveTime(start)).foregroundStyle(.secondary)
              }
              .font(.system(size: 13))
            }
          }
          .padding(.horizontal, 4)
        }
      } compactLeading: {
        Text(state.subject)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(tint)
          .lineLimit(1)
          .frame(maxWidth: 64)
      } compactTrailing: {
        Text(timerInterval: state.fromDate...state.toDate, countsDown: true)
          .monospacedDigit()
          .font(.system(size: 13, weight: .semibold))
          .multilineTextAlignment(.trailing)
          .frame(maxWidth: 44)
      } minimal: {
        ProgressView(timerInterval: state.fromDate...state.toDate, countsDown: true) {
          EmptyView()
        } currentValueLabel: {
          Image(systemName: state.isBreak ? "cup.and.saucer.fill" : "book.fill")
            .font(.system(size: 10))
        }
        .progressViewStyle(.circular)
        .tint(tint)
      }
      .keylineTint(tint)
    }
  }
}
