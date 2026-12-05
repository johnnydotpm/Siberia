import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.x contrast ratio of two colours, from 1 to 21.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

/// Every text under [within] that reads at less than WCAG's AA against what
/// it stands on, as "text: ratio": 4.5:1, or 3:1 for large text (24 points,
/// or 18.66 bold) and for icons. What it stands on is the colour of the
/// nearest Material, box or decoration above it, laid over those under it.
List<String> lowContrast(WidgetTester tester, Finder within) {
  final failures = <String>{};
  final texts = find.descendant(of: within, matching: find.byType(RichText));
  for (final element in texts.evaluate()) {
    final background = _backgroundOf(element);
    void walk(InlineSpan span, TextStyle? inherited) {
      if (span is! TextSpan) return;
      final style = inherited == null
          ? span.style
          : inherited.merge(span.style);
      final text = span.text;
      final color = style?.color;
      if (text != null && text.trim().isNotEmpty && color != null) {
        final icon = (style?.fontFamily ?? '').contains(
          RegExp('Icons|Symbols'),
        );
        final size = style?.fontSize ?? 14;
        final bold = (style?.fontWeight ?? FontWeight.w400).value >= 700;
        final large = icon || size >= 24 || (size >= 18.66 && bold);
        final ratio = contrast(Color.alphaBlend(color, background), background);
        if (ratio < (large ? 3 : 4.5)) {
          failures.add('"$text": ${ratio.toStringAsFixed(2)}');
        }
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child, style);
      }
    }

    walk((element.widget as RichText).text, null);
  }
  return failures.toList();
}

/// The colour [element] is drawn on.
Color _backgroundOf(Element element) {
  final layers = <Color>[];
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    final Color? color = switch (widget) {
      Material(:final type, :final color)
          when type != MaterialType.transparency =>
        color,
      ColoredBox(:final color) => color,
      DecoratedBox(
        decoration: BoxDecoration(:final color),
        position: DecorationPosition.background,
      ) =>
        color,
      DecoratedBox(
        decoration: ShapeDecoration(:final color),
        position: DecorationPosition.background,
      ) =>
        color,
      _ => null,
    };
    if (color == null || color.a == 0) return true;
    layers.add(color);
    return color.a < 1;
  });
  var base = layers.isNotEmpty && layers.last.a >= 1
      ? layers.removeLast()
      : Theme.of(element).scaffoldBackgroundColor;
  for (final layer in layers.reversed) {
    base = Color.alphaBlend(layer, base);
  }
  return base;
}
