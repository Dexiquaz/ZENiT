import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/secure_storage_helper.dart';
import '../services/notification_service.dart';

enum ReminderTimeFormat { system, h12, h24 }

enum AppThemeMode {
  system,
  light,
  dark;

  ThemeMode get themeMode => switch (this) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  };
}

enum JournalAutoLock {
  immediate,
  oneMinute,
  fiveMinutes,
  fifteenMinutes;

  Duration get gracePeriod => switch (this) {
    JournalAutoLock.immediate => Duration.zero,
    JournalAutoLock.oneMinute => const Duration(minutes: 1),
    JournalAutoLock.fiveMinutes => const Duration(minutes: 5),
    JournalAutoLock.fifteenMinutes => const Duration(minutes: 15),
  };
}

class UserSettings {
  final String currency;
  final bool journalPromptEnabled;
  final int journalReminderHour;
  final int journalReminderMinute;
  final ReminderTimeFormat reminderTimeFormat;
  final int focusDurationMinutes;
  final int breakDurationMinutes;
  final bool silentFocusNotifications;
  final bool hasCompletedOnboarding;
  final AppThemeMode themeMode;
  final bool reducedMotion;
  final bool hapticsEnabled;
  final bool journalLockEnabled;
  final JournalAutoLock journalAutoLock;
  final bool journalHidePreviews;

  UserSettings({
    this.currency = r'$',
    this.journalPromptEnabled = true,
    this.journalReminderHour = 21,
    this.journalReminderMinute = 0,
    this.reminderTimeFormat = ReminderTimeFormat.system,
    this.focusDurationMinutes = 25,
    this.breakDurationMinutes = 5,
    this.silentFocusNotifications = true,
    this.hasCompletedOnboarding = false,
    this.themeMode = AppThemeMode.dark,
    this.reducedMotion = false,
    this.hapticsEnabled = true,
    this.journalLockEnabled = false,
    this.journalAutoLock = JournalAutoLock.immediate,
    this.journalHidePreviews = false,
  });

  TimeOfDay get journalReminderTime =>
      TimeOfDay(hour: journalReminderHour, minute: journalReminderMinute);

  UserSettings copyWith({
    String? currency,
    bool? journalPromptEnabled,
    int? journalReminderHour,
    int? journalReminderMinute,
    ReminderTimeFormat? reminderTimeFormat,
    int? focusDurationMinutes,
    int? breakDurationMinutes,
    bool? silentFocusNotifications,
    bool? hasCompletedOnboarding,
    AppThemeMode? themeMode,
    bool? reducedMotion,
    bool? hapticsEnabled,
    bool? journalLockEnabled,
    JournalAutoLock? journalAutoLock,
    bool? journalHidePreviews,
  }) {
    return UserSettings(
      currency: currency ?? this.currency,
      journalPromptEnabled: journalPromptEnabled ?? this.journalPromptEnabled,
      journalReminderHour: journalReminderHour ?? this.journalReminderHour,
      journalReminderMinute:
          journalReminderMinute ?? this.journalReminderMinute,
      reminderTimeFormat: reminderTimeFormat ?? this.reminderTimeFormat,
      focusDurationMinutes: focusDurationMinutes ?? this.focusDurationMinutes,
      breakDurationMinutes: breakDurationMinutes ?? this.breakDurationMinutes,
      silentFocusNotifications:
          silentFocusNotifications ?? this.silentFocusNotifications,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      themeMode: themeMode ?? this.themeMode,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      journalLockEnabled: journalLockEnabled ?? this.journalLockEnabled,
      journalAutoLock: journalAutoLock ?? this.journalAutoLock,
      journalHidePreviews: journalHidePreviews ?? this.journalHidePreviews,
    );
  }

