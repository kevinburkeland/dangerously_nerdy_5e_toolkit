import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/logging_service.dart';

typedef AsyncWriteTask = Future<void> Function();

/// Asynchronous debounced persistence coordinator.
///
/// Prevents main-isolate I/O thrashing during high-frequency UI events
/// (such as slider adjustments, rapid HP changes, or quick form typing)
/// by batching disk writes until an idle window expires.
class DebouncedStorageService {
  static const Duration defaultDebounceDuration = Duration(milliseconds: 350);

  static final DebouncedStorageService _instance =
      DebouncedStorageService._internal();
  factory DebouncedStorageService({LoggingService? logger}) {
    if (logger != null) {
      return DebouncedStorageService.custom(logger: logger);
    }
    return _instance;
  }
  DebouncedStorageService._internal() : _logger = LoggingService();
  DebouncedStorageService.custom({LoggingService? logger})
      : _logger = logger ?? LoggingService();

  final LoggingService _logger;
  final Map<String, Timer> _debounceTimers = {};
  final Map<String, AsyncWriteTask> _pendingTasks = {};

  /// Schedules an asynchronous write task with a debounce duration.
  /// Subsequent calls with the same [taskKey] within [duration] replace previous pending writes.
  void scheduleWrite(
    String taskKey,
    AsyncWriteTask task, {
    Duration duration = defaultDebounceDuration,
  }) {
    _pendingTasks[taskKey] = task;
    _debounceTimers[taskKey]?.cancel();

    _debounceTimers[taskKey] = Timer(duration, () async {
      await flushKey(taskKey);
    });
  }

  /// Immediately executes and flushes a specific pending write task to disk.
  Future<void> flushKey(String taskKey) async {
    _debounceTimers[taskKey]?.cancel();
    _debounceTimers.remove(taskKey);

    final task = _pendingTasks.remove(taskKey);
    if (task != null) {
      try {
        await task();
      } catch (e, stackTrace) {
        _logger.logNonFatal(
          e,
          stackTrace,
          reason: 'Failed to execute debounced write task: $taskKey',
        );
      }
    }
  }

  /// Cancels a specific pending write task without executing it.
  void cancelTask(String taskKey) {
    _debounceTimers[taskKey]?.cancel();
    _debounceTimers.remove(taskKey);
    _pendingTasks.remove(taskKey);
  }

  /// Immediately flushes all pending write tasks across the entire application.
  /// Cancels all active timers immediately, snapshots all tasks, and executes
  /// writes concurrently with individual error isolation.
  Future<void> flushAll() async {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();

    final tasksToFlush = Map<String, AsyncWriteTask>.from(_pendingTasks);
    _pendingTasks.clear();

    if (tasksToFlush.isEmpty) return;

    final futures = tasksToFlush.entries.map((entry) async {
      try {
        await entry.value();
      } catch (e, stackTrace) {
        _logger.logNonFatal(
          e,
          stackTrace,
          reason:
              'Failed to execute debounced write task during flushAll: ${entry.key}',
        );
      }
    });

    await Future.wait(futures);
  }

  /// Synchronously cancels all pending timers and immediately fires all pending write tasks.
  /// Designed for browser unload and application teardown events where the runtime may terminate abruptly.
  void flushAllSync() {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();

    final tasksToFlush = Map<String, AsyncWriteTask>.from(_pendingTasks);
    _pendingTasks.clear();

    if (tasksToFlush.isEmpty) return;

    for (final entry in tasksToFlush.entries) {
      try {
        unawaited(entry.value().catchError((Object e, StackTrace stackTrace) {
          _logger.logNonFatal(
            e,
            stackTrace,
            reason:
                'Failed to execute debounced write task during flushAllSync: ${entry.key}',
          );
        }));
      } catch (e, stackTrace) {
        _logger.logNonFatal(
          e,
          stackTrace,
          reason:
              'Synchronous failure initiating debounced task in flushAllSync: ${entry.key}',
        );
      }
    }
  }

  /// Cancels all pending tasks without writing (used for test teardown).
  @visibleForTesting
  void cancelAllForTesting() {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _pendingTasks.clear();
  }

  /// Returns true if there are pending debounced tasks.
  bool get hasPendingTasks => _pendingTasks.isNotEmpty;
}
