String _two(int v) => v.toString().padLeft(2, '0');

String formatClock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

String formatStamp(DateTime t, {bool seconds = false}) =>
    '${t.year}-${_two(t.month)}-${_two(t.day)} ${formatClock(t)}'
    '${seconds ? ':${_two(t.second)}' : ''}';

String formatEpoch(int seconds) => formatStamp(
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal());
