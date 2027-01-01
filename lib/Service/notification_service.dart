import 'dart:convert';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Something the phone says every day at a fixed time
typedef Reminder = ({int id, String title, String body, int hour, int minute});

/// Notification preference model for storing user notification settings
class NotificationPreference {
  final bool enableNotifications;
  final bool enableDailyJournal;
  final bool enableMoodCheck;
  final bool enableTasksDueToday;
  final int taskDueInDays;
  final bool enableTasksDueIn;
  final int journalHour;
  final int journalMinute;
  final int moodCheckHour;
  final int moodCheckMinute;
  final int tasksDueTodayHour;
  final int tasksDueTodayMinute;

  NotificationPreference({
    this.enableNotifications = true,
    this.enableDailyJournal = true,
    this.enableMoodCheck = true,
    this.enableTasksDueToday = true,
    this.taskDueInDays = 2,
    this.enableTasksDueIn = true,
    this.journalHour = 8,
    this.journalMinute = 0,
    this.moodCheckHour = 12,
    this.moodCheckMinute = 0,
    this.tasksDueTodayHour = 9,
    this.tasksDueTodayMinute = 0,
  });

  /// The reminders that are switched on. None when notifications are off.
  List<Reminder> get reminders => [
        if (enableNotifications && enableDailyJournal)
          (
            id: 1,
            title: 'Time to Journal',
            body: 'Reflect on your day and capture your thoughts',
            hour: journalHour,
            minute: journalMinute,
          ),
        if (enableNotifications && enableMoodCheck)
          (
            id: 2,
            title: 'Mood Check-in',
            body: 'How are you feeling right now?',
            hour: moodCheckHour,
            minute: moodCheckMinute,
          ),
        if (enableNotifications && enableTasksDueToday)
          (
            id: 3,
            title: 'Tasks Due Today',
            body: 'Check your tasks due today',
            hour: tasksDueTodayHour,
            minute: tasksDueTodayMinute,
          ),
        if (enableNotifications && enableTasksDueIn)
          (
            id: 4,
            title: 'Upcoming Tasks',
            body: 'Tasks due in $taskDueInDays days - start planning!',
            hour: 10,
            minute: 0,
          ),
      ];

  Map<String, dynamic> toJson() => {
        'enableNotifications': enableNotifications,
        'enableDailyJournal': enableDailyJournal,
        'enableMoodCheck': enableMoodCheck,
        'enableTasksDueToday': enableTasksDueToday,
        'taskDueInDays': taskDueInDays,
        'enableTasksDueIn': enableTasksDueIn,
        'journalHour': journalHour,
        'journalMinute': journalMinute,
        'moodCheckHour': moodCheckHour,
        'moodCheckMinute': moodCheckMinute,
        'tasksDueTodayHour': tasksDueTodayHour,
        'tasksDueTodayMinute': tasksDueTodayMinute,
      };

  factory NotificationPreference.fromJson(Map<String, dynamic> json) {
    return NotificationPreference(
      enableNotifications: json['enableNotifications'] ?? true,
      enableDailyJournal: json['enableDailyJournal'] ?? true,
      enableMoodCheck: json['enableMoodCheck'] ?? true,
      enableTasksDueToday: json['enableTasksDueToday'] ?? true,
      taskDueInDays: json['taskDueInDays'] ?? 2,
      enableTasksDueIn: json['enableTasksDueIn'] ?? true,
      journalHour: json['journalHour'] ?? 8,
      journalMinute: json['journalMinute'] ?? 0,
      moodCheckHour: json['moodCheckHour'] ?? 12,
      moodCheckMinute: json['moodCheckMinute'] ?? 0,
      tasksDueTodayHour: json['tasksDueTodayHour'] ?? 9,
      tasksDueTodayMinute: json['tasksDueTodayMinute'] ?? 0,
    );
  }

  NotificationPreference copyWith({
    bool? enableNotifications,
    bool? enableDailyJournal,
    bool? enableMoodCheck,
    bool? enableTasksDueToday,
    int? taskDueInDays,
    bool? enableTasksDueIn,
    int? journalHour,
    int? journalMinute,
    int? moodCheckHour,
    int? moodCheckMinute,
    int? tasksDueTodayHour,
    int? tasksDueTodayMinute,
  }) {
    return NotificationPreference(
      enableNotifications: enableNotifications ?? this.enableNotifications,
      enableDailyJournal: enableDailyJournal ?? this.enableDailyJournal,
      enableMoodCheck: enableMoodCheck ?? this.enableMoodCheck,
      enableTasksDueToday: enableTasksDueToday ?? this.enableTasksDueToday,
      taskDueInDays: taskDueInDays ?? this.taskDueInDays,
      enableTasksDueIn: enableTasksDueIn ?? this.enableTasksDueIn,
      journalHour: journalHour ?? this.journalHour,
      journalMinute: journalMinute ?? this.journalMinute,
      moodCheckHour: moodCheckHour ?? this.moodCheckHour,
      moodCheckMinute: moodCheckMinute ?? this.moodCheckMinute,
      tasksDueTodayHour: tasksDueTodayHour ?? this.tasksDueTodayHour,
      tasksDueTodayMinute: tasksDueTodayMinute ?? this.tasksDueTodayMinute,
    );
  }
}

