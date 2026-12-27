import 'package:web/web.dart' as web;

import '../../application/services/invite_url_port.dart';

/// Browser adapter for [InviteUrlPort] using `package:web`.
class BrowserInviteUrlAdapter implements InviteUrlPort {
  const BrowserInviteUrlAdapter();

  @override
  String currentFragment() => web.window.location.hash;

  @override
  void replaceFragmentWithNothing() {
    final location = web.window.location;
    final cleanUrl = '${location.pathname}${location.search}';
    web.window.history.replaceState(null, '', cleanUrl.isEmpty ? '/' : cleanUrl);
  }
}
