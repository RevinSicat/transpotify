import 'package:flutter/material.dart';

import '../../core/database/schedule/dao/schedule_dao.dart';

/// Result of comparing a schedule's planned duration with what actually happened.
///
/// Sign convention: [varianceMinutes] = average − expected, so a NEGATIVE value
/// means trips are faster than planned and a POSITIVE value means slower.
class DurationVariance {
  const DurationVariance({
    required this.expectedMinutes,
    required this.averageMinutes,
    required this.sampleCount,
  });

  final int expectedMinutes;

  /// Null when there are no completed logs yet.
  final double? averageMinutes;
  final int sampleCount;

  bool get hasData => averageMinutes != null;

  double? get varianceMinutes =>
      averageMinutes == null ? null : averageMinutes! - expectedMinutes;

  String get summary => CommonUtilities.formatVarianceSummary(varianceMinutes);
}

abstract final class CommonUtilities {
  /// Data Functions
  static String formatTimeNumber(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    return '${hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  static String formatTimePeriod(TimeOfDay time) {
    return time.period == DayPeriod.am ? 'AM' : 'PM';
  }

  static int timeToMinutes(TimeOfDay time) => time.hour * 60 + time.minute;

  static TimeOfDay minutesToTime(int minutes) {
    return TimeOfDay(hour: (minutes ~/ 60) % 24, minute: minutes % 60);
  }

  static String formatMinutesFromMidnight(int minutesFromMidnight) {
    final hours = minutesFromMidnight ~/ 60;
    final minutes = minutesFromMidnight % 60;
    final period = hours >= 12 ? 'PM' : 'AM';
    final displayHour = hours % 12 == 0 ? 12 : hours % 12;
    return '$displayHour:${minutes.toString().padLeft(2, '0')} $period';
  }

  static int durationMinutes(TimeOfDay start, TimeOfDay arrival) {
    return timeToMinutes(arrival) - timeToMinutes(start);
  }

  static String formatDurationSummary(int duration) {
    if (duration < 0) return 'Arrival must be after start';
    final hours = duration ~/ 60;
    final mins = duration % 60;
    return '${hours}h ${mins.toString().padLeft(2, '0')}m ($duration mins)';
  }

  /// --- Variance / Analytics ---

