part of '../app_shell.dart';

// The pieces the desktop pages are laid out with: rows and columns whose
// cards end on one line, however much each has to show.

/// How wide a child of a [_StretchRow] is: [width] when set, else its share
/// of what is left by [flex].
class _StretchData extends ContainerBoxParentData<RenderBox> {
  double? width;
  int flex = 1;
}

/// Sets how wide a child of a [_StretchRow] is.
class _Slot extends ParentDataWidget<_StretchData> {
  const _Slot({required super.child, this.width, this.flex = 1});

  final double? width;
  final int flex;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _StretchData;
    if (data.width == width && data.flex == flex) return;
    data
      ..width = width
      ..flex = flex;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _StretchRow;
}

/// Children side by side, [gap] apart, all as tall as the tallest: each is
/// measured at its width, then laid out again at the tallest one's height,
/// so cards of a row end on one line. Unlike [IntrinsicHeight] it measures
/// by laying out, which works with any child.
class _StretchRow extends MultiChildRenderObjectWidget {
  const _StretchRow({required super.children, this.gap = 16});

  final double gap;

  @override
  _RenderStretchRow createRenderObject(BuildContext context) =>
      _RenderStretchRow(gap, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderStretchRow renderObject,
  ) => renderObject
    ..gap = gap
    ..textDirection = Directionality.of(context);
}

class _RenderStretchRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _StretchData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _StretchData> {
  _RenderStretchRow(this._gap, this._textDirection);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  ui.TextDirection _textDirection;
  set textDirection(ui.TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StretchData) child.parentData = _StretchData();
  }

  List<double> _widths(double width) {
    var fixed = 0.0;
    var flex = 0;
    var count = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _StretchData;
      if (data.width != null) {
        fixed += data.width!;
      } else {
        flex += data.flex;
      }
      count++;
    }
    final free = math.max(0.0, width - fixed - _gap * math.max(0, count - 1));
    return [
      for (var child = firstChild; child != null; child = childAfter(child))
        switch ((child.parentData! as _StretchData)) {
          final data when data.width != null => data.width!,
          final data => flex == 0 ? 0.0 : free * data.flex / flex,
        },
    ];
  }

  double _height(
    double width,
    Size Function(RenderBox child, BoxConstraints constraints) measure,
  ) {
    final widths = _widths(width);
    var height = 0.0;
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final size = measure(
        child,
        BoxConstraints.tightFor(width: widths[index++]),
      );
      height = math.max(height, size.height);
    }
    return height;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final height = _height(
      constraints.maxWidth,
      ChildLayoutHelper.dryLayoutChild,
    );
    return constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height(
    width,
    (child, constraints) =>
        Size(0, child.getMinIntrinsicHeight(constraints.maxWidth)),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => _height(
    width,
    (child, constraints) =>
        Size(0, child.getMaxIntrinsicHeight(constraints.maxWidth)),
  );

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final widths = _widths(width);
    // Measured first, each at its width.
    var height = constraints.minHeight;
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(
        BoxConstraints.tightFor(width: widths[index++]),
        parentUsesSize: true,
      );
      height = math.max(height, child.size.height);
    }
    height = math.min(height, constraints.maxHeight);
    // Then each as tall as the tallest.
    final rtl = _textDirection == ui.TextDirection.rtl;
    var x = 0.0;
    index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final childWidth = widths[index++];
      if (child.size.height != height) {
        child.layout(
          BoxConstraints.tightFor(width: childWidth, height: height),
          parentUsesSize: true,
        );
      }
      (child.parentData! as _StretchData).offset = Offset(
        rtl ? width - x - childWidth : x,
        0,
      );
      x += childWidth + _gap;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Children one under another, [gap] apart. When it is given more height
/// than they need, the child at [stretch] takes what is over, so the
/// column ends where its neighbour in a [_StretchRow] does.
class _StretchColumn extends MultiChildRenderObjectWidget {
  const _StretchColumn({
    required super.children,
    this.stretch,
    this.gap = 16,
    super.key,
  });

  /// The child that grows; the last when null.
  final int? stretch;
  final double gap;

  @override
  _RenderStretchColumn createRenderObject(BuildContext context) =>
      _RenderStretchColumn(stretch, gap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderStretchColumn renderObject,
  ) => renderObject
    ..stretch = stretch
    ..gap = gap;
}

class _StretchColumnData extends ContainerBoxParentData<RenderBox> {}

class _RenderStretchColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _StretchColumnData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _StretchColumnData> {
  _RenderStretchColumn(this._stretch, this._gap);

  int? _stretch;
  set stretch(int? value) {
    if (value == _stretch) return;
    _stretch = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StretchColumnData) {
      child.parentData = _StretchColumnData();
    }
  }

  double _height(
    double width,
    double Function(RenderBox child, double width) measure,
  ) {
    var height = 0.0;
    var count = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      height += measure(child, width);
      count++;
    }
    return height + _gap * math.max(0, count - 1);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final height = _height(
      constraints.maxWidth,
      (child, width) => ChildLayoutHelper.dryLayoutChild(
        child,
        BoxConstraints.tightFor(width: width),
      ).height,
    );
    return constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _height(width, (child, width) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _height(width, (child, width) => child.getMaxIntrinsicHeight(width));

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final children = getChildrenAsList();
    var height = 0.0;
    for (final child in children) {
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      height += child.size.height;
    }
    height += _gap * math.max(0, children.length - 1);
    final over = constraints.hasBoundedHeight
        ? constraints.maxHeight - height
        : 0.0;
    if (over > 0.5 && children.isNotEmpty) {
      final grows =
          children[(_stretch ?? children.length - 1).clamp(
            0,
            children.length - 1,
          )];
      grows.layout(
        BoxConstraints.tightFor(width: width, height: grows.size.height + over),
        parentUsesSize: true,
      );
      height += over;
    }
    var y = 0.0;
    for (final child in children) {
      (child.parentData! as _StretchColumnData).offset = Offset(0, y);
      y += child.size.height + _gap;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
