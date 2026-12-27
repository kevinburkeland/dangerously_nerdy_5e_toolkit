import '../../application/services/invite_url_port.dart';

/// Non-web fallback adapter: no browser URL fragment exists.
class BrowserInviteUrlAdapter implements InviteUrlPort {
  const BrowserInviteUrlAdapter();

  @override
  String currentFragment() => '';

  @override
  void replaceFragmentWithNothing() {}
}
