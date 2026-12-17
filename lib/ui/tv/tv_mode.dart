/// 10-foot (TV) mode: a scaled canvas, D-pad focus and remote-friendly keys.
///
/// TV mode does not replace any screen. It wraps the whole app in a canvas
/// laid out at a TV-sized logical resolution (720 logical lines tall — the
/// same baseline Android TV designs against) and scales that up to the real
/// screen. Everything grows together: text, icons, inputs and hit targets,
/// including widgets with hard-coded sizes that a theme-only text scale
/// would leave tiny. With TV mode off the child is returned untouched, so
/// phone and desktop layouts do not change.
///
/// Navigation stays on Flutter's focus system: arrow keys move the primary
/// focus through a [FocusTraversalGroup], Enter/Space activate the focused
/// widget (the framework's `ActivateIntent`), and Escape/browser-back pop the
/// current route. In TV mode focus highlights are always painted, because a
/// TV has no pointer to reveal them.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/settings/settings.dart';

/// Holds whether TV mode is on. The user's explicit choice (settings screen,
/// or the F10 shortcut) is persisted; without one, TV platforms and TV
/// browsers start in TV mode.
class TvModeController extends ChangeNotifier {
  TvModeController({required this.settings, required this.platformLooksLikeTv});

  final Settings settings;
  final bool platformLooksLikeTv;

  bool _resolved = false;
  bool _enabled = false;

  bool get enabled => _enabled;

  /// Decides the starting mode once, after settings have loaded.
  void resolve() {
    if (_resolved) return;
    _resolved = true;
    _enabled = settings.tvMode ?? platformLooksLikeTv;
    notifyListeners();
  }

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    settings.setTvMode(value);
    notifyListeners();
  }

  void toggle() => setEnabled(!_enabled);
}

/// Exposes the TV mode controller (and its current value) to every screen.
class TvScope extends InheritedNotifier<TvModeController> {
  const TvScope({
    super.key,
    required TvModeController controller,
    required super.child,
  }) : super(notifier: controller);

  static TvModeController? _maybeController(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvScope>()?.notifier;

  /// Whether the 10-foot UI is active. Registers a dependency, so widgets
  /// that branch on it rebuild when the mode is toggled.
  static bool enabledOf(BuildContext context) =>
      _maybeController(context)?.enabled ?? false;

  /// The controller, for widgets that toggle the mode (settings switch).
  static TvModeController? controllerOf(BuildContext context) =>
      _maybeController(context);
}

/// Wraps the app: applies the TV canvas when enabled and binds the remote
/// keys that Flutter does not handle by itself.
class TvModeShell extends StatefulWidget {
  final TvModeController controller;

  /// The app's navigator, used by the back key to pop like the system back
  /// button would.
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  const TvModeShell({
    super.key,
    required this.controller,
    required this.navigatorKey,
    required this.child,
  });

  @override
  State<TvModeShell> createState() => _TvModeShellState();
}

class _TvModeShellState extends State<TvModeShell> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_applyHighlightStrategy);
    _applyHighlightStrategy();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_applyHighlightStrategy);
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
    super.dispose();
  }

  /// On a TV the focus ring must always be visible: there is no mouse whose
  /// movement could reveal it, and a remote user would otherwise lose track
  /// of where they are.
  void _applyHighlightStrategy() {
    FocusManager.instance.highlightStrategy = widget.controller.enabled
        ? FocusHighlightStrategy.alwaysTraditional
        : FocusHighlightStrategy.automatic;
  }

  void _back() {
    final navigator = widget.navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) navigator.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return TvScope(
      controller: widget.controller,
      child: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final tv = widget.controller.enabled;
          Widget content = CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.f10):
                  widget.controller.toggle,
              const SingleActivator(LogicalKeyboardKey.escape): _back,
              const SingleActivator(LogicalKeyboardKey.browserBack): _back,
            },
            child: widget.child,
          );
          if (tv) {
            // On the web platform Flutter maps the arrow keys to scrolling,
            // not to focus traversal (fine for a desktop browser, fatal for a
            // TV remote). TV mode restores D-pad traversal on every platform;
            // on Android TV this repeats the default mapping harmlessly.
            content = Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.arrowUp):
                    DirectionalFocusIntent(TraversalDirection.up),
                SingleActivator(LogicalKeyboardKey.arrowDown):
                    DirectionalFocusIntent(TraversalDirection.down),
                SingleActivator(LogicalKeyboardKey.arrowLeft):
                    DirectionalFocusIntent(TraversalDirection.left),
                SingleActivator(LogicalKeyboardKey.arrowRight):
                    DirectionalFocusIntent(TraversalDirection.right),
              },
              child: content,
            );
            content = _TvCanvas(child: content);
          }
          return content;
        },
      ),
    );
  }
}

/// Lays the app out at a 720-line logical height and scales it up to fill the
/// screen, keeping TV-safe margins (5% of the logical canvas, the classic
/// action-safe area for overscan).
class _TvCanvas extends StatelessWidget {
  final Widget child;

  const _TvCanvas({required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final scale = (size.shortestSide / 720).clamp(1.0, 3.0);
        final logical = Size(size.width / scale, size.height / scale);
        return MediaQuery(
          data: media.copyWith(
            size: logical,
            navigationMode: NavigationMode.directional,
          ),
          child: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Transform.scale(
                scale: scale,
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(
                  width: logical.width,
                  height: logical.height,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: logical.width * 0.05,
                      vertical: logical.height * 0.05,
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
