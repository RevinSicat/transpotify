import 'dart:async';
import 'dart:isolate';
import 'dart:ui';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/utils/common_utilities.dart';
import '../database/database.dart';
import '../database/database_providers.dart';
import '../database/transit/dao/transit_dao.dart';
import '../database/transit/transit_status.dart';
import '../navigation/app_router.dart';

/// Top-level background entry point for notification action clicks.
/// Must be annotated with `@pragma('vm:entry-point')`.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) async {
  WidgetsFlutterBinding.ensureInitialized();
  await ActiveCommuteNotificationService.handleBackgroundResponse(
    notificationResponse
  );
}

/// Helper model representing notification content and action.
class CommuteNotificationData {
  const CommuteNotificationData({required this.title,
      required this.body,
      required this.actionId,
      required this.actionTitle,});

  final String title;
  final String body;
  final String? actionId;
  final String? actionTitle;
}

class ActiveCommuteNotificationService {
  ActiveCommuteNotificationService({FlutterLocalNotificationsPlugin? plugin,
      AppDatabase? database,})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin(), _db = database;

  static const int notificationId = 1001;
  static const String channelId = 'active_commute_channel';
  static const String channelName = 'Active Commute';
  static const String channelDescription = 'Ongoing commute tracking and transfer actions';

  static const String actionBoard = 'action_board';
  static const String actionAlight = 'action_alight';
  static const String actionFinish = 'action_finish';
  static const String payloadActive = '/active';

  static const String darwinCategory = 'ACTIVE_COMMUTE_CATEGORY';
  static const String isolatePortName = 'active_commute_notification_port';

  final FlutterLocalNotificationsPlugin _plugin;
  AppDatabase? _db;
  ReceivePort? _receivePort;
  final List<VoidCallback> _databaseUpdateListeners = [];

  FlutterLocalNotificationsPlugin get plugin => _plugin;
  AppDatabase? get database => _db;

  void setDatabase(AppDatabase db) {
    _db = db;
  }

  void addDatabaseUpdateListener(VoidCallback listener) {
    _databaseUpdateListeners.add(listener);
  }

  void removeDatabaseUpdateListener(VoidCallback listener) {
    _databaseUpdateListeners.remove(listener);
  }

  void notifyDatabaseUpdated() {
    if (_db != null) {
      _db!.notifyUpdates({
        TableUpdate.onTable(_db!.transitLogs),
        TableUpdate.onTable(_db!.transitSegmentLogs),
      });
    }
    for (final listener in List.of(_databaseUpdateListeners)) {
      listener();
    }
  }

  void dispose() {
    _receivePort?.close();
    _receivePort = null;
    try {
      IsolateNameServer.removePortNameMapping(isolatePortName);
    } catch (_) {}
    _databaseUpdateListeners.clear();
  }

  /// Initializes local notifications and sets up foreground & background callbacks.
  Future<void> initialize({void Function(String route)? onNavigate}) async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

    final darwinCategories = [
      DarwinNotificationCategory(
        darwinCategory,
        actions: [
          DarwinNotificationAction.plain(
            actionBoard,
            'Board',
            options: {
              DarwinNotificationActionOption.foreground
            }
          ),
          DarwinNotificationAction.plain(
            actionAlight,
            'Alight',
            options: {
              DarwinNotificationActionOption.foreground
            }
          ),
          DarwinNotificationAction.plain(
            actionFinish,
            'Finish Commute',
            options: {
              DarwinNotificationActionOption.foreground
            }
          )
        ]
      )
    ];

    final darwinSettings = DarwinInitializationSettings(requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        notificationCategories: darwinCategories
    );

    const linuxSettings = LinuxInitializationSettings(defaultActionName: 'Open');

    final initSettings = InitializationSettings(android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
        linux: linuxSettings
    );

