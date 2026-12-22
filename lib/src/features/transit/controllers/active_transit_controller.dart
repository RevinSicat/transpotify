import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_providers.dart';
import '../../../core/database/transit/dao/transit_dao.dart';
import '../../../core/notifications/active_commute_notification_service.dart';

/// Read side: the active commute with its segments, or null when idle.
/// Re-emits automatically whenever the log or any segment changes.
final activeTransitProvider = StreamProvider<TransitLogWithSegments?>(
  (ref) => ref.watch(transitDaoProvider).watchActiveLogWithSegments(),
);

/// Coordinates the active commute stream with the persistent notification service.
final activeCommuteNotificationCoordinatorProvider = Provider<void>((ref) {
  final notifService = ref.watch(activeCommuteNotificationServiceProvider);
  final db = ref.watch(appDatabaseProvider);
  final scheduleDao = ref.watch(scheduleDaoProvider);

  notifService.setDatabase(db);

  AppLifecycleListener? lifecycleListener;
  try {
    lifecycleListener = AppLifecycleListener(
      onResume: () {
        notifService.notifyDatabaseUpdated();
      },
    );
    ref.onDispose(lifecycleListener.dispose);
  } catch (_) {}

  ref.listen<AsyncValue<TransitLogWithSegments?>>(
    activeTransitProvider,
    (previous, next) {
      next.whenData((transit) async {
        if (transit == null) {
          await notifService.cancelNotification();
        } else {
          String? scheduleName;
          if (transit.log.scheduleId != null) {
            final schedule = await scheduleDao
                .getScheduleWithSegments(transit.log.scheduleId!);
            scheduleName = schedule?.schedule.name;
          }
          await notifService.showOrUpdateNotification(
            transit: transit,
            scheduleName: scheduleName
          );
        }
      });
    },
    fireImmediately: true,
  );
});

/// Write side: state transitions. The provider's own state is the status of
/// the last action (loading / error / data) so the UI can disable buttons and
/// show failures, e.g. `ref.listen(activeTransitControllerProvider, ...)`.
final activeTransitControllerProvider =
    AsyncNotifierProvider<ActiveTransitController, void>(
      ActiveTransitController.new,
    );

class ActiveTransitController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Creates the active log + pending segment logs from a schedule's segments.
  Future<void> startCommute(int scheduleId) => _run(() async {
    final schedule = await ref
        .read(scheduleDaoProvider)
        .getScheduleWithSegments(scheduleId);
    if (schedule == null) {
      throw InvalidTransitionException('Schedule $scheduleId not found');
    }
    await ref
        .read(transitDaoProvider)
        .startCommute(scheduleId: scheduleId, segments: schedule.segments);
  });

  /// Stamps `boardedAt = now` and marks the segment in transit.
  Future<void> boardSegment(int segmentLogId) =>
      _run(() => ref.read(transitDaoProvider).boardSegment(segmentLogId));

  /// Stamps `alightedAt = now` and computes `actualDurationMinutes`.
  Future<void> alightSegment(int segmentLogId) =>
      _run(() => ref.read(transitDaoProvider).alightSegment(segmentLogId));

  /// Marks the commute completed (`endedAt` = completion time).
  Future<void> completeCommute(int transitLogId) => _run(
    () => ref.read(transitDaoProvider)
        .completeCommute(transitLogId)
  );

  /// Manually adjusts the commute startedAt timestamp.
  Future<void> updateCommuteStartedAt(int transitLogId, DateTime startedAt) => _run(
    () => ref.read(transitDaoProvider)
        .updateCommuteStartedAt(transitLogId, startedAt)
  );

  /// Undoes a premature board action on an in-transit segment, reverting to pending.
  Future<void> undoBoardSegment(int segmentLogId) => _run(
    () => ref.read(transitDaoProvider)
        .undoBoardSegment(segmentLogId)
  );

  /// Resets a segment back to pending, clearing its timestamps and actual duration.
  Future<void> resetSegment(int segmentLogId) => _run(
    () => ref.read(transitDaoProvider)
        .resetSegment(segmentLogId)
  );

  /// Resets all segments in the active commute back to pending while keeping the commute active.
  Future<void> resetCommute(int transitLogId) => _run(
    () => ref.read(transitDaoProvider)
        .resetCommute(transitLogId)
  );

  /// Manually adjusts boardedAt and/or alightedAt and recalculates actual duration.
  Future<void> updateSegmentTimestamps(
    int segmentLogId, {
    DateTime? boardedAt,
    DateTime? alightedAt
  }) => _run(
  () => ref.read(transitDaoProvider)
      .updateSegmentTimestamps(
        segmentLogId,
        boardedAt: boardedAt,
        alightedAt: alightedAt
      )
  );

  // Extras beyond the spec, needed so a missed tap can't trap the user:
  Future<void> skipSegment(int segmentLogId) =>
      _run(() => ref.read(transitDaoProvider).skipSegment(segmentLogId));

  Future<void> cancelCommute(int transitLogId) =>
      _run(() => ref.read(transitDaoProvider).cancelCommute(transitLogId));

  Future<void> _run(Future<void> Function() action) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(action);
    state = result;
    if (result.hasError) {
      Error.throwWithStackTrace(result.error!, result.stackTrace!);
    }
  }
}
