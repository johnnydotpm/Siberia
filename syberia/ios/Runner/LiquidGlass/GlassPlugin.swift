import Flutter
import UIKit

/// Native Liquid Glass for the Flutter UI.
///
/// Flutter draws its own pixels, so the only way to show Apple's real material
/// is to host UIKit views as platform views. The bars are long-standing UIKit
/// classes that the system itself renders as Liquid Glass on iOS 26 and newer.
enum LiquidGlass {
  static func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "SiberiaLiquidGlass") else { return }
    let messenger = registrar.messenger()

    let channel = FlutterMethodChannel(name: "siberia/glass", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "capabilities":
        result(LiquidGlass.capabilities)
      case "confirm":
        LiquidGlass.confirm(call.arguments, result: result)
      case "pickTime":
        LiquidGlass.pickTime(call.arguments, result: result)
      case "coverScreen":
        result(LiquidGlass.coverScreen())
      case "uncoverScreen":
        LiquidGlass.uncoverScreen(call.arguments)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    registrar.register(GlassTabBarFactory(messenger: messenger), withId: "siberia/glass_tab_bar")
    registrar.register(
      GlassBarButtonsFactory(messenger: messenger), withId: "siberia/glass_bar_buttons")
    registrar.register(GlassSurfaceFactory(messenger: messenger), withId: "siberia/glass_surface")
    registrar.register(GlassToolbarFactory(messenger: messenger), withId: "siberia/glass_toolbar")
    registrar.register(
      GlassMenuButtonFactory(messenger: messenger), withId: "siberia/glass_menu_button")
    registrar.register(
      GlassSegmentedFactory(messenger: messenger), withId: "siberia/glass_segmented")
    registrar.register(GlassSwitchFactory(messenger: messenger), withId: "siberia/glass_switch")
    registrar.register(GlassShapeFactory(messenger: messenger), withId: "siberia/glass_shape")
  }

  /// Asks before something that cannot be undone, the way iOS asks: an
  /// action sheet with the destructive choice and Cancel apart below it.
  /// Answers true once confirmed, false otherwise, and nil when there is
  /// nothing to present it from.
  static func confirm(_ arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any], let presenter = topViewController() else {
      result(nil)
      return
    }
    // An iPad has no edge to bring a sheet up from, and asks in the middle.
    let style: UIAlertController.Style =
      UIDevice.current.userInterfaceIdiom == .pad ? .alert : .actionSheet
    let sheet = UIAlertController(
      title: args["title"] as? String,
      message: args["message"] as? String,
      preferredStyle: style)
    var answered = false
    func answer(_ value: Bool) {
      guard !answered else { return }
      answered = true
      result(value)
    }
    sheet.addAction(
      UIAlertAction(title: args["action"] as? String, style: .destructive) { _ in answer(true) })
    sheet.addAction(
      UIAlertAction(title: args["cancel"] as? String, style: .cancel) { _ in answer(false) })
    if let dark = args["dark"] as? Bool {
      sheet.overrideUserInterfaceStyle = dark ? .dark : .light
    }
    if let tint = args["tint"] as? NSNumber {
      sheet.view.tintColor = UIColor(argb: tint.int64Value)
    }
    presenter.present(sheet, animated: true)
  }

  /// Asks for a time on UIKit's own wheels, in a sheet with Cancel and Done
  /// at the top: on iOS 26 a sheet of Liquid Glass. Answers the minutes after
  /// midnight, or nil when cancelled; an error where there is nothing to
  /// present it from, for Flutter to ask instead.
  static func pickTime(_ arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any], let presenter = topViewController() else {
      result(FlutterError(code: "unavailable", message: nil, details: nil))
      return
    }
    let picker = TimePickerController(
      minutes: (args["minutes"] as? NSNumber)?.intValue ?? 0,
      title: args["title"] as? String,
      cancel: args["cancel"] as? String,
      done: args["done"] as? String,
      locale: args["locale"] as? String
    ) { minutes in
      result(minutes.map { NSNumber(value: $0) })
    }
    let sheet = UINavigationController(rootViewController: picker)
    if let dark = args["dark"] as? Bool {
      sheet.overrideUserInterfaceStyle = dark ? .dark : .light
    }
    if let tint = args["tint"] as? NSNumber {
      sheet.view.tintColor = UIColor(argb: tint.int64Value)
    }
    if let presentation = sheet.sheetPresentationController {
      if #available(iOS 16.0, *) {
        presentation.detents = [.custom { _ in 300 }]
      } else {
        presentation.detents = [.medium()]
      }
    }
    sheet.presentationController?.delegate = picker
    presenter.present(sheet, animated: true)
  }

  /// The view controller on top of the key window, which a sheet comes up
  /// over.
  /// The picture of the screen that a change of the whole look happens
  /// under, while there is one.
  private static var screenCover: UIView?

  /// Lays a picture of the window as it is now over it, UIKit's glass views
  /// and all, which a picture Flutter takes of its own layers would miss.
  /// True once it is there.
  static func coverScreen() -> Bool {
    screenCover?.removeFromSuperview()
    screenCover = nil
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let windows = scenes.flatMap { $0.windows }
    guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first,
      let picture = window.snapshotView(afterScreenUpdates: false)
    else { return false }
    picture.frame = window.bounds
    picture.isUserInteractionEnabled = false
    window.addSubview(picture)
    screenCover = picture
    return true
  }

  /// Takes the picture away the way Flutter's transitions do: a circle
  /// opening from a point ("reveal"), a fade ("dissolve"), or moving back
  /// as it fades ("zoom").
  static func uncoverScreen(_ arguments: Any?) {
    guard let picture = screenCover else { return }
    screenCover = nil
    let args = arguments as? [String: Any] ?? [:]
    let duration = (args["milliseconds"] as? NSNumber)?.doubleValue ?? 300
    let seconds = duration / 1000
    let done = { picture.removeFromSuperview() }
    switch args["kind"] as? String {
    case "reveal":
      let bounds = picture.bounds
      let center = CGPoint(
        x: (args["x"] as? NSNumber).map { CGFloat($0.doubleValue) } ?? bounds.midX,
        y: (args["y"] as? NSNumber).map { CGFloat($0.doubleValue) } ?? bounds.midY)
      // Far enough to clear the farthest corner.
      let reach = [
        CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
        CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY),
      ].map { hypot($0.x - center.x, $0.y - center.y) }.max() ?? 0
      func hole(_ radius: CGFloat) -> CGPath {
        let path = UIBezierPath(rect: bounds)
        path.append(
          UIBezierPath(
            arcCenter: center, radius: radius, startAngle: 0, endAngle: .pi * 2,
            clockwise: true))
        return path.cgPath
      }
      let mask = CAShapeLayer()
      mask.fillRule = .evenOdd
      mask.path = hole(reach)
      picture.layer.mask = mask
      CATransaction.begin()
      CATransaction.setCompletionBlock(done)
      let grow = CABasicAnimation(keyPath: "path")
      grow.fromValue = hole(0.01)
      grow.toValue = hole(reach)
      grow.duration = seconds
      // Flutter's easeInOutCubic.
      grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.65, 0, 0.35, 1)
      mask.add(grow, forKey: "reveal")
      CATransaction.commit()
    case "zoom":
      UIView.animate(
        withDuration: seconds, delay: 0, options: [.curveEaseOut],
        animations: {
          picture.alpha = 0
          picture.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        }, completion: { _ in done() })
    default:
      UIView.animate(
        withDuration: seconds, delay: 0, options: [.curveEaseOut],
        animations: { picture.alpha = 0 }, completion: { _ in done() })
    }
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let windows = scenes.flatMap { $0.windows }
    let window = windows.first { $0.isKeyWindow } ?? windows.first
    var top = window?.rootViewController
    while let presented = top?.presentedViewController, !presented.isBeingDismissed {
      top = presented
    }
    return top
  }

  /// Whether UIKit renders bars and effects as Liquid Glass in this process.
  static var isAvailable: Bool {
    // An app that opts out keeps the previous design even on iOS 26.
    if Bundle.main.object(forInfoDictionaryKey: "UIDesignRequiresCompatibility") as? Bool == true {
      return false
    }
    #if compiler(>=6.2)
      if #available(iOS 26.0, *) { return true }
    #endif
    return false
  }

  /// Bar heights are measured without a window, so they exclude safe areas.
  /// Flutter uses them for its first frame; each bar reports its real size
  /// once it is on screen.
  private static var capabilities: [String: Any] {
    [
      "liquidGlass": isAvailable,
      "tabBarHeight": Double(UITabBar().sizeThatFits(.zero).height),
      "tabBarHeadroom": Double(GlassTabBarView.lensHeadroom),
      "navigationBarHeight": Double(GlassBarButtonsView.fittingHeight(of: UINavigationBar())),
      "navigationBarRoom": Double(GlassBarButtonsView.shadowRoom),
    ]
  }
}

