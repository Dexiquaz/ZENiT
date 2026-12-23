import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import '../../../core/providers/settings_provider.dart';

enum JournalAuthStatus {
  authenticated,
  canceled,
  unavailable,
  noCredentials,
  lockedOut,
  failed,
}

class JournalAuthOutcome {
  final JournalAuthStatus status;
  final String? message;

  const JournalAuthOutcome({required this.status, this.message});

  bool get isAuthenticated => status == JournalAuthStatus.authenticated;
}

abstract class JournalAuthClient {
  Future<bool> canAuthenticate();
  Future<JournalAuthOutcome> authenticate({required String reason});
}

class LocalAuthJournalClient implements JournalAuthClient {
  LocalAuthJournalClient([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> canAuthenticate() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } on LocalAuthException {
      return false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<JournalAuthOutcome> authenticate({required String reason}) async {
    try {
      final supported = await canAuthenticate();
      if (!supported) {
        return const JournalAuthOutcome(
          status: JournalAuthStatus.unavailable,
          message:
              'Biometrics or device lock screen credentials are unavailable on this device.',
        );
      }
      final authenticated = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      if (authenticated) {
        return const JournalAuthOutcome(
          status: JournalAuthStatus.authenticated,
        );
      }
      return const JournalAuthOutcome(
        status: JournalAuthStatus.canceled,
        message: 'Authentication canceled.',
      );
    } on LocalAuthException catch (error) {
      return switch (error.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout => const JournalAuthOutcome(
          status: JournalAuthStatus.canceled,
          message: 'Authentication canceled. Your journal stays locked.',
        ),
        LocalAuthExceptionCode.noCredentialsSet => const JournalAuthOutcome(
          status: JournalAuthStatus.noCredentials,
          message:
              'Set up a device PIN, pattern, passcode, or biometric lock in device settings first.',
        ),
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
        LocalAuthExceptionCode.uiUnavailable => const JournalAuthOutcome(
          status: JournalAuthStatus.unavailable,
          message: 'Authentication is currently unavailable on this device.',
        ),
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout => const JournalAuthOutcome(
          status: JournalAuthStatus.lockedOut,
          message:
              'Too many attempts. Unlock your device or try again shortly.',
        ),
        LocalAuthExceptionCode.authInProgress => const JournalAuthOutcome(
          status: JournalAuthStatus.failed,
          message: 'Authentication is already in progress.',
        ),
        _ => const JournalAuthOutcome(
          status: JournalAuthStatus.failed,
          message: 'Could not verify your identity. Your journal stays locked.',
        ),
      };
    } on MissingPluginException {
      return const JournalAuthOutcome(
        status: JournalAuthStatus.unavailable,
        message: 'Device authentication is not supported on this platform.',
      );
    } on PlatformException {
      return const JournalAuthOutcome(
        status: JournalAuthStatus.failed,
        message: 'Could not verify your identity. Your journal stays locked.',
      );
    }
  }
}

final journalAuthClientProvider = Provider<JournalAuthClient>(
  (_) => LocalAuthJournalClient(),
);

final journalClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

class JournalLockState {
  static const _unset = Object();

  final bool isUnlocked;
  final bool isAuthenticating;
  final DateTime? backgroundedAt;
  final String? lastError;

  const JournalLockState({
    this.isUnlocked = false,
    this.isAuthenticating = false,
    this.backgroundedAt,
    this.lastError,
  });

  JournalLockState copyWith({
    bool? isUnlocked,
    bool? isAuthenticating,
    Object? backgroundedAt = _unset,
    Object? lastError = _unset,
  }) => JournalLockState(
    isUnlocked: isUnlocked ?? this.isUnlocked,
    isAuthenticating: isAuthenticating ?? this.isAuthenticating,
    backgroundedAt: identical(backgroundedAt, _unset)
        ? this.backgroundedAt
        : backgroundedAt as DateTime?,
    lastError: identical(lastError, _unset)
        ? this.lastError
        : lastError as String?,
  );
}

final journalLockProvider =
    NotifierProvider<JournalLockNotifier, JournalLockState>(
      JournalLockNotifier.new,
    );

class JournalLockNotifier extends Notifier<JournalLockState> {
  @override
  JournalLockState build() {
    ref.listen<AsyncValue<UserSettings>>(settingsProvider, (previous, next) {
      final wasEnabled = previous?.value?.journalLockEnabled ?? false;
      final isEnabled = next.value?.journalLockEnabled ?? false;
      if (wasEnabled && !isEnabled) {
        state = const JournalLockState(isUnlocked: false);
      } else if (!wasEnabled && isEnabled) {
        state = const JournalLockState(isUnlocked: false);
      }
    });
    return const JournalLockState();
  }

  bool get isLockActive {
    final settings = ref.read(settingsProvider).value;
    return settings?.journalLockEnabled ?? false;
  }

  bool get isContentLocked {
    return isLockActive && !state.isUnlocked;
  }

  Future<JournalAuthOutcome> authenticate({
    String reason = 'Unlock your ZENiT journal',
  }) async {
    if (state.isAuthenticating) {
      return const JournalAuthOutcome(
        status: JournalAuthStatus.failed,
        message: 'Authentication is already in progress.',
      );
    }
    state = state.copyWith(isAuthenticating: true, lastError: null);
    final outcome = await ref
        .read(journalAuthClientProvider)
        .authenticate(reason: reason);
    if (!ref.mounted) return outcome;
    if (outcome.isAuthenticated) {
      state = const JournalLockState(isUnlocked: true);
    } else {
      state = state.copyWith(
        isUnlocked: false,
        isAuthenticating: false,
        lastError: outcome.message,
      );
    }
    return outcome;
  }

  void lockNow() {
    state = const JournalLockState(isUnlocked: false);
  }

  void onAppBackgrounded() {
    if (!isLockActive) return;
    final settings = ref.read(settingsProvider).value;
    final autoLock = settings?.journalAutoLock ?? JournalAutoLock.immediate;
    if (autoLock == JournalAutoLock.immediate) {
      state = const JournalLockState(isUnlocked: false);
    } else if (state.isUnlocked && state.backgroundedAt == null) {
      final now = ref.read(journalClockProvider)();
      state = state.copyWith(backgroundedAt: now);
    }
  }

  void onAppResumed() {
    if (!isLockActive) {
      if (state.backgroundedAt != null) {
        state = state.copyWith(backgroundedAt: null);
      }
      return;
    }
    final backgroundedAt = state.backgroundedAt;
    if (backgroundedAt == null) return;
    final settings = ref.read(settingsProvider).value;
    final grace =
        (settings?.journalAutoLock ?? JournalAutoLock.immediate).gracePeriod;
    final now = ref.read(journalClockProvider)();
    if (now.difference(backgroundedAt) >= grace) {
      state = const JournalLockState(isUnlocked: false);
    } else {
      state = state.copyWith(backgroundedAt: null);
    }
  }
}

