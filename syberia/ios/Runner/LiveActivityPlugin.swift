import ActivityKit
import Flutter
import Foundation

/// Starts, moves on and ends the lesson Live Activity for Flutter. iOS lets
/// an app start one only while it is on screen; the background sync can
/// still move a running one on to the next lesson.
enum LiveLessons {
  static func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "SiberiaLiveLessons") else { return }
    let channel = FlutterMethodChannel(
      name: "siberia/live_activity", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard #available(iOS 16.2, *) else {
        result(call.method == "supported" ? false : nil)
        return
      }
      switch call.method {
      case "supported":
        result(ActivityAuthorizationInfo().areActivitiesEnabled)
      case "update":
        guard let arguments = call.arguments as? [String: Any],
          let raw = arguments["state"] as? String,
          let data = raw.data(using: .utf8),
          let state = try? JSONDecoder().decode(
            LessonActivityAttributes.ContentState.self, from: data)
        else {
          result(FlutterError(code: "invalid_arguments", message: nil, details: nil))
          return
        }
        let profile = arguments["profile"] as? String ?? ""
        Task {
          result(await LiveLessonActivity.show(state, profile: profile))
        }
      case "end":
        Task {
          await LiveLessonActivity.endAll()
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

@available(iOS 16.2, *)
enum LiveLessonActivity {
  /// Shows [state], in the running activity of [profile] or a new one.
  /// Returns whether an activity shows it now.
  static func show(_ state: LessonActivityAttributes.ContentState, profile: String) async -> Bool {
    let content = ActivityContent(
      state: state,
      // Past the countdown's end the activity says it waits for the app.
      staleDate: Date(timeIntervalSince1970: state.to / 1000 + 60),
      relevanceScore: 50)
    var shown = false
    for activity in Activity<LessonActivityAttributes>.activities {
      if !shown && activity.attributes.profile == profile
        && activity.activityState == .active
      {
        await activity.update(content)
        shown = true
      } else {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
    if shown { return true }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
    do {
      _ = try Activity.request(
        attributes: LessonActivityAttributes(profile: profile), content: content, pushType: nil)
      return true
    } catch {
      // Not on screen (a background sync), or iOS refused: the next time
      // the app opens it tries again.
      return false
    }
  }

  static func endAll() async {
    for activity in Activity<LessonActivityAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
}