  Map<String, dynamic> toBackupMap() {
    return {
      'currency': currency,
      'journalPromptEnabled': journalPromptEnabled,
      'journalReminderHour': journalReminderHour,
      'journalReminderMinute': journalReminderMinute,
      'reminderTimeFormat': reminderTimeFormat.name,
      'focusDurationMinutes': focusDurationMinutes,
      'breakDurationMinutes': breakDurationMinutes,
      'silentFocusNotifications': silentFocusNotifications,
      'hasCompletedOnboarding': hasCompletedOnboarding,
      'themeMode': themeMode.name,
      'reducedMotion': reducedMotion,
      'hapticsEnabled': hapticsEnabled,
      'journalLockEnabled': journalLockEnabled,
      'journalAutoLock': journalAutoLock.name,
      'journalHidePreviews': journalHidePreviews,
    };
  }

  factory UserSettings.fromBackupMap(
    Map<String, dynamic> map, {
    UserSettings? fallback,
  }) {
    final base = fallback ?? UserSettings();
    final formatRaw = map['reminderTimeFormat']?.toString();
    final reminderTimeFormat = map.containsKey('reminderTimeFormat')
        ? switch (formatRaw) {
            'h12' => ReminderTimeFormat.h12,
            'h24' => ReminderTimeFormat.h24,
            _ => ReminderTimeFormat.system,
          }
        : base.reminderTimeFormat;

    final themeRaw = map['themeMode']?.toString();
    final themeMode = map.containsKey('themeMode')
        ? switch (themeRaw) {
            'system' => AppThemeMode.system,
            'light' => AppThemeMode.light,
            'dark' => AppThemeMode.dark,
            _ => base.themeMode,
          }
        : base.themeMode;

    final autoLockRaw = map['journalAutoLock']?.toString();
    final journalAutoLock = map.containsKey('journalAutoLock')
        ? switch (autoLockRaw) {
            'oneMinute' => JournalAutoLock.oneMinute,
            'fiveMinutes' => JournalAutoLock.fiveMinutes,
            'fifteenMinutes' => JournalAutoLock.fifteenMinutes,
            'immediate' => JournalAutoLock.immediate,
            _ => base.journalAutoLock,
          }
        : base.journalAutoLock;

    final focus =
        (map['focusDurationMinutes'] as num?)?.toInt() ??
        base.focusDurationMinutes;
    final rest =
        (map['breakDurationMinutes'] as num?)?.toInt() ??
        base.breakDurationMinutes;

    return UserSettings(
      currency: (map['currency'] as String?) ?? base.currency,
      journalPromptEnabled:
          (map['journalPromptEnabled'] as bool?) ?? base.journalPromptEnabled,
      journalReminderHour:
          (map['journalReminderHour'] as num?)?.toInt() ??
          base.journalReminderHour,
      journalReminderMinute:
          (map['journalReminderMinute'] as num?)?.toInt() ??
          base.journalReminderMinute,
      reminderTimeFormat: reminderTimeFormat,
      focusDurationMinutes: focus.clamp(1, 60).toInt(),
      breakDurationMinutes: rest.clamp(1, 30).toInt(),
      silentFocusNotifications:
          (map['silentFocusNotifications'] as bool?) ??
          base.silentFocusNotifications,
      hasCompletedOnboarding:
          (map['hasCompletedOnboarding'] as bool?) ??
          base.hasCompletedOnboarding,
      themeMode: themeMode,
      reducedMotion: (map['reducedMotion'] as bool?) ?? base.reducedMotion,
      hapticsEnabled: (map['hapticsEnabled'] as bool?) ?? base.hapticsEnabled,
      journalLockEnabled:
          (map['journalLockEnabled'] as bool?) ?? base.journalLockEnabled,
      journalAutoLock: journalAutoLock,
      journalHidePreviews:
          (map['journalHidePreviews'] as bool?) ?? base.journalHidePreviews,
    );
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, UserSettings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends AsyncNotifier<UserSettings> {
  static const _currencyKey = 'setting_currency';
  static const _journalPromptEnabledKey = 'setting_journal_prompt_enabled';
  static const _journalReminderHourKey = 'setting_journal_reminder_hour';
  static const _journalReminderMinuteKey = 'setting_journal_reminder_minute';
  static const _reminderTimeFormatKey = 'setting_reminder_time_format';
  static const _focusDurationMinutesKey = 'setting_focus_duration_minutes';
  static const _breakDurationMinutesKey = 'setting_break_duration_minutes';
  static const _silentFocusNotificationsKey =
      'setting_silent_focus_notifications';
  static const _hasCompletedOnboardingKey = 'setting_has_completed_onboarding';
  static const _themeModeKey = 'setting_theme_mode';
  static const _reducedMotionKey = 'setting_reduced_motion';
  static const _hapticsEnabledKey = 'setting_haptics_enabled';
  static const _journalLockEnabledKey = 'setting_journal_lock_enabled';
  static const _journalAutoLockKey = 'setting_journal_auto_lock';
  static const _journalHidePreviewsKey = 'setting_journal_hide_previews';
  static const _lastExportedAtKey = 'meta_last_exported_at';

  final _notifications = NotificationService.instance;

  @override
  Future<UserSettings> build() async {
    final currency = await SecureStorageHelper.getString(_currencyKey) ?? r'$';
    final journalPromptEnabled =
        await SecureStorageHelper.getBool(_journalPromptEnabledKey) ?? true;
    final journalReminderHour =
        await SecureStorageHelper.getInt(_journalReminderHourKey) ?? 21;
    final journalReminderMinute =
        await SecureStorageHelper.getInt(_journalReminderMinuteKey) ?? 0;
    final reminderTimeFormat = _parseTimeFormat(
      await SecureStorageHelper.getString(_reminderTimeFormatKey),
    );
    final focusDurationMinutes =
        await SecureStorageHelper.getInt(_focusDurationMinutesKey) ?? 25;
    final breakDurationMinutes =
        await SecureStorageHelper.getInt(_breakDurationMinutesKey) ?? 5;
    final silentFocusNotifications =
        await SecureStorageHelper.getBool(_silentFocusNotificationsKey) ?? true;
    final hasCompletedOnboarding =
        await SecureStorageHelper.getBool(_hasCompletedOnboardingKey) ?? false;
    final themeMode = _parseThemeMode(
      await SecureStorageHelper.getString(_themeModeKey),
    );
    final reducedMotion =
        await SecureStorageHelper.getBool(_reducedMotionKey) ?? false;
    final hapticsEnabled =
        await SecureStorageHelper.getBool(_hapticsEnabledKey) ?? true;
    final journalLockEnabled =
        await SecureStorageHelper.getBool(_journalLockEnabledKey) ?? false;
    final journalAutoLock = _parseJournalAutoLock(
      await SecureStorageHelper.getString(_journalAutoLockKey),
    );
    final journalHidePreviews =
        await SecureStorageHelper.getBool(_journalHidePreviewsKey) ?? false;

    final settings = UserSettings(
      currency: currency,
      journalPromptEnabled: journalPromptEnabled,
      journalReminderHour: journalReminderHour,
      journalReminderMinute: journalReminderMinute,
      reminderTimeFormat: reminderTimeFormat,
      focusDurationMinutes: focusDurationMinutes,
      breakDurationMinutes: breakDurationMinutes,
      silentFocusNotifications: silentFocusNotifications,
      hasCompletedOnboarding: hasCompletedOnboarding,
      themeMode: themeMode,
      reducedMotion: reducedMotion,
      hapticsEnabled: hapticsEnabled,
      journalLockEnabled: journalLockEnabled,
      journalAutoLock: journalAutoLock,
      journalHidePreviews: journalHidePreviews,
    );
    await _syncJournalPrompt(settings);

    return settings;
  }

  Future<void> setCurrency(String c) async {
    await SecureStorageHelper.setString(_currencyKey, c);
    if (state.hasValue) {
      state = AsyncData(state.value!.copyWith(currency: c));
    }
  }

  Future<void> setJournalPromptEnabled(bool enabled) async {
    await SecureStorageHelper.setBool(_journalPromptEnabledKey, enabled);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(journalPromptEnabled: enabled);
    state = AsyncData(updated);
    await _syncJournalPrompt(updated);
  }

  Future<void> setJournalReminderTime(TimeOfDay time) async {
    await SecureStorageHelper.setInt(_journalReminderHourKey, time.hour);
    await SecureStorageHelper.setInt(_journalReminderMinuteKey, time.minute);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(
      journalReminderHour: time.hour,
      journalReminderMinute: time.minute,
    );
    state = AsyncData(updated);
    await _syncJournalPrompt(updated);
  }

  Future<void> setReminderTimeFormat(ReminderTimeFormat format) async {
    await SecureStorageHelper.setString(_reminderTimeFormatKey, format.name);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(reminderTimeFormat: format);
    state = AsyncData(updated);
  }

  Future<void> setFocusDuration(int minutes) async {
    final clamped = minutes.clamp(1, 60).toInt();
    await SecureStorageHelper.setInt(_focusDurationMinutesKey, clamped);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(focusDurationMinutes: clamped);
    state = AsyncData(updated);
  }

  Future<void> setBreakDuration(int minutes) async {
    final clamped = minutes.clamp(1, 30).toInt();
    await SecureStorageHelper.setInt(_breakDurationMinutesKey, clamped);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(breakDurationMinutes: clamped);
    state = AsyncData(updated);
  }

  Future<void> setSilentFocusNotifications(bool enabled) async {
    await SecureStorageHelper.setBool(_silentFocusNotificationsKey, enabled);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(silentFocusNotifications: enabled);
    state = AsyncData(updated);
  }

  Future<void> setHasCompletedOnboarding(bool completed) async {
    await SecureStorageHelper.setBool(_hasCompletedOnboardingKey, completed);

    final current = state.hasValue ? state.value! : UserSettings();
    final updated = current.copyWith(hasCompletedOnboarding: completed);
    state = AsyncData(updated);
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    await SecureStorageHelper.setString(_themeModeKey, mode.name);

    final current = state.hasValue ? state.value! : UserSettings();
    state = AsyncData(current.copyWith(themeMode: mode));
  }

  Future<void> setReducedMotion(bool enabled) async {
    await SecureStorageHelper.setBool(_reducedMotionKey, enabled);

    final current = state.hasValue ? state.value! : UserSettings();
    state = AsyncData(current.copyWith(reducedMotion: enabled));
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    await SecureStorageHelper.setBool(_hapticsEnabledKey, enabled);

    final current = state.hasValue ? state.value! : UserSettings();
    state = AsyncData(current.copyWith(hapticsEnabled: enabled));
  }

  Future<void> setJournalLockEnabled(bool enabled) async {
    await SecureStorageHelper.setBool(_journalLockEnabledKey, enabled);

    final current = state.hasValue ? state.value! : UserSettings();
    state = AsyncData(current.copyWith(journalLockEnabled: enabled));
  }

  Future<void> setJournalAutoLock(JournalAutoLock autoLock) async {
    await SecureStorageHelper.setString(_journalAutoLockKey, autoLock.name);

    final current = state.hasValue ? state.value! : UserSettings();
    state = AsyncData(current.copyWith(journalAutoLock: autoLock));
  }

  Future<void> setJournalHidePreviews(bool enabled) async {
    await SecureStorageHelper.setBool(_journalHidePreviewsKey, enabled);

    final current = state.hasValue ? state.value! : UserSettings();
    state = AsyncData(current.copyWith(journalHidePreviews: enabled));
  }

  Future<DateTime?> getLastExportedAt() async {
    final raw = await SecureStorageHelper.getString(_lastExportedAtKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setLastExportedAt(DateTime timestamp) async {
    await SecureStorageHelper.setString(
      _lastExportedAtKey,
      timestamp.toIso8601String(),
    );
  }

  Future<void> resyncJournalPrompt() async {
    final current = state.hasValue ? state.value! : await future;
    await _syncJournalPrompt(current);
  }

  Future<void> resetToDefaults() async {
    await SecureStorageHelper.remove(_currencyKey);
    await SecureStorageHelper.remove(_journalPromptEnabledKey);
    await SecureStorageHelper.remove(_journalReminderHourKey);
    await SecureStorageHelper.remove(_journalReminderMinuteKey);
    await SecureStorageHelper.remove(_reminderTimeFormatKey);
    await SecureStorageHelper.remove(_focusDurationMinutesKey);
    await SecureStorageHelper.remove(_breakDurationMinutesKey);
    await SecureStorageHelper.remove(_silentFocusNotificationsKey);
    await SecureStorageHelper.remove(_hasCompletedOnboardingKey);
    await SecureStorageHelper.remove(_themeModeKey);
    await SecureStorageHelper.remove(_reducedMotionKey);
    await SecureStorageHelper.remove(_hapticsEnabledKey);
    await SecureStorageHelper.remove(_journalLockEnabledKey);
    await SecureStorageHelper.remove(_journalAutoLockKey);
    await SecureStorageHelper.remove(_journalHidePreviewsKey);

    final defaults = UserSettings();
    state = AsyncData(defaults);
    await _syncJournalPrompt(defaults);
  }

  Future<Map<String, dynamic>> exportBackupMap() async {
    final current = state.hasValue ? state.value! : await future;
    return current.toBackupMap();
  }

  Future<void> applyBackupMap(Map<String, dynamic> map) async {
    // Preserve device-local preferences (notably journal privacy lock) when
    // restoring an older backup that omits those keys.
    final current = state.hasValue ? state.value! : await future;
    final restored = UserSettings.fromBackupMap(map, fallback: current);

    await SecureStorageHelper.setString(_currencyKey, restored.currency);
    await SecureStorageHelper.setBool(
      _journalPromptEnabledKey,
      restored.journalPromptEnabled,
    );
    await SecureStorageHelper.setInt(
      _journalReminderHourKey,
      restored.journalReminderHour,
    );
    await SecureStorageHelper.setInt(
      _journalReminderMinuteKey,
      restored.journalReminderMinute,
    );
    await SecureStorageHelper.setString(
      _reminderTimeFormatKey,
      restored.reminderTimeFormat.name,
    );
    await SecureStorageHelper.setInt(
      _focusDurationMinutesKey,
      restored.focusDurationMinutes,
    );
    await SecureStorageHelper.setInt(
      _breakDurationMinutesKey,
      restored.breakDurationMinutes,
    );
    await SecureStorageHelper.setBool(
      _silentFocusNotificationsKey,
      restored.silentFocusNotifications,
    );
    await SecureStorageHelper.setBool(
      _hasCompletedOnboardingKey,
      restored.hasCompletedOnboarding,
    );
    await SecureStorageHelper.setString(
      _themeModeKey,
      restored.themeMode.name,
    );
    await SecureStorageHelper.setBool(
      _reducedMotionKey,
      restored.reducedMotion,
    );
    await SecureStorageHelper.setBool(
      _hapticsEnabledKey,
      restored.hapticsEnabled,
    );
    await SecureStorageHelper.setBool(
      _journalLockEnabledKey,
      restored.journalLockEnabled,
    );
    await SecureStorageHelper.setString(
      _journalAutoLockKey,
      restored.journalAutoLock.name,
    );
    await SecureStorageHelper.setBool(
      _journalHidePreviewsKey,
      restored.journalHidePreviews,
    );

    state = AsyncData(restored);
    await _syncJournalPrompt(restored);
  }

  ReminderTimeFormat _parseTimeFormat(String? raw) {
    switch (raw) {
      case 'h12':
        return ReminderTimeFormat.h12;
      case 'h24':
        return ReminderTimeFormat.h24;
      default:
        return ReminderTimeFormat.system;
    }
  }

  AppThemeMode _parseThemeMode(String? raw) {
    switch (raw) {
      case 'system':
        return AppThemeMode.system;
      case 'light':
        return AppThemeMode.light;
      default:
        return AppThemeMode.dark;
    }
  }

  JournalAutoLock _parseJournalAutoLock(String? raw) {
    switch (raw) {
      case 'oneMinute':
        return JournalAutoLock.oneMinute;
      case 'fiveMinutes':
        return JournalAutoLock.fiveMinutes;
      case 'fifteenMinutes':
        return JournalAutoLock.fifteenMinutes;
      default:
        return JournalAutoLock.immediate;
    }
  }

  Future<void> _syncJournalPrompt(UserSettings settings) async {
    if (!settings.journalPromptEnabled) {
      await _notifications.cancelJournalDailyPrompt();
      return;
    }

    await _notifications.scheduleJournalDailyPrompt(
      reminderTime: settings.journalReminderTime,
    );
  }
}
