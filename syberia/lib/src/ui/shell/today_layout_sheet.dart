part of '../app_shell.dart';

/// Which Today blocks show, and in what order.
Future<void> _showTodayLayoutSheet(
  BuildContext context,
  AppController controller,
) => showAppSheet<void>(
  context: context,
  compact: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final layout = controller.todayLayout;
      final defaults = controller.isParent
          ? TodayLayout.parentDefaults
          : TodayLayout.defaults;
      // A student's Today has no parent's blocks to arrange.
      bool shown(TodayBlock block) =>
          controller.isParent || !TodayBlock.parents.contains(block);
      void update(List<({TodayBlock block, bool visible})> blocks) =>
          controller.setTodayLayout(TodayLayout(List.unmodifiable(blocks)));
      return SafeArea(
        child: Padding(
          key: const ValueKey('today-layout-sheet'),
          // The rows' own 16 makes the sheet's 20.
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('todayScreen'),
                        style: _sheetTitleStyle(context),
                      ),
                    ),
                    TextButton(
                      onPressed: layout == defaults
                          ? null
                          : () => controller.setTodayLayout(defaults),
                      child: Text(context.tr('resetDefaults')),
                    ),
                  ],
                ),
              ),
              // Scrolls only when the sheet does not fit, as in landscape.
              Flexible(
                child: ReorderableListView(
                  shrinkWrap: true,
                  // Not always scrollable: while the rows fit, a drag on
                  // them still moves the sheet.
                  primary: false,
                  buildDefaultDragHandles: false,
                  onReorderItem: (from, to) {
                    final blocks = [...layout.blocks];
                    blocks.insert(to, blocks.removeAt(from));
                    update(blocks);
                  },
                  children: [
                    for (final (index, entry) in layout.blocks.indexed)
                      if (shown(entry.block))
                        _TodayBlockRow(
                          key: ValueKey('today-block-${entry.block.name}'),
                          index: index,
                          block: entry.block,
                          visible: entry.visible,
                          onVisible: (visible) {
                            final blocks = [...layout.blocks];
                            blocks[index] = (
                              block: entry.block,
                              visible: visible,
                            );
                            update(blocks);
                          },
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  ),
);

/// A block of Today in the sheet: a handle to move it by, its name and a
/// switch to show it.
class _TodayBlockRow extends StatelessWidget {
  const _TodayBlockRow({
    required this.index,
    required this.block,
    required this.visible,
    required this.onVisible,
    super.key,
  });

  final int index;
  final TodayBlock block;
  final bool visible;
  final ValueChanged<bool> onVisible;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: ReorderableDragStartListener(
      index: index,
      child: const AppIcon(Icons.drag_indicator_rounded),
    ),
    title: Row(
      children: [
        AppIcon(_todayBlockIcon(block), size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(context.tr(_todayBlockLabel(block)))),
      ],
    ),
    trailing: _appSwitch(context, value: visible, onChanged: onVisible),
  );
}

String _todayBlockLabel(TodayBlock block) => switch (block) {
  TodayBlock.currentLesson => 'todayCurrentLesson',
  TodayBlock.freeDays => 'freeDays',
  TodayBlock.luckyNumber => 'luckyNumbers',
  TodayBlock.summary => 'todayBlockSummary',
  TodayBlock.news => 'todayNews',
  TodayBlock.grades => 'todayRecentGrades',
  TodayBlock.homework => 'homework',
  TodayBlock.events => 'todayExams',
  TodayBlock.messages => 'todayUnreadMessages',
  TodayBlock.toExcuse => 'todayToExcuse',
  TodayBlock.notices => 'todayNotices',
  TodayBlock.meetings => 'todayMeetings',
};

IconData _todayBlockIcon(TodayBlock block) => switch (block) {
  TodayBlock.currentLesson => Icons.schedule_rounded,
  TodayBlock.freeDays => Icons.beach_access_rounded,
  TodayBlock.luckyNumber => Icons.casino_outlined,
  TodayBlock.summary => Icons.dashboard_rounded,
  TodayBlock.news => Icons.new_releases_rounded,
  TodayBlock.grades => Icons.school_rounded,
  TodayBlock.homework => Icons.assignment_rounded,
  TodayBlock.events => Icons.event_note_rounded,
  TodayBlock.messages => Icons.mail_rounded,
  TodayBlock.toExcuse => Icons.edit_note_rounded,
  TodayBlock.notices => Icons.chat_bubble_rounded,
  TodayBlock.meetings => Icons.groups_rounded,
};