    await _plugin.initialize(settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          _handleForegroundResponse(response, onNavigate: onNavigate);
        },
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground
    );

    // Register port for cross-isolate communication from background notification callbacks
    try {
      _receivePort?.close();
      _receivePort = ReceivePort();
      IsolateNameServer.removePortNameMapping(isolatePortName);
      IsolateNameServer.registerPortWithName(
        _receivePort!.sendPort,
        isolatePortName,
      );
      _receivePort!.listen((message) {
        notifyDatabaseUpdated();
      });
    } catch (e) {
      debugPrint('Could not register IsolateNameServer port: $e');
    }

    final androidImplementation = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation != null) {
      await androidImplementation.createNotificationChannel(
        const AndroidNotificationChannel(channelId,
            channelName,
            description: channelDescription,
            importance: Importance.high,
            playSound: false,
            enableVibration: false)
      );
    }

    // If app launched from notification tap:
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails != null
        && launchDetails.didNotificationLaunchApp
        && launchDetails.notificationResponse != null) {
      _handleForegroundResponse(
        launchDetails.notificationResponse!,
        onNavigate: onNavigate
      );
    }
  }

  /// Requests notification permission on Android 13+ and iOS.
  Future<bool> requestPermissions() async {
    bool granted = true;
    try {
      final androidImplementation = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidImplementation != null) {
        final androidGranted =
            await androidImplementation.requestNotificationsPermission();
        if (androidGranted != null) {
          granted = androidGranted;
        }
      }

      final iosImplementation = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (iosImplementation != null) {
        final iosGranted = await iosImplementation.requestPermissions(alert: true,
            badge: true,
            sound: true
        );
        if (iosGranted != null) {
          granted = iosGranted;
        }
      }
    } catch (e) {
      debugPrint('Error requesting notification permissions: $e');
    }
    return granted;
  }

  /// Formats the notification content based on the active commute state.
  static CommuteNotificationData buildNotificationData({required TransitLogWithSegments transit,
      String? scheduleName}) {
    final title = scheduleName != null && scheduleName.trim().isNotEmpty
        ? scheduleName.trim()
        : 'Active Commute';

    final pendingOrInTransit = transit.segments.where(
      (s) =>
          s.status == SegmentLogStatus.pending ||
          s.status == SegmentLogStatus.inTransit,
    );

    final current = pendingOrInTransit.isEmpty ? null : pendingOrInTransit.first;
    final totalSegments = transit.segments.length;

    String body;
    String? actionId;
    String? actionTitle;

    if (current != null) {
      final segmentNumber = current.orderIndex + 1;
      final modeLabel = labelMode(current.transportMode);

      if (current.status == SegmentLogStatus.pending) {
        body = 'Segment $segmentNumber/$totalSegments: ${current.segmentName} • Waiting to board';
        actionId = actionBoard;
        actionTitle = 'Board $modeLabel';
      } else {
        // in transit
        if (current.boardedAt != null) {
          final timeStr = CommonUtilities.formatMinutesFromMidnight(
            current.boardedAt!.hour * 60 + current.boardedAt!.minute,
          );
          body = 'Segment $segmentNumber/$totalSegments: ${current.segmentName} • Boarded at $timeStr • In transit';
        } else {
          body = 'Segment $segmentNumber/$totalSegments: ${current.segmentName} • In transit';
        }
        actionId = actionAlight;
        actionTitle = 'Alight $modeLabel';
      }
    } else {
      // All segments completed
      body = 'All segments completed • Ready to finish commute';
      actionId = actionFinish;
      actionTitle = 'Finish Commute';
    }

    return CommuteNotificationData(title: title,
        body: body,
        actionId: actionId,
        actionTitle: actionTitle);
  }

  /// Displays or updates the persistent active commute notification.
  Future<void> showOrUpdateNotification({required TransitLogWithSegments transit,
      String? scheduleName,}) async {
    final data = buildNotificationData(transit: transit,
      scheduleName: scheduleName);

    final actions = <AndroidNotificationAction>[];
    if (data.actionId != null && data.actionTitle != null) {
      actions.add(AndroidNotificationAction(
          data.actionId!,
          data.actionTitle!,
          showsUserInterface: false,
          cancelNotification: false,
          contextual: false
      ));
    }

    final androidDetails = AndroidNotificationDetails(channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        playSound: false,
        enableVibration: false,
        showWhen: true,
        when: transit.log.startedAt.millisecondsSinceEpoch,
        actions: actions);

    const darwinDetails = DarwinNotificationDetails(presentAlert: true,
        presentBadge: false,
        presentSound: false,
        interruptionLevel: InterruptionLevel.timeSensitive,
        categoryIdentifier: darwinCategory);

    final notificationDetails = NotificationDetails(android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails);

      await _plugin.show(id: notificationId,
        title: data.title,
        body: data.body,
        notificationDetails: notificationDetails,
        payload: payloadActive
    );
  }

  /// Cancels / dismisses the persistent commute notification.
  Future<void> cancelNotification() async {
    await _plugin.cancel(id: notificationId);
  }

  /// Synchronizes the notification state with the database.
  Future<void> syncWithDatabase(AppDatabase db) async {
    final active = await db.transitDao.getActiveLogWithSegments();
    if (active == null) {
      await cancelNotification();
      return;
    }

    String? scheduleName;
    if (active.log.scheduleId != null) {
      final schedule = await db.scheduleDao
          .getScheduleWithSegments(active.log.scheduleId!);
      scheduleName = schedule?.schedule.name;
    }
    await showOrUpdateNotification(
      transit: active,
      scheduleName: scheduleName,
    );
  }

  /// Handles foreground notification response (body tap or action button).
  Future<void> _handleForegroundResponse(NotificationResponse response, {void Function(String route)? onNavigate}) async {
    final actionId = response.actionId;
    if (actionId == null || actionId.isEmpty) {
      // Body tapped -> navigate to /active
      final route = response.payload ?? payloadActive;
      if (onNavigate != null) {
        onNavigate(route);
      } else {
        try {
          appRouter.go(route);
        } catch (_) {}
      }
      return;
    }

    // Action button pressed in foreground
    final db = _db ?? AppDatabase();
    try {
      await performAction(db, actionId);
      if (_db != null) {
        notifyDatabaseUpdated();
      } else {
        await syncWithDatabase(db);
      }
    } finally {
      if (_db == null) {
        await db.close();
      }
    }
  }

  /// Handles background notification response (action button).
  static Future<void> handleBackgroundResponse(NotificationResponse response, {
      AppDatabase? database,
      FlutterLocalNotificationsPlugin? plugin}) async {
    final actionId = response.actionId;
    if (actionId == null || actionId.isEmpty) {
      // Body tap handled by launch / foreground
      return;
    }

    final db = database ?? AppDatabase();
    final notifPlugin = plugin ?? FlutterLocalNotificationsPlugin();
    final service = ActiveCommuteNotificationService(
      plugin: notifPlugin,
      database: db,
    );

    try {
      await performAction(db, actionId);
      await service.syncWithDatabase(db);
      try {
        final sendPort =
            IsolateNameServer.lookupPortByName(isolatePortName);
        sendPort?.send('notification_action_performed');
      } catch (e) {
        debugPrint('Could not send notification update across isolates: $e');
      }
    } catch (e) {
      debugPrint('Error executing background notification action: $e');
    } finally {
      if (database == null) {
        await db.close();
      }
    }
  }

  /// Performs the database action corresponding to [actionId].
  static Future<void> performAction(AppDatabase db,
      String actionId, {
      DateTime? now}) async {
    final active = await db.transitDao.getActiveLogWithSegments();
    if (active == null) return;

    final pendingOrInTransit = active.segments.where(
      (s) =>
          s.status == SegmentLogStatus.pending ||
          s.status == SegmentLogStatus.inTransit,
    );

    final current =
        pendingOrInTransit.isEmpty ? null : pendingOrInTransit.first;

    if (actionId == actionBoard) {
      if (current != null && current.status == SegmentLogStatus.pending) {
        await db.transitDao.boardSegment(current.id, now: now);
      }
    } else if (actionId == actionAlight) {
      if (current != null && current.status == SegmentLogStatus.inTransit) {
        await db.transitDao.alightSegment(current.id, now: now);
      }
    } else if (actionId == actionFinish) {
      // Finish commute if all segments completed or when called
      await db.transitDao.completeCommute(active.log.id, now: now);
    }
  }

  static String labelMode(String mode) {
    final trimmed = mode.trim();
    if (trimmed.isEmpty) return 'Transit';
    return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
  }
}

/// Riverpod provider for ActiveCommuteNotificationService
final activeCommuteNotificationServiceProvider = Provider<ActiveCommuteNotificationService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final service = ActiveCommuteNotificationService(database: db);
  ref.onDispose(service.dispose);
  return service;
});
