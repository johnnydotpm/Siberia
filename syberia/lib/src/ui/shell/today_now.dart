part of '../app_shell.dart';

/// The lesson now, or the next, from the lessons as the timetable shows
/// them: what every design's card for it tells.
TodayNow<_LessonBlock> _todayNow(AppController controller, DateTime now) =>
    TodayNow.of(
      _lessonBlocks(
        controller.snapshot.lessons.where((lesson) => !lesson.cancelled),
      ),
      now,
      lessonOf: (block) => block.lesson,
    );

/// Rebuilds [builder] at the start of every minute, which is as often as
/// lesson times and countdowns change.
class _MinuteClock extends StatefulWidget {
  const _MinuteClock({required this.builder});
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_MinuteClock> createState() => _MinuteClockState();
}

class _MinuteClockState extends State<_MinuteClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _timer = Timer(nextMinute.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}