/// Manages local notifications for the Adaptive Planner app
/// Handles scheduling of daily journal reminders, mood checks, and task notifications
class NotificationService extends ChangeNotifier {
  static const String _prefsKey = 'notification_preferences';

  late NotificationPreference _preferences;
  final AwesomeNotifications _awesomeNotifications = AwesomeNotifications();

  NotificationPreference get preferences => _preferences;

  NotificationService() {
    _preferences = NotificationPreference();
  }

  /// Initialize notification service and load preferences
  Future<void> initialize() async {
    try {
      // Request notification permissions
      await _awesomeNotifications.initialize(
        null,
        [
          NotificationChannel(
            channelGroupKey: 'basic_channel_group',
            channelKey: 'basic_channel',
            channelName: 'Basic notifications',
            channelDescription: 'Notification channel for basic reminders',
            defaultColor: const Color.fromARGB(255, 17, 173, 235),
            ledColor: const Color.fromARGB(255, 17, 173, 235),
          ),
        ],
        channelGroups: [
          NotificationChannelGroup(
            channelGroupKey: 'basic_channel_group',
            channelGroupName: 'Basic group',
          ),
        ],
      );

      // Request notification permissions
      await _awesomeNotifications.requestPermissionToSendNotifications();

      // Load saved preferences
      await _loadPreferences();
      notifyListeners(); // The app is already showing by now

      // Schedule notifications based on preferences
      await _scheduleNotifications();
    } catch (e) {
      debugPrint('Error initializing notifications: $e');
    }
  }

  /// Load notification preferences from shared preferences
  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_prefsKey);

      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          // Try to parse as JSON map
          _preferences = NotificationPreference.fromJson(jsonDecode(jsonStr));
        } catch (e) {
          debugPrint('Error parsing preferences JSON: $e');
          _preferences = NotificationPreference();
        }
      }
    } catch (e) {
      debugPrint('Error loading preferences: $e');
      _preferences = NotificationPreference();
    }
  }

  /// Save notification preferences to shared preferences
  Future<void> _savePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_preferences.toJson()));
    } catch (e) {
      debugPrint('Error saving preferences: $e');
    }
  }

  /// Update notification preferences and reschedule notifications
  Future<void> updatePreferences(NotificationPreference newPreferences) async {
    _preferences = newPreferences;
    await _savePreferences();
    await _cancelAllNotifications();
    await _scheduleNotifications();
    notifyListeners();
  }

  /// Schedule all active notifications based on preferences
  Future<void> _scheduleNotifications() async {
    for (final reminder in _preferences.reminders) {
      await _scheduleDaily(reminder);
    }
  }

  /// Shows [reminder] every day at its time.
  Future<void> _scheduleDaily(Reminder reminder) async {
    try {
      await _awesomeNotifications.createNotification(
        content: NotificationContent(
          id: reminder.id,
          channelKey: 'basic_channel',
          title: reminder.title,
          body: reminder.body,
          notificationLayout: NotificationLayout.Default,
          displayOnForeground: true,
          wakeUpScreen: reminder.id == 1,
        ),
        schedule: NotificationCalendar(
          // No date, so it comes back every day
          hour: reminder.hour,
          minute: reminder.minute,
          second: 0,
          allowWhileIdle: true,
          repeats: true,
        ),
      );
    } catch (e) {
      debugPrint('Error scheduling "${reminder.title}": $e');
    }
  }

  /// Cancel all scheduled notifications
  Future<void> _cancelAllNotifications() async {
    try {
      await _awesomeNotifications.cancelAll();
    } catch (e) {
      debugPrint('Error canceling notifications: $e');
    }
  }

  /// Send a test notification
  Future<void> sendTestNotification() async {
    try {
      await _awesomeNotifications.createNotification(
        content: NotificationContent(
          id: 999,
          channelKey: 'basic_channel',
          title: 'Test Notification',
          body: 'Your notification settings are working!',
          notificationLayout: NotificationLayout.Default,
          displayOnForeground: true,
        ),
      );
    } catch (e) {
      debugPrint('Error sending test notification: $e');
    }
  }
}
