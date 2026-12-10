import 'package:flutter/foundation.dart';

import '../../application/ports/log_sink.dart';

/// Production [LogSink] for the web app: writes to the browser console.
///
/// Every message has already been sanitized by [LoggingService]. Info lines
/// are printed only in debug builds; warnings, non-fatal and fatal errors are
/// printed in every build so a user can copy them from the browser console.
/// Nothing is sent anywhere.
class ConsoleLogSink implements LogSink {
  const ConsoleLogSink();

  @override
  void info(String sanitizedMessage) {
    if (kDebugMode) {
      debugPrint('[INFO] $sanitizedMessage');
    }
  }

  @override
  void warning(String sanitizedMessage, [Object? error]) {
    debugPrint(
      '[WARNING] $sanitizedMessage${error != null ? ' --> $error' : ''}',
    );
  }

  @override
  void nonFatal(
    Object? exception,
    StackTrace? stackTrace, {
    required String sanitizedReason,
  }) {
    debugPrint('[NON-FATAL] $sanitizedReason: $exception');
    if (kDebugMode && stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }

  @override
  void fatal(
    Object? exception,
    StackTrace stackTrace, {
    required String sanitizedReason,
  }) {
    debugPrint('[FATAL] $sanitizedReason: $exception');
    debugPrint(stackTrace.toString());
  }
}
