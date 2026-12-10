/// No-op mobile stub for [WebBackGuard].
///
/// On Android/iOS, Flutter's native `PopScope` handles hardware/gesture back
/// presses directly.
class WebBackGuard {
  void attach(Future<bool> Function() onBackPressed) {}

  void ensureGuardEntry() {}

  void exitApp() {}

  void detach() {}
}
