/// Abstract port for reading and clearing the current URL fragment at startup.
abstract interface class InviteUrlPort {
  /// Returns the current URL fragment (with or without leading `#`), or `''`.
  String currentFragment();

  /// Replaces the browser URL with the same path and query without any
  /// `#fragment` so the join secret leaves the address bar immediately.
  void replaceFragmentWithNothing();
}
