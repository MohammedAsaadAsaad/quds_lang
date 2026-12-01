/// Pure-Dart Background Job Scheduler, 5-field Cron Expression Matcher, and
/// Async Task Queue with Retries and Graceful Shutdown for Quds Web.
library;

import 'dart:async';

/// Parsed 5-field standard cron schedule:
/// `<minute> <hour> <day-of-month> <month> <day-of-week>`
/// Supports `*`, `*/n`, single values, ranges `a-b`, and comma lists `a,b,c`.
class QudsCronSchedule {
  QudsCronSchedule._({
    required this.expression,
    required this.minutes,
    required this.hours,
    required this.daysOfMonth,
    required this.months,
    required this.daysOfWeek,
  });

  final String expression;
  final Set<int> minutes;
  final Set<int> hours;
  final Set<int> daysOfMonth;
  final Set<int> months;
  final Set<int> daysOfWeek;

  factory QudsCronSchedule.parse(String expression) {
    final parts = expression.trim().split(RegExp(r'\s+'));
    if (parts.length != 5) {
      throw FormatException(
        'Cron expression "$expression" must contain exactly 5 fields: '
        'minute hour dayOfMonth month dayOfWeek.',
      );
    }
    return QudsCronSchedule._(
      expression: expression.trim(),
      minutes: _parseField(parts[0], 0, 59),
      hours: _parseField(parts[1], 0, 23),
      daysOfMonth: _parseField(parts[2], 1, 31),
      months: _parseField(parts[3], 1, 12),
      daysOfWeek: _parseField(parts[4], 0, 7, wrapSevenToZero: true),
    );
  }

  /// Checks whether [dt] matches this cron schedule.
  bool matches(DateTime dt) {
    final dow = dt.weekday % 7; // Sunday = 0, Monday = 1 .. Saturday = 6
    return minutes.contains(dt.minute) &&
        hours.contains(dt.hour) &&
        daysOfMonth.contains(dt.day) &&
        months.contains(dt.month) &&
        daysOfWeek.contains(dow);
  }

  static Set<int> _parseField(
    String field,
    int min,
    int max, {
    bool wrapSevenToZero = false,
  }) {
    final values = <int>{};
    for (final token in field.split(',')) {
      final t = token.trim();
      if (t.isEmpty) continue;
      final stepSplit = t.split('/');
      if (stepSplit.length > 2) {
        throw FormatException('Invalid cron step token "$t".');
      }
      final step = stepSplit.length == 2 ? int.parse(stepSplit[1]) : 1;
      if (step <= 0) throw FormatException('Cron step must be > 0 in "$t".');

      final rangePart = stepSplit[0];
      int start;
      int end;
      if (rangePart == '*') {
        start = min;
        end = max;
      } else if (rangePart.contains('-')) {
        final bounds = rangePart.split('-');
        if (bounds.length != 2) {
          throw FormatException('Invalid cron range "$rangePart".');
        }
        start = int.parse(bounds[0]);
        end = int.parse(bounds[1]);
      } else {
        start = int.parse(rangePart);
        end = stepSplit.length == 2 ? max : start;
      }

      if (start < min || end > max || start > end) {
        throw FormatException(
          'Cron value "$t" out of bounds [$min..$max].',
        );
      }
      for (var v = start; v <= end; v += step) {
        values.add(wrapSevenToZero && v == 7 ? 0 : v);
      }
    }
    if (values.isEmpty) {
      throw FormatException('Cron field "$field" produced no matching values.');
    }
    return values;
  }
}

typedef QudsBackgroundJobHandler = FutureOr<void> Function(
  Map<String, Object?> payload,
);

/// Queued background job status record.
class QudsQueuedJob {
  QudsQueuedJob({
    required this.id,
    required this.name,
    required this.payload,
    required this.maxRetries,
    required this.enqueuedAt,
  });

  final String id;
  final String name;
  final Map<String, Object?> payload;
  final int maxRetries;
  final DateTime enqueuedAt;
  int attempts = 0;
  String status = 'queued'; // queued | running | completed | failed
  String? lastError;
  DateTime? finishedAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'status': status,
        'attempts': attempts,
        'maxRetries': maxRetries,
        'enqueuedAtIso': enqueuedAt.toUtc().toIso8601String(),
        if (finishedAt != null)
          'finishedAtIso': finishedAt!.toUtc().toIso8601String(),
        if (lastError != null) 'lastError': lastError,
      };
}

class _ScheduledTask {
  _ScheduledTask({
    required this.name,
    required this.handler,
    this.interval,
    this.cron,
  });

  final String name;
  final FutureOr<void> Function() handler;
  final Duration? interval;
  final QudsCronSchedule? cron;
  Timer? timer;
  int runCount = 0;
  int failCount = 0;
  String? lastMinuteKey;
  bool running = false;
}

/// Manages recurring interval/cron jobs and an async in-process work queue
/// with automatic retries and graceful draining on shutdown.
class QudsJobScheduler {
  final Map<String, QudsBackgroundJobHandler> _handlers = {};
  final Map<String, _ScheduledTask> _scheduled = {};
  final List<QudsQueuedJob> _history = [];
  final Set<Future<void>> _inFlight = {};
  Timer? _cronTicker;
  bool _shuttingDown = false;
  int _seq = 0;

  int completedJobs = 0;
  int failedJobs = 0;