/// A transparent container that tells its owner whenever its geometry changes.
final class GlassHostView: UIView {
  var onLayout: (() -> Void)?

  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    onLayout?()
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    onLayout?()
  }
}

extension UIColor {
  /// Creates a colour from Flutter's `0xAARRGGBB` integer.
  convenience init(argb: Int64) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255)
  }
}

/// UIKit's wheels for a time, with Cancel and Done in the bar above them.
final class TimePickerController: UIViewController, UIAdaptivePresentationControllerDelegate {
  private let picker = UIDatePicker()
  private let finish: (Int?) -> Void
  private var finished = false
  private let cancelTitle: String?
  private let doneTitle: String?

  init(
    minutes: Int, title: String?, cancel: String?, done: String?, locale: String?,
    finish: @escaping (Int?) -> Void
  ) {
    self.finish = finish
    cancelTitle = cancel
    doneTitle = done
    super.init(nibName: nil, bundle: nil)
    self.title = title
    picker.datePickerMode = .time
    picker.preferredDatePickerStyle = .wheels
    if let locale { picker.locale = Locale(identifier: locale) }
    var parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
    parts.hour = minutes / 60
    parts.minute = minutes % 60
    if let date = Calendar.current.date(from: parts) { picker.date = date }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func viewDidLoad() {
    super.viewDidLoad()
    picker.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(picker)
    NSLayoutConstraint.activate([
      picker.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      picker.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
    ])
    let cancel = UIBarButtonItem(
      title: cancelTitle, style: .plain, target: self, action: #selector(cancelled))
    let done = UIBarButtonItem(
      title: doneTitle, style: .done, target: self, action: #selector(chosen))
    #if compiler(>=6.2)
      if #available(iOS 26.0, *) {
        done.style = .prominent
      }
    #endif
    navigationItem.leftBarButtonItem = cancel
    navigationItem.rightBarButtonItem = done
  }

  @objc private func cancelled() {
    complete(nil)
    dismiss(animated: true)
  }

  @objc private func chosen() {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: picker.date)
    complete((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    dismiss(animated: true)
  }

  /// Swiped away: as Cancel.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    complete(nil)
  }

  private func complete(_ minutes: Int?) {
    guard !finished else { return }
    finished = true
    finish(minutes)
  }
}
