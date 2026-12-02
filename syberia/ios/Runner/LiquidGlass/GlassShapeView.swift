import Flutter
import SwiftUI
import UIKit

final class GlassShapeFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    GlassShapeView(frame: frame, viewId: viewId, arguments: args, messenger: messenger)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

/// The handle on the corner of a tile, as Control Center draws it: a thick
/// band of glass bent along the corner, with round ends.
///
/// Its centre line is a quarter of the circle of the tile's corner, from
/// the right edge down to the bottom one, each end run on straight for a
/// little. UIKit's glass only takes rounded rectangles, so the band is
/// SwiftUI's glass in a shape of its own.
struct CornerBand {
  var centerX: CGFloat = 0
  var centerY: CGFloat = 0
  var radius: CGFloat = 22
  var thickness: CGFloat = 15
  var run: CGFloat = 4
  var mirrored = false

  init() {}

  init(_ args: [String: Any]) {
    centerX = CGFloat((args["centerX"] as? NSNumber)?.doubleValue ?? 0)
    centerY = CGFloat((args["centerY"] as? NSNumber)?.doubleValue ?? 0)
    radius = CGFloat((args["radius"] as? NSNumber)?.doubleValue ?? 22)
    thickness = CGFloat((args["thickness"] as? NSNumber)?.doubleValue ?? 15)
    run = CGFloat((args["run"] as? NSNumber)?.doubleValue ?? 4)
    mirrored = args["mirrored"] as? Bool ?? false
  }

  /// The band's outline in a box [width] wide.
  func cgPath(width: CGFloat) -> CGPath {
    let line = CGMutablePath()
    line.move(to: CGPoint(x: centerX + radius, y: centerY - run))
    line.addLine(to: CGPoint(x: centerX + radius, y: centerY))
    line.addRelativeArc(
      center: CGPoint(x: centerX, y: centerY), radius: radius, startAngle: 0, delta: .pi / 2)
    line.addLine(to: CGPoint(x: centerX - run, y: centerY + radius))
    let band = line.copy(
      strokingWithWidth: thickness, lineCap: .round, lineJoin: .round, miterLimit: 10)
    guard mirrored else { return band }
    var flip = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0)
    return band.copy(using: &flip) ?? band
  }
}

struct CornerBandShape: Shape {
  var band: CornerBand

  func path(in rect: CGRect) -> Path {
    Path(band.cgPath(width: rect.width))
  }
}

final class GlassShapeModel: ObservableObject {
  @Published var band = CornerBand()
  @Published var tint: UIColor?
  @Published var dark = false
}

#if compiler(>=6.2)
  @available(iOS 26.0, *)
  struct GlassShapeContent: View {
    @ObservedObject var model: GlassShapeModel

    var body: some View {
      let glass: Glass =
        if let tint = model.tint {
          .regular.tint(Color(uiColor: tint))
        } else {
          .regular
        }
      Color.clear
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassEffect(glass, in: CornerBandShape(band: model.band))
        .environment(\.colorScheme, model.dark ? .dark : .light)
    }
  }
#endif

/// Apple's glass in the shape of a tile's corner handle, as a background.
/// Flutter keeps every gesture, so the view never takes touches.
final class GlassShapeView: NSObject, FlutterPlatformView {
  private let host: UIView
  private let channel: FlutterMethodChannel
  private let model = GlassShapeModel()
  private var hosting: UIViewController?
  // Older systems: a blur cut to the band, with a light rim.
  private var blur: UIVisualEffectView?
  private let blurMask = CAShapeLayer()
  private let rim = CAShapeLayer()

  init(frame: CGRect, viewId: Int64, arguments: Any?, messenger: FlutterBinaryMessenger) {
    host = UIView(frame: frame)
    channel = FlutterMethodChannel(
      name: "siberia/glass_shape/\(viewId)", binaryMessenger: messenger)
    super.init()

    host.backgroundColor = .clear
    host.isOpaque = false
    host.isUserInteractionEnabled = false

    var built = false
    #if compiler(>=6.2)
      if #available(iOS 26.0, *) {
        let controller = UIHostingController(rootView: GlassShapeContent(model: model))
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        controller.view.isUserInteractionEnabled = false
        controller.safeAreaRegions = []
        controller.view.frame = host.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(controller.view)
        hosting = controller
        built = true
      }
    #endif
    if !built {
      let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
      view.frame = host.bounds
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      let mask = UIView(frame: host.bounds)
      mask.layer.addSublayer(blurMask)
      view.mask = mask
      host.addSubview(view)
      rim.fillColor = UIColor.clear.cgColor
      rim.lineWidth = 1
      host.layer.addSublayer(rim)
      blur = view
    }

    apply(arguments)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.apply(call.arguments)
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { host }

  private func apply(_ arguments: Any?) {
    guard let args = arguments as? [String: Any] else { return }
    let dark = args["dark"] as? Bool ?? false
    let band = CornerBand(args)
    let tint = (args["tint"] as? NSNumber).map { UIColor(argb: $0.int64Value) }
    host.overrideUserInterfaceStyle = dark ? .dark : .light
    model.band = band
    model.tint = tint
    model.dark = dark
    guard let blur else { return }
    let path = band.cgPath(width: host.bounds.width)
    blurMask.path = path
    blurMask.frame = host.bounds
    blur.mask?.frame = host.bounds
    blur.contentView.backgroundColor = tint
    rim.path = path
    rim.strokeColor = UIColor.white.withAlphaComponent(dark ? 0.35 : 0.9).cgColor
  }
}
