part of '../app_shell.dart';

// Today's lists in every design: the news, the homework and the tests, a
// row for each. Glass groups them on one card with hairlines between, as
// the system's own apps do; Classic on a Material card with dividers;
// Expressive as a segmented list, each row on a piece of its own.

/// Rows grouped as the design groups a list, a hairline between them from
/// [indent] on in the glass and Classic designs.
class _TodayGroup extends StatelessWidget {
  const _TodayGroup({required this.children, this.indent = 68, this.footer});

  final List<Widget> children;
  final double indent;

  /// Under the rows, across the whole card.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    if (_DesktopScope.of(context)) return _onCard(context);
    final look = _TodayLook.of(context);
    if (look == _TodayLook.expressive) return _segments(context);
    final glass = look == _TodayLook.glass;
    final colors = Theme.of(context).colorScheme;
    final line = glass
        ? colors.outlineVariant.withValues(alpha: 0.6)
        : colors.outlineVariant;
    return Material(
      color: _glassCardColor(context),
      borderRadius: BorderRadius.circular(glass ? _glassCardRadius : 14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              Divider(height: 1, thickness: 1, indent: indent, color: line),
            child,
          ],
          if (footer != null) ...[
            Divider(height: 1, thickness: 1, color: line),
            footer!,
          ],
        ],
      ),
    );
  }

  /// On a computer the card around has the title too: the rows go on it
  /// as they are, the footer under a hairline.
  Widget _onCard(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...children,
      if (footer != null) ...[
        Divider(height: 9, thickness: 1, color: _DesktopLook.of(context).line),
        footer!,
      ],
    ],
  );

  /// Each row on a piece of its own, two points apart: the outer corners
  /// of the list round, the inner ones nearly square.
  Widget _segments(BuildContext context) {
    final pieces = [...children, ?footer];
    const outer = Radius.circular(Corners.largeIncreased);
    const inner = Radius.circular(Corners.extraSmall);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, piece) in pieces.indexed) ...[
          if (index > 0) const SizedBox(height: Space.connected),
          Material(
            color: _glassCardColor(context),
            borderRadius: BorderRadius.vertical(
              top: index == 0 ? outer : inner,
              bottom: index == pieces.length - 1 ? outer : inner,
            ),
            clipBehavior: Clip.antiAlias,
            child: piece,
          ),
        ],
      ],
    );
  }
}

/// The styles of a row of Today's lists: its title, and the small lines
/// over and under it.
({TextStyle? title, TextStyle? meta}) _rowStyles(BuildContext context) {
  final theme = Theme.of(context);
  final muted = theme.colorScheme.onSurfaceVariant;
  if (_DesktopScope.of(context)) {
    final look = _DesktopLook.of(context);
    return (
      title: look.body.copyWith(fontWeight: FontWeight.w600),
      meta: look.note.copyWith(color: look.text2),
    );
  }
  return switch (_TodayLook.of(context)) {
    _TodayLook.glass => (
      title: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      meta: theme.textTheme.bodySmall?.copyWith(fontSize: 13, color: muted),
    ),
    _TodayLook.classic => (
      title: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
      meta: theme.textTheme.bodySmall?.copyWith(color: muted),
    ),
    _TodayLook.expressive => (
      title: ExpressiveType.of(context).bodyLarge,
      meta: theme.textTheme.bodySmall?.copyWith(color: muted),
    ),
  };
}

/// One row of a list: what leads it, a small line over its title, and a
/// note on the right.
class _TodayRow extends StatelessWidget {
  const _TodayRow({
    required this.leading,
    required this.title,
    this.over,
    this.under,
    this.trailing,
    this.onTap,
    super.key,
  });

  final Widget leading;
  final String title;
  final String? over;
  final Widget? under;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final desktop = _DesktopScope.of(context);
    final styles = _rowStyles(context);
    final meta = styles.meta;
    // With large text the note on the right joins the line over the
    // title, which keeps the row's width.
    final large = _glassLargeText(context);
    final overText = large && trailing != null
        ? [?over, trailing!].join(' · ')
        : over;
    final row = Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (overText != null)
                Text(
                  overText,
                  maxLines: large ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: meta,
                ),
              _WholeWords(
                title,
                // On a computer a row has a line for its title.
                maxLines: large ? 3 : (desktop ? 1 : 2),
                style: styles.title?.copyWith(overflow: TextOverflow.ellipsis),
              ),
              ?under,
            ],
          ),
        ),
        if (trailing != null && !large) ...[
          const SizedBox(width: 8),
          Text(trailing!, style: meta),
        ],
      ],
    );
    // On a computer, a rounded row a little in from the card's edges.
    if (desktop) {
      final radius = BorderRadius.circular(_DesktopLook.of(context).navRadius);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: _DesktopLook.of(context).cardRow,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: row,
            ),
          ),
        ),
      );
    }
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: row,
      ),
    );
  }
}

