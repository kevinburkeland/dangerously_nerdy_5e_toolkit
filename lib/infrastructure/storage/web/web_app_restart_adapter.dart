import 'package:web/web.dart' as web;

import '../../../application/ports/app_restart_port.dart';

/// Web implementation of [AppRestartPort] that reloads the browser page.
class AppRestartAdapter implements AppRestartPort {
  const AppRestartAdapter();

  @override
  void restart() {
    web.window.location.reload();
  }
}
