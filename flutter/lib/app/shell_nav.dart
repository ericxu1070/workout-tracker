import '../platform/alarms.dart';
import '../ui/components.dart' show Tab;

/// Where the shell is: the tab shown, whether the Track menu is open, and
/// the tabs built so far, which keep their place while out of sight.
final class ShellNav {
  const ShellNav(
    this.tab, {
    this.track = false,
    this.opened = const {Tab.home},
  });

  final Tab tab;
  final bool track;
  final Set<Tab> opened;

  /// Whether Back stays in the app: it closes the Track menu, then goes
  /// to Home; on Home with the menu shut it leaves.
  bool get claimsBack => tab != Tab.home || track;

  ShellNav select(Tab t) => t == tab
      ? ShellNav(tab, opened: opened)
      : ShellNav(t, opened: {...opened, t});

  ShellNav toggleTrack() => ShellNav(tab, track: !track, opened: opened);

  ShellNav back() => track ? ShellNav(tab, opened: opened) : select(Tab.home);
}

/// The tab a notification's action lands on, or null when it opens its page
/// over the tab already shown.
Tab? noticeTab(NoticeAction action) => switch (action) {
  NoticeAction.logWeight ||
  NoticeAction.logFood ||
  NoticeAction.scanFood => Tab.home,
  NoticeAction.openPass => Tab.account,
  NoticeAction.logWater ||
  NoticeAction.stopCardio ||
  NoticeAction.openWorkout ||
  NoticeAction.startWorkout => null,
};