/// Homework still to do on one card, each with its circle to tick; ticked,
/// it stays struck through until its day, and a tap takes the tick back.
class _TodayHomework extends StatelessWidget {
  const _TodayHomework(this.controller, this.items, {required this.now});
  final AppController controller;
  final List<SchoolEvent> items;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final styles = _rowStyles(context);
    final meta = styles.meta;
    // The circle to tick answers in 48 points, as Material asks.
    final glass = _TodayLook.of(context) == _TodayLook.glass;
    final target = glass ? 40.0 : 48.0;
    return _TodayGroup(
      indent: glass ? 60 : 64,
      children: [
        for (final item in items)
          Builder(
            key: ValueKey('homework-${item.id}'),
            builder: (context) {
              final done = controller.isHomeworkDone(item);
              final canMark = controller.canUseStudentToolsFor(item.source);
              final subject = item.subject.isEmpty
                  ? context.tr('homeworkItem')
                  : _SubjectScope.of(context, item.subject);
              final days = calendarDaysBetween(now, item.date);
              final soon = !done && (days == 0 || days == 1);
              return InkWell(
                onTap: () => _showHomeworkDetails(context, item),
                child: Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    glass ? 8 : 4,
                    6,
                    16,
                    6,
                  ),
                  child: Row(
                    children: [
                      if (canMark)
                        _DoneCheck(
                          key: ValueKey('homework-done-${item.id}'),
                          target: target,
                          done: done,
                          onChanged: (value) => _setHomeworkDone(
                            context,
                            controller,
                            item,
                            value,
                          ),
                        )
                      else
                        SizedBox(width: target),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _homeworkTitle(context, item),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: styles.title?.copyWith(
                                  color: done ? muted : null,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: SubjectColors.colors(
                                        _SubjectScope.colorsOf(context)
                                            .indexOf(item.subject),
                                        theme.brightness,
                                      ).accent,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '$subject · ${done ? context.tr('homeworkDoneSection') : _dueLabel(context, item.date, now)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: soon
                                          ? meta?.copyWith(
                                              color: theme.colorScheme.error,
                                              fontWeight: FontWeight.w600,
                                            )
                                          : meta,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Tests and events on one card, each under its weekday and day.
class _TodayEvents extends StatelessWidget {
  const _TodayEvents(this.items);
  final List<SchoolEvent> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final look = _TodayLook.of(context);
    // The weekday in the colour of the block's heading.
    final red = switch (look) {
      _TodayLook.glass => _GlassTones.of(context, _GlassTones.events),
      _TodayLook.classic => _blockScheme(context, _GlassTones.events).primary,
      _TodayLook.expressive => theme.colorScheme.primary,
    };
    final dayStyle = switch (look) {
      _TodayLook.glass => theme.textTheme.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.2,
        fontWeight: FontWeight.w700,
      ),
      _TodayLook.classic => theme.textTheme.titleLarge?.copyWith(
        height: 1.2,
        fontWeight: FontWeight.w700,
      ),
      _TodayLook.expressive => ExpressiveType.of(
        context,
      ).titleLarge?.copyWith(height: 1.2),
    };
    final meta = _rowStyles(context).meta;
    return _TodayGroup(
      indent: 68,
      children: [
        for (final item in items)
          Builder(
            key: ValueKey('event-${item.id}'),
            builder: (context) {
              final (:type, :label, :text) = _eventType(item);
              final hasSubject =
                  item.subject.isNotEmpty && item.subject != 'Librus';
              final title = hasSubject
                  ? _SubjectScope.of(context, item.subject)
                  : (item.title.isEmpty ? (label ?? '') : item.title);
              final details = [
                if (label != null &&
                    !_plainPolish(title).startsWith(_plainPolish(label)))
                  label,
                if (hasSubject &&
                    text.trim().isNotEmpty &&
                    _plainPolish(text.trim()) != _plainPolish(label ?? ''))
                  text.trim(),
              ].join(' · ');
              return _TodayRow(
                leading: SizedBox(
                  width: 40,
                  // Smaller with large text rather than "1" over "0".
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _shortWeekday(context, item.date).toUpperCase(),
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: red,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${item.date.day}', style: dayStyle),
                      ),
                    ],
                  ),
                ),
                title: title,
                under: details.isEmpty
                    ? null
                    : Text(
                        details,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: meta,
                      ),
                onTap: () =>
                    _ControllerScope.maybeOf(context)?.selectTab(_Pages.events),
              );
            },
          ),
      ],
    );
  }
}