  /// Parses a stored "HH:mm" string (24h) into minutes since midnight.
  /// Throws [FormatException] on malformed or out-of-range input.
  static int parseHHmmToMinutes(String value) {
    final parts = value.trim().split(':');
    final hour = parts.length == 2 ? int.tryParse(parts[0]) : null;
    final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw FormatException('Expected "HH:mm" (24h), got "$value"');
    }
    return hour * 60 + minute;
  }

  /// Expected Duration = targetArrivalTime - targetStartTime.
  /// An arrival earlier than the start is treated as crossing midnight.
  static int expectedDurationMinutes(String targetStartTime, String targetArrivalTime) {
    final start = parseHHmmToMinutes(targetStartTime);
    final arrival = parseHHmmToMinutes(targetArrivalTime);
    return arrival >= start ? arrival - start : arrival + 24 * 60 - start;
  }

  /// Average Duration = mean of historical actual durations (completed logs only,
  /// filtering is the caller's/DAO's job). Null when there is no history.
  static double? averageDurationMinutes(Iterable<int> actualDurations) {
    if (actualDurations.isEmpty) return null;
    return actualDurations.reduce((a, b) => a + b) / actualDurations.length;
  }

  /// Variance = Average Duration - Expected Duration. Null when there is no average.
  static double? varianceMinutes({required double? average, required int expected}) {
    return average == null ? null : average - expected;
  }

  /// One-stop helper: schedule target times + completed-log durations -> [DurationVariance].
  static DurationVariance computeVariance({
    required String targetStartTime,
    required String targetArrivalTime,
    required Iterable<int> completedDurations,
  }) {
    return DurationVariance(
      expectedMinutes: expectedDurationMinutes(targetStartTime, targetArrivalTime),
      averageMinutes: averageDurationMinutes(completedDurations),
      sampleCount: completedDurations.length,
    );
  }

  /// e.g. "15 mins less than expected time", "1h 05m more than expected time".
  static String formatVarianceSummary(double? variance) {
    if (variance == null) return 'No completed trips yet';
    final rounded = variance.round();
    if (rounded == 0) return 'Right on the expected time';
    final abs = rounded.abs();
    final amount = abs >= 60
        ? '${abs ~/ 60}h ${(abs % 60).toString().padLeft(2, '0')}m'
        : '$abs ${abs == 1 ? 'min' : 'mins'}';
    return '$amount ${rounded < 0 ? 'Earlier' : 'Late'}';
  }

  /// --- Dynamic Copy ---
  static String getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning!';
    if (hour < 17) return 'Good afternoon!';
    return 'Good evening!';
  }

  /// --- Schedule Sorting ---

  /// Computes the time (in minutes from [now]) until the next upcoming (or in-progress)
  /// occurrence of a schedule.
  ///
  /// Returns:
  /// - A negative value if the schedule is currently in progress.
  /// - `0` if the schedule starts right now.
  /// - A positive value representing minutes from [now] to the start of the next occurrence.
  /// - [double.infinity] if [daysOfWeek] is empty or time strings cannot be parsed.
  static double minutesUntilNextOccurrence({required String targetStartTime,
      required String targetArrivalTime,
      required List<int> daysOfWeek,
      required DateTime now}) {
    if (daysOfWeek.isEmpty) {
      return double.infinity;
    }

    int startMinutes;
    int arrivalMinutes;

    try {
      startMinutes = parseHHmmToMinutes(targetStartTime);
      arrivalMinutes = parseHHmmToMinutes(targetArrivalTime);
    } catch (_) {
      return double.infinity;
    }

    final nowTimeMinutes = now.hour * 60 + now.minute;
    final currentWeekday = now.weekday;

    // 1. Check if yesterday's overnight schedule is currently in progress
    final yesterdayWeekday = currentWeekday == 1 ? 7 : currentWeekday - 1;
    if (daysOfWeek.contains(yesterdayWeekday) && arrivalMinutes < startMinutes) {
      if (nowTimeMinutes <= arrivalMinutes) {
        // In progress from yesterday's start
        return -((1440 - startMinutes) + nowTimeMinutes).toDouble();
      }
    }

    // 2. Check today (offset 0)
    if (daysOfWeek.contains(currentWeekday)) {
      if (nowTimeMinutes <= startMinutes) {
        // Upcoming today
        return (startMinutes - nowTimeMinutes).toDouble();
      } else {
        // Start time has passed today. Check if it is currently in progress.
        final isInProgressToday = arrivalMinutes >= startMinutes ? (nowTimeMinutes <= arrivalMinutes)
            : true; // Overnight commute that started today
        if (isInProgressToday) {
          return (startMinutes - nowTimeMinutes).toDouble(); // Negative value
        }
      }
    }

    // 3. Find the next scheduled day from tomorrow (offset 1) to offset 7
    for (var offset = 1; offset <= 7; offset++) {
      final nextWeekday = ((currentWeekday - 1 + offset) % 7) + 1;
      if (daysOfWeek.contains(nextWeekday)) {
        return (offset * 1440 + (startMinutes - nowTimeMinutes)).toDouble();
      }
    }

    return double.infinity;
  }

  /// Sorts schedule cards chronologically based on [now]:
  /// 1. Pinned active commute (matching [activeCommuteScheduleId]) always appears first.
  /// 2. Active schedules (`isActive == true`) appear before inactive schedules.
  /// 3. Chronological distance relative to [now]:
  ///    - Today's in-progress schedules
  ///    - Today's upcoming schedules
  ///    - Later schedules in the week (wrapping around)
  /// 4. Inactive schedules (`isActive == false`) ordered chronologically after active ones.
  /// 5. Tie-breakers: earlier start time, then schedule ID.
  static List<ScheduleWithSegments> sortSchedules({required List<ScheduleWithSegments> schedules,
      required DateTime now,
      int? activeCommuteScheduleId}) {
    final copy = List<ScheduleWithSegments>.from(schedules);
    copy.sort((a, b) {
      // 1. Pinned active commute always comes first
      final aIsActiveCommute = activeCommuteScheduleId != null &&
          a.schedule.id == activeCommuteScheduleId;
      final bIsActiveCommute = activeCommuteScheduleId != null &&
          b.schedule.id == activeCommuteScheduleId;
      if (aIsActiveCommute != bIsActiveCommute) {
        return aIsActiveCommute ? -1 : 1;
      }

      // 2. Active schedules come before inactive schedules
      if (a.schedule.isActive != b.schedule.isActive) {
        return a.schedule.isActive ? -1 : 1;
      }

      // 3. Chronological distance to next occurrence
      final aTime = minutesUntilNextOccurrence(targetStartTime: a.schedule.targetStartTime,
          targetArrivalTime: a.schedule.targetArrivalTime,
          daysOfWeek: a.schedule.daysOfWeek,
          now: now
      );
      final bTime = minutesUntilNextOccurrence(targetStartTime: b.schedule.targetStartTime,
          targetArrivalTime: b.schedule.targetArrivalTime,
          daysOfWeek: b.schedule.daysOfWeek,
          now: now
      );

      if (aTime != bTime) {
        return aTime.compareTo(bTime);
      }

      // 4. Tie-breakers: targetStartTime, then id
      int aStart = 0;
      int bStart = 0;
      try {
        aStart = parseHHmmToMinutes(a.schedule.targetStartTime);
      } catch (_) {}
      try {
        bStart = parseHHmmToMinutes(b.schedule.targetStartTime);
      } catch (_) {}

      if (aStart != bStart) {
        return aStart.compareTo(bStart);
      }

      return a.schedule.id.compareTo(b.schedule.id);
    });
    return copy;
  }

  /// --- UI Feedback ---
  static void showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}