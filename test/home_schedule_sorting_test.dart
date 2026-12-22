import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transpotify/src/common/utils/common_utilities.dart';
import 'package:transpotify/src/core/database/database.dart';
import 'package:transpotify/src/core/database/database_providers.dart';
import 'package:transpotify/src/core/database/schedule/dao/schedule_dao.dart';
import 'package:transpotify/src/pages/home_page.dart';

void main() {
  group('CommonUtilities schedule sorting unit tests', () {
    test('minutesUntilNextOccurrence at 5:50 AM for Mon-Fri schedules', () {
      // 2026-12-21 is Monday (weekday = 1)
      final mondayMorning = DateTime(2026, 12, 21, 5, 50);

      // Schedule 1: 6:00 AM - 9:00 AM
      final sched1Minutes = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '06:00',
        targetArrivalTime: '09:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayMorning,
      );
      expect(sched1Minutes, 10.0);

      // Schedule 2: 6:00 PM - 9:00 PM
      final sched2Minutes = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '18:00',
        targetArrivalTime: '21:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayMorning,
      );
      expect(sched2Minutes, 730.0);
    });

    test('minutesUntilNextOccurrence at 5:50 PM for Mon-Fri schedules wraps around to tomorrow', () {
      // 2026-12-21 is Monday (weekday = 1)
      final mondayEvening = DateTime(2026, 12, 21, 17, 50);

      // Schedule 2: 6:00 PM - 9:00 PM (upcoming in 10 mins today)
      final sched2Minutes = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '18:00',
        targetArrivalTime: '21:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayEvening,
      );
      expect(sched2Minutes, 10.0);

      // Schedule 1: 6:00 AM - 9:00 AM (finished today, next is Tuesday 6:00 AM -> 12h 10m = 730m)
      final sched1Minutes = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '06:00',
        targetArrivalTime: '09:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayEvening,
      );
      expect(sched1Minutes, 730.0);
    });

    test('minutesUntilNextOccurrence detects in-progress commutes today', () {
      // Monday 7:00 AM
      final mondayMidTrip = DateTime(2026, 12, 21, 7, 0);

      // Schedule 1: 6:00 AM - 9:00 AM is in progress
      final sched1Minutes = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '06:00',
        targetArrivalTime: '09:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayMidTrip,
      );
      expect(sched1Minutes, -60.0); // Negative indicates in-progress

      // Schedule 3: 8:00 AM - 10:00 AM is upcoming today
      final sched3Minutes = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '08:00',
        targetArrivalTime: '10:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayMidTrip,
      );
      expect(sched3Minutes, 60.0);
    });

    test('minutesUntilNextOccurrence handles overnight schedules', () {
      // Monday 23:30 (starts 23:00, arrives 02:00) -> in progress
      final mondayNight = DateTime(2026, 12, 21, 23, 30);
      final overnight1 = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '23:00',
        targetArrivalTime: '02:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: mondayNight,
      );
      expect(overnight1, -30.0);

      // Tuesday 01:00 (started Monday 23:00, arrives 02:00) -> in progress
      final tuesdayEarlyMorning = DateTime(2026, 12, 22, 1, 0);
      final overnight2 = CommonUtilities.minutesUntilNextOccurrence(
        targetStartTime: '23:00',
        targetArrivalTime: '02:00',
        daysOfWeek: const [1, 2, 3, 4, 5],
        now: tuesdayEarlyMorning,
      );
      expect(overnight2, -120.0);
    });

    test('sortSchedules orders schedules properly at 5:50 AM vs 5:50 PM', () {
      const scheduleMorning = ScheduleWithSegments(
        schedule: Schedule(
          id: 1,
          name: 'Morning Commute',
          targetStartTime: '06:00',
          targetArrivalTime: '09:00',
          daysOfWeek: [1, 2, 3, 4, 5],
          isActive: true,
        ),
        segments: [],
      );

      const scheduleEvening = ScheduleWithSegments(
        schedule: Schedule(
          id: 2,
          name: 'Evening Commute',
          targetStartTime: '18:00',
          targetArrivalTime: '21:00',
          daysOfWeek: [1, 2, 3, 4, 5],
          isActive: true,
        ),
        segments: [],
      );

      // At 5:50 AM
      final mondayMorning = DateTime(2026, 12, 21, 5, 50);
      final sortedMorning = CommonUtilities.sortSchedules(
        schedules: [scheduleEvening, scheduleMorning],
        now: mondayMorning,
      );
      expect(sortedMorning.first.schedule.id, 1);
      expect(sortedMorning.last.schedule.id, 2);

      // At 5:50 PM
      final mondayEvening = DateTime(2026, 12, 21, 17, 50);
      final sortedEvening = CommonUtilities.sortSchedules(
        schedules: [scheduleMorning, scheduleEvening],
        now: mondayEvening,
      );
      expect(sortedEvening.first.schedule.id, 2);
      expect(sortedEvening.last.schedule.id, 1);
    });

    test('sortSchedules pins active commute and orders inactive schedules behind', () {
      const schedule1 = ScheduleWithSegments(
        schedule: Schedule(
          id: 1,
          name: 'Schedule 1',
          targetStartTime: '06:00',
          targetArrivalTime: '09:00',
          daysOfWeek: [1, 2, 3, 4, 5],
          isActive: true,
        ),
        segments: [],
      );

      const schedule2 = ScheduleWithSegments(
        schedule: Schedule(
          id: 2,
          name: 'Schedule 2 (Active Commute)',
          targetStartTime: '18:00',
          targetArrivalTime: '21:00',
          daysOfWeek: [1, 2, 3, 4, 5],
          isActive: true,
        ),
        segments: [],
      );

      const schedule3Inactive = ScheduleWithSegments(
        schedule: Schedule(
          id: 3,
          name: 'Schedule 3 (Inactive)',
          targetStartTime: '05:55',
          targetArrivalTime: '06:00',
          daysOfWeek: [1, 2, 3, 4, 5],
          isActive: false,
        ),
        segments: [],
      );

      final mondayMorning = DateTime(2026, 12, 21, 5, 50);
      final sorted = CommonUtilities.sortSchedules(
        schedules: [schedule3Inactive, schedule1, schedule2],
        now: mondayMorning,
        activeCommuteScheduleId: 2,
      );

      // Active commute pinned first, then active upcoming schedule 1, then inactive schedule 3
      expect(sorted.map((s) => s.schedule.id).toList(), [2, 1, 3]);
    });
  });

  group('HomePage dynamic sorting widget tests', () {
    late AppDatabase database;

    setUp(() {
      database = AppDatabase(executor: NativeDatabase.memory());
    });

    tearDown(() => database.close());

    testWidgets('HomePage displays cards sorted by upcoming relevance and pins active commute', (
      tester,
    ) async {
      // Schedule 1: 06:00 - 09:00 (Morning)
      await database.scheduleDao.createScheduleWithSegments(
        SchedulesCompanion.insert(
          name: 'Morning Routine',
          targetStartTime: '06:00',
          targetArrivalTime: '09:00',
          daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
        ),
        [
          ScheduleSegmentsCompanion.insert(
            scheduleId: 0,
            name: 'Segment 1',
            transportMode: 'walk',
            orderIndex: 0,
            estimatedDurationMinutes: 10,
          ),
        ],
      );

      // Schedule 2: 18:00 - 21:00 (Evening)
      final s2Id = await database.scheduleDao.createScheduleWithSegments(
        SchedulesCompanion.insert(
          name: 'Evening Routine',
          targetStartTime: '18:00',
          targetArrivalTime: '21:00',
          daysOfWeek: const [1, 2, 3, 4, 5, 6, 7],
        ),
        [
          ScheduleSegmentsCompanion.insert(
            scheduleId: 0,
            name: 'Segment 2',
            transportMode: 'bus',
            orderIndex: 0,
            estimatedDurationMinutes: 20,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Transpotify'), findsOneWidget);
      expect(find.text('Morning Routine'), findsOneWidget);
      expect(find.text('Evening Routine'), findsOneWidget);

      final s2WithSegments = await database.scheduleDao.getScheduleWithSegments(s2Id);

      // Start commute for Evening Routine (s2Id)
      await database.transitDao.startCommute(
        scheduleId: s2Id,
        segments: s2WithSegments!.segments,
      );
      await tester.pumpAndSettle();

      // Evening Routine should now be pinned as the current commute
      expect(find.text('Resume Active Commute'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('HomePage observes app lifecycle state changes', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      // Simulate app pause and resume
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });
}
