import 'package:flutter/widgets.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

/// A log in memory behind the screens' `apply`: every call appends, so a
/// second tap the screen let through shows up as a second line.
final class Recorder {
  Recorder(Stamp Function() now, [List<Event> seed = const []])
    : this.timed(now, [for (final e in seed) (now(), e)]);

  /// A log seeded with each event at its own time.
  Recorder.timed(this.now, List<(Stamp, Event)> seed) {
    for (final (at, e) in seed) {
      _entries.add(Entry(_entries.length + 1, at, e));
    }
    state = AppState.fold(_entries);
  }

  final Stamp Function() now;
  final _entries = <Entry>[];
  late AppState state;

  /// What each call wrote, one list per call.
  final calls = <List<Event>>[];

  /// Called after each write, to pump the new state into the screen.
  void Function()? onChange;

  /// When set, every call is dropped as a second tap in flight would be.
  var dropping = false;

  Future<List<Entry>> apply(List<Event> events, {Stamp? at}) async {
    if (dropping) return const [];
    calls.add(events);
    final written = [
      for (final e in events) Entry(_entries.length + 1, at ?? now(), e),
    ];
    _entries.addAll(written);
    state = AppState.fold(_entries);
    onChange?.call();
    return written;
  }

  /// The log lines written so far, after the seed.
  List<String> lines() => [
    for (final call in calls)
      for (final e in call) LogCodec.encode(Entry(0, now(), e)),
  ];
}

/// [events] as log lines, to compare with [Recorder.lines].
List<String> asLines(Iterable<Event> events, Stamp at) => [
  for (final e in events) LogCodec.encode(Entry(0, at, e)),
];

/// Rebuilds [build] with [recorder]'s state after each write.
class Live extends StatefulWidget {
  const Live(this.recorder, this.build, {super.key});

  final Recorder recorder;
  final Widget Function(AppState state) build;

  @override
  State<Live> createState() => _LiveState();
}

class _LiveState extends State<Live> {
  @override
  void initState() {
    super.initState();
    widget.recorder.onChange = () {
      if (mounted) setState(() {});
    };
  }

  @override
  Widget build(BuildContext context) => widget.build(widget.recorder.state);
}
