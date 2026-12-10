@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/logging/console_log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Production log sink', () {
    test('every LoggingService call works with ConsoleLogSink installed', () {
      final logger = LoggingService.isolated(const ConsoleLogSink());
      expect(() => logger.logInfo('info'), returnsNormally);
      expect(() => logger.logWarning('warn', 'err'), returnsNormally);
      expect(
        () => logger.logNonFatal(
          StateError('x'),
          StackTrace.current,
          reason: 'nonfatal',
        ),
        returnsNormally,
      );
      expect(
        () => logger.logFatal(
          StateError('x'),
          StackTrace.current,
          reason: 'fatal',
        ),
        returnsNormally,
      );
    });

    test(
      'without a sink LoggingService throws (why main must install one)',
      () {
        final logger = LoggingService.isolated();
        expect(() => logger.logInfo('info'), throwsStateError);
      },
    );

    test('main() installs the production sink before storage opens', () {
      final source = File('lib/main.dart').readAsStringSync();
      final mainStart = source.indexOf('void main()');
      expect(mainStart, isNonNegative, reason: 'lib/main.dart has no main()');
      final install = source.indexOf(
        'LoggingService.installSink(const ConsoleLogSink())',
        mainStart,
      );
      final storage = source.indexOf(
        'openStorage(AppDatabaseService.instance)',
        mainStart,
      );
      expect(
        install,
        isNonNegative,
        reason:
            'main() must install ConsoleLogSink; without it every log call throws and '
            'start-up shows "Storage unavailable"',
      );
      expect(storage, isNonNegative);
      expect(
        install,
        lessThan(storage),
        reason: 'the sink must be installed before storage opens',
      );
    });
  });
}