  void registerHandler(String name, QudsBackgroundJobHandler handler) {
    _handlers[name] = handler;
  }

  /// Schedules [handler] to run periodically every [interval].
  void scheduleEvery(
    String name,
    Duration interval,
    FutureOr<void> Function() handler,
  ) {
    cancelScheduled(name);
    final task = _ScheduledTask(
      name: name,
      interval: interval,
      handler: handler,
    );
    _scheduled[name] = task;
    if (!_shuttingDown) {
      task.timer = Timer.periodic(interval, (_) => _runScheduled(task));
    }
  }

  /// Schedules [handler] using a 5-field cron expression.
  void scheduleCron(
    String name,
    String cronExpression,
    FutureOr<void> Function() handler,
  ) {
    cancelScheduled(name);
    final schedule = QudsCronSchedule.parse(cronExpression);
    final task = _ScheduledTask(
      name: name,
      cron: schedule,
      handler: handler,
    );
    _scheduled[name] = task;
    _ensureCronTicker();
  }

  void cancelScheduled(String name) {
    final existing = _scheduled.remove(name);
    existing?.timer?.cancel();
  }

  /// Evaluates all cron tasks for [now] (also callable directly in tests).
  Future<int> tickCron(DateTime now) async {
    if (_shuttingDown) return 0;
    final key = '${now.year}-${now.month}-${now.day}-${now.hour}-${now.minute}';
    var triggered = 0;
    for (final task in _scheduled.values.toList()) {
      final cron = task.cron;
      if (cron == null) continue;
      if (task.lastMinuteKey == key) continue;
      if (cron.matches(now)) {
        task.lastMinuteKey = key;
        triggered++;
        await _runScheduled(task);
      }
    }
    return triggered;
  }

  /// Enqueues an asynchronous background job with optional delay and retries.
  QudsQueuedJob enqueue(
    String name, {
    Map<String, Object?> payload = const {},
    int maxRetries = 2,
    Duration delay = Duration.zero,
    QudsBackgroundJobHandler? inlineHandler,
  }) {
    if (_shuttingDown) {
      throw StateError('Job scheduler is shutting down.');
    }
    final handler = inlineHandler ?? _handlers[name];
    if (handler == null) {
      throw StateError('No background job handler registered for "$name".');
    }
    final job = QudsQueuedJob(
      id: 'job_${++_seq}',
      name: name,
      payload: Map<String, Object?>.from(payload),
      maxRetries: maxRetries.clamp(0, 20),
      enqueuedAt: DateTime.now().toUtc(),
    );
    _history.add(job);
    if (_history.length > 500) {
      _history.removeAt(0);
    }

    final fut = _executeJob(job, handler, delay);
    _inFlight.add(fut);
    fut.whenComplete(() => _inFlight.remove(fut));
    return job;
  }

  Future<void> _executeJob(
    QudsQueuedJob job,
    QudsBackgroundJobHandler handler,
    Duration initialDelay,
  ) async {
    if (initialDelay > Duration.zero) {
      await Future<void>.delayed(initialDelay);
    }
    while (job.attempts <= job.maxRetries) {
      job.attempts++;
      job.status = 'running';
      try {
        await handler(job.payload);
        job.status = 'completed';
        job.finishedAt = DateTime.now().toUtc();
        job.lastError = null;
        completedJobs++;
        return;
      } catch (e) {
        job.lastError = '$e';
        if (job.attempts > job.maxRetries) {
          job.status = 'failed';
          job.finishedAt = DateTime.now().toUtc();
          failedJobs++;
          return;
        }
        await Future<void>.delayed(
          Duration(milliseconds: 25 * job.attempts),
        );
      }
    }
  }

  Future<void> _runScheduled(_ScheduledTask task) async {
    if (_shuttingDown || task.running) return;
    task.running = true;
    final fut = () async {
      try {
        await task.handler();
        task.runCount++;
      } catch (_) {
        task.failCount++;
      } finally {
        task.running = false;
      }
    }();
    _inFlight.add(fut);
    await fut.whenComplete(() => _inFlight.remove(fut));
  }

  void _ensureCronTicker() {
    if (_cronTicker != null || _shuttingDown) return;
    _cronTicker = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(tickCron(DateTime.now())),
    );
  }

  /// Waits for all currently queued/running jobs to finish.
  Future<void> drain() async {
    while (_inFlight.isNotEmpty) {
      await Future.wait(_inFlight.toList());
    }
  }

  /// Cancels all recurring timers and drains in-flight jobs gracefully.
  Future<void> shutdown() async {
    _shuttingDown = true;
    _cronTicker?.cancel();
    _cronTicker = null;
    for (final t in _scheduled.values) {
      t.timer?.cancel();
    }
    _scheduled.clear();
    await drain();
  }

  Map<String, Object?> stats() => {
        'inFlight': _inFlight.length,
        'completedJobs': completedJobs,
        'failedJobs': failedJobs,
        'scheduledTasks': [
          for (final t in _scheduled.values)
            {
              'name': t.name,
              if (t.interval != null) 'intervalMs': t.interval!.inMilliseconds,
              if (t.cron != null) 'cron': t.cron!.expression,
              'runCount': t.runCount,
              'failCount': t.failCount,
            },
        ],
        'recentJobs': [
          for (final j in _history.reversed.take(20)) j.toJson(),
        ],
      };
}
