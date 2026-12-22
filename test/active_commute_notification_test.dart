import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transpotify/src/core/database/database.dart';
import 'package:transpotify/src/core/database/database_providers.dart';
import 'package:transpotify/src/core/database/transit/transit_status.dart';
import 'package:transpotify/src/core/notifications/active_commute_notification_service.dart';
import 'package:transpotify/src/features/transit/controllers/active_transit_controller.dart';

class FakeFlutterLocalNotificationsPlugin
    implements FlutterLocalNotificationsPlugin {
  bool initialized = false;
  InitializationSettings? settings;
  DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse;
  DidReceiveBackgroundNotificationResponseCallback?
      onDidReceiveBackgroundNotificationResponse;

  int? lastShownId;
  String? lastShownTitle;
  String? lastShownBody;
  NotificationDetails? lastShownDetails;
  String? lastShownPayload;

  int? lastCancelledId;
  bool wasCancelled = false;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    initialized = true;
    this.settings = settings;
    this.onDidReceiveNotificationResponse = onDidReceiveNotificationResponse;
    this.onDidReceiveBackgroundNotificationResponse =
        onDidReceiveBackgroundNotificationResponse;
    return true;
  }

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  }) async {
    lastShownId = id;
    lastShownTitle = title;
    lastShownBody = body;
    lastShownDetails = notificationDetails;
    lastShownPayload = payload;
    wasCancelled = false;
  }

  @override
  Future<void> cancel({
    required int id,
    String? tag,
  }) async {
    lastCancelledId = id;
    wasCancelled = true;
  }

  @override
  Future<void> cancelAll() async {
    wasCancelled = true;
  }

  @override
  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() async {
    return null;
  }

  @override
  T? resolvePlatformSpecificImplementation<
      T extends FlutterLocalNotificationsPlatform>() {
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;
  late FakeFlutterLocalNotificationsPlugin fakePlugin;
  late ActiveCommuteNotificationService service;

  setUp(() {
    db = AppDatabase(executor: NativeDatabase.memory());
    fakePlugin = FakeFlutterLocalNotificationsPlugin();
    service = ActiveCommuteNotificationService(
      plugin: fakePlugin,
      database: db,
    );
  });

  tearDown(() async {
    service.dispose();
    await db.close();
  });

  Future<int> createTestSchedule({
    String name = 'Morning Commute',
    List<({String name, String mode, int duration})> segments = const [
      (name: 'Walk to Station', mode: 'walk', duration: 10),
      (name: 'LRT Line 1', mode: 'train', duration: 25),
      (name: 'Bus 42', mode: 'bus', duration: 15),
    ],
  }) async {
    final scheduleId = await db.scheduleDao.createScheduleWithSegments(
      SchedulesCompanion.insert(
        name: name,
        targetStartTime: '07:00',
        targetArrivalTime: '07:50',
        daysOfWeek: [1, 2, 3, 4, 5],
      ),
      [
        for (var i = 0; i < segments.length; i++)
          ScheduleSegmentsCompanion.insert(
            scheduleId: 0,
            name: segments[i].name,
            transportMode: segments[i].mode,
            orderIndex: i,
            estimatedDurationMinutes: segments[i].duration,
          ),
      ],
    );
    return scheduleId;
  }

  group('ActiveCommuteNotificationService - Content formatting', () {
    test('buildNotificationData formats pending segment correctly', () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
        now: DateTime(2026, 12, 22, 7, 0),
      );

      final transit = await db.transitDao.getActiveLogWithSegments();
      expect(transit, isNotNull);

      final notifData = ActiveCommuteNotificationService.buildNotificationData(
        transit: transit!,
        scheduleName: 'Morning Commute',
      );

      expect(notifData.title, 'Morning Commute');
      expect(
        notifData.body,
        'Segment 1/3: Walk to Station • Waiting to board',
      );
      expect(notifData.actionId, ActiveCommuteNotificationService.actionBoard);
      expect(notifData.actionTitle, 'Board Walk');
    });

    test('buildNotificationData formats in-transit segment with timestamp',
        () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
        now: DateTime(2026, 12, 22, 7, 0),
      );

      var transit = (await db.transitDao.getActiveLogWithSegments())!;
      // Board first segment
      await db.transitDao.boardSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 5),
      );

      transit = (await db.transitDao.getActiveLogWithSegments())!;

      final notifData = ActiveCommuteNotificationService.buildNotificationData(
        transit: transit,
        scheduleName: 'Morning Commute',
      );

      expect(notifData.title, 'Morning Commute');
      expect(
        notifData.body,
        'Segment 1/3: Walk to Station • Boarded at 7:05 AM • In transit',
      );
      expect(notifData.actionId, ActiveCommuteNotificationService.actionAlight);
      expect(notifData.actionTitle, 'Alight Walk');
    });

    test('buildNotificationData advances to next segment on alight', () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
        now: DateTime(2026, 12, 22, 7, 0),
      );

      var transit = (await db.transitDao.getActiveLogWithSegments())!;
      await db.transitDao.boardSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 5),
      );
      await db.transitDao.alightSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 15),
      );

      transit = (await db.transitDao.getActiveLogWithSegments())!;

      final notifData = ActiveCommuteNotificationService.buildNotificationData(
        transit: transit,
        scheduleName: 'Morning Commute',
      );

      expect(notifData.title, 'Morning Commute');
      expect(
        notifData.body,
        'Segment 2/3: LRT Line 1 • Waiting to board',
      );
      expect(notifData.actionId, ActiveCommuteNotificationService.actionBoard);
      expect(notifData.actionTitle, 'Board Train');
    });

    test('buildNotificationData shows Finish Commute when all segments finished',
        () async {
      final scheduleId = await createTestSchedule(
        segments: [(name: 'Solo Bus', mode: 'bus', duration: 20)],
      );
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
        now: DateTime(2026, 12, 22, 7, 0),
      );

      var transit = (await db.transitDao.getActiveLogWithSegments())!;
      await db.transitDao.boardSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 5),
      );
      await db.transitDao.alightSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 25),
      );

      transit = (await db.transitDao.getActiveLogWithSegments())!;

      final notifData = ActiveCommuteNotificationService.buildNotificationData(
        transit: transit,
        scheduleName: 'Morning Commute',
      );

      expect(notifData.title, 'Morning Commute');
      expect(
        notifData.body,
        'All segments completed • Ready to finish commute',
      );
      expect(notifData.actionId, ActiveCommuteNotificationService.actionFinish);
      expect(notifData.actionTitle, 'Finish Commute');
    });

    test('fallback to Active Commute when schedule name is null or blank',
        () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
      );

      final transit = (await db.transitDao.getActiveLogWithSegments())!;

      final notifData = ActiveCommuteNotificationService.buildNotificationData(
        transit: transit,
        scheduleName: null,
      );
      expect(notifData.title, 'Active Commute');

      final notifDataEmpty =
          ActiveCommuteNotificationService.buildNotificationData(
        transit: transit,
        scheduleName: '   ',
      );
      expect(notifDataEmpty.title, 'Active Commute');
    });
  });

  group('ActiveCommuteNotificationService - Action execution', () {
    test('performAction boards pending segment', () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
      );

      await ActiveCommuteNotificationService.performAction(
        db,
        ActiveCommuteNotificationService.actionBoard,
        now: DateTime(2026, 12, 22, 7, 5),
      );

      final transit = (await db.transitDao.getActiveLogWithSegments())!;
      expect(transit.segments[0].status, SegmentLogStatus.inTransit);
      expect(transit.segments[0].boardedAt, DateTime(2026, 12, 22, 7, 5));
    });

    test('performAction alights in-transit segment and computes duration',
        () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
      );

      await ActiveCommuteNotificationService.performAction(
        db,
        ActiveCommuteNotificationService.actionBoard,
        now: DateTime(2026, 12, 22, 7, 5),
      );
      await ActiveCommuteNotificationService.performAction(
        db,
        ActiveCommuteNotificationService.actionAlight,
        now: DateTime(2026, 12, 22, 7, 20),
      );

      final transit = (await db.transitDao.getActiveLogWithSegments())!;
      expect(transit.segments[0].status, SegmentLogStatus.completed);
      expect(transit.segments[0].boardedAt, DateTime(2026, 12, 22, 7, 5));
      expect(transit.segments[0].alightedAt, DateTime(2026, 12, 22, 7, 20));
      expect(transit.segments[0].actualDurationMinutes, 15);
    });

    test('performAction finishes commute and marks log completed', () async {
      final scheduleId = await createTestSchedule(
        segments: [(name: 'Solo Bus', mode: 'bus', duration: 20)],
      );
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      final logId = await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
        now: DateTime(2026, 12, 22, 7, 0),
      );

      final transit = (await db.transitDao.getActiveLogWithSegments())!;
      await db.transitDao.boardSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 5),
      );
      await db.transitDao.alightSegment(
        transit.segments[0].id,
        now: DateTime(2026, 12, 22, 7, 25),
      );

      // Finish commute
      await ActiveCommuteNotificationService.performAction(
        db,
        ActiveCommuteNotificationService.actionFinish,
        now: DateTime(2026, 12, 22, 7, 45),
      );

      final active = await db.transitDao.getActiveLogWithSegments();
      expect(active, isNull);

      final completedLogs = await db.transitDao.getHistoricalLogs();
      expect(completedLogs.length, 1);
      expect(completedLogs.first.id, logId);
      expect(completedLogs.first.status, TransitLogStatus.completed);
      expect(completedLogs.first.totalDurationMinutes, 45);
    });

    test('handleBackgroundResponse executes action and syncs notification',
        () async {
      final scheduleId = await createTestSchedule();
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
      );

      final response = const NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: ActiveCommuteNotificationService.actionBoard,
      );

      await ActiveCommuteNotificationService.handleBackgroundResponse(
        response,
        database: db,
        plugin: fakePlugin,
      );

      expect(fakePlugin.lastShownId,
          ActiveCommuteNotificationService.notificationId);
      expect(fakePlugin.lastShownBody, contains('In transit'));
      final transit = (await db.transitDao.getActiveLogWithSegments())!;
      expect(transit.segments[0].status, SegmentLogStatus.inTransit);
    });
  });

  group('ActiveCommuteNotificationService - Notification Lifecycle & Sync', () {
    test('syncWithDatabase displays notification when commute is active',
        () async {
      final scheduleId = await createTestSchedule(name: 'Evening Ride');
      final schedule =
          await db.scheduleDao.getScheduleWithSegments(scheduleId);
      await db.transitDao.startCommute(
        scheduleId: scheduleId,
        segments: schedule!.segments,
      );

      await service.syncWithDatabase(db);

      expect(fakePlugin.lastShownId,
          ActiveCommuteNotificationService.notificationId);
      expect(fakePlugin.lastShownTitle, 'Evening Ride');
      expect(fakePlugin.lastShownBody, contains('Segment 1/3'));
      expect(fakePlugin.wasCancelled, isFalse);
    });

    test('syncWithDatabase cancels notification when no active commute',
        () async {
      await service.syncWithDatabase(db);
      expect(fakePlugin.lastCancelledId,
          ActiveCommuteNotificationService.notificationId);
      expect(fakePlugin.wasCancelled, isTrue);
    });

    test('foreground body tap triggers onNavigate callback', () async {
      String? navigatedRoute;
      await service.initialize(onNavigate: (route) {
        navigatedRoute = route;
      });

      fakePlugin.onDidReceiveNotificationResponse?.call(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: '/active',
        ),
      );

      expect(navigatedRoute, '/active');
    });

    test('requests permissions on plugin', () async {
      final result = await service.requestPermissions();
      expect(result, isTrue);
    });
  });

  group('Riverpod activeCommuteNotificationCoordinatorProvider integration',
      () {
    test('coordinator reflects start, board, alight, and complete in real time',
        () async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeCommuteNotificationServiceProvider.overrideWithValue(service),
        ],
      );

      // Listen to coordinator to keep provider alive
      final sub = container.listen(
        activeCommuteNotificationCoordinatorProvider,
        (_, _) {},
      );

      final scheduleId = await createTestSchedule(
        name: 'Metro Line',
        segments: [(name: 'Metro 1', mode: 'train', duration: 15)],
      );

      // 1. Start commute
      await container
          .read(activeTransitControllerProvider.notifier)
          .startCommute(scheduleId);

      // Pump stream
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlugin.lastShownTitle, 'Metro Line');
      expect(fakePlugin.lastShownBody, contains('Waiting to board'));

      final transit =
          container.read(activeTransitProvider).asData?.value;
      expect(transit, isNotNull);
      final segment1Id = transit!.segments[0].id;

      // 2. Board segment
      await container
          .read(activeTransitControllerProvider.notifier)
          .boardSegment(segment1Id);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlugin.lastShownBody, contains('In transit'));

      // 3. Alight segment
      await container
          .read(activeTransitControllerProvider.notifier)
          .alightSegment(segment1Id);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlugin.lastShownBody, contains('All segments completed'));

      // 4. Complete commute
      await container
          .read(activeTransitControllerProvider.notifier)
          .completeCommute(transit.log.id);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlugin.wasCancelled, isTrue);

      sub.close();
      container.dispose();
    });

    test('coordinator cancels notification when commute is cancelled',
        () async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeCommuteNotificationServiceProvider.overrideWithValue(service),
        ],
      );

      final sub = container.listen(
        activeCommuteNotificationCoordinatorProvider,
        (_, _) {},
      );

      final scheduleId = await createTestSchedule(name: 'City Loop');
      await container
          .read(activeTransitControllerProvider.notifier)
          .startCommute(scheduleId);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlugin.wasCancelled, isFalse);

      final transit =
          container.read(activeTransitProvider).asData?.value;
      expect(transit, isNotNull);

      await container
          .read(activeTransitControllerProvider.notifier)
          .cancelCommute(transit!.log.id);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(fakePlugin.wasCancelled, isTrue);

      sub.close();
      container.dispose();
    });

    test(
        'notifyDatabaseUpdated triggers stream update for activeTransitProvider',
        () async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeCommuteNotificationServiceProvider.overrideWithValue(service),
        ],
      );

      final sub = container.listen(
        activeCommuteNotificationCoordinatorProvider,
        (_, _) {},
      );

      final scheduleId = await createTestSchedule(
        name: 'Sync Test',
        segments: [(name: 'Segment A', mode: 'bus', duration: 10)],
      );

      await container
          .read(activeTransitControllerProvider.notifier)
          .startCommute(scheduleId);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      var transit = container.read(activeTransitProvider).asData?.value;
      expect(transit, isNotNull);
      expect(transit!.segments[0].status, SegmentLogStatus.pending);

      // Perform a direct update simulating external database write
      await db.transitDao.boardSegment(transit.segments[0].id);

      // Trigger notification service database update signal
      service.notifyDatabaseUpdated();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      transit = container.read(activeTransitProvider).asData?.value;
      expect(transit, isNotNull);
      expect(transit!.segments[0].status, SegmentLogStatus.inTransit);

      sub.close();
      container.dispose();
    });
  });
}
