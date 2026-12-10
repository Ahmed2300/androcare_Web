import 'dart:async';
import 'dart:js_interop';

// `package:web` is provided transitively by Flutter Web SDK.
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

/// Web/PWA browser Back-button guard using the History API (`pushState` + `popstate`).
///
/// Prevents Chrome Android / iOS Safari / installed PWA back gestures from
/// immediately exiting `androcare360.web.app` when the user is on a non-Home tab,
/// routing Back presses through `PatientMainScreen`'s tab-reset and exit-confirmation
/// flow instead.
class WebBackGuard {
  web.EventListener? _popStateListener;
  bool _isAttached = false;
  bool _isExiting = false;
  bool _hasGuardEntry = false;

  void attach(Future<bool> Function() onBackPressed) {
    if (_isAttached) return;
    _isAttached = true;
    _isExiting = false;
    _pushGuardEntry();

    _popStateListener = ((web.PopStateEvent _) {
      if (_isExiting) return;
      _hasGuardEntry = false;
      unawaited(
        onBackPressed().then((shouldExit) {
          if (!_isAttached) return;
          if (shouldExit) {
            exitApp();
          } else {
            _pushGuardEntry();
          }
        }),
      );
    }).toJS;

    web.window.addEventListener('popstate', _popStateListener);
  }

  /// Ensures a sentinel entry exists on top of browser history (safe to call on
  /// user tab taps so Chrome's back-button intervention always delivers popstate).
  void ensureGuardEntry() {
    if (!_isAttached || _isExiting || _hasGuardEntry) return;
    _pushGuardEntry();
  }

  void _pushGuardEntry() {
    try {
      web.window.history.pushState(
        'androcare-back-guard'.toJS,
        '',
        web.window.location.href,
      );
      _hasGuardEntry = true;
    } on Object catch (_) {
      // Ignore History API quota/sandbox errors gracefully.
    }
  }

  /// Allows the browser to navigate back out of the PWA after user confirmation.
  void exitApp() {
    if (_isExiting) return;
    _isExiting = true;
    try {
      web.window.history.back();
    } on Object catch (_) {}
  }

  void detach() {
    if (!_isAttached) return;
    _isAttached = false;
    if (_popStateListener != null) {
      web.window.removeEventListener('popstate', _popStateListener);
      _popStateListener = null;
    }
  }
}
