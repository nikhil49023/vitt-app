import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';


/// App Lock Service for Biometric (Fingerprint / Face) and Passcode Security.
/// Enforces security unlock by default on app launch and resume.
class AppLockService extends ChangeNotifier {
  static final AppLockService _instance = AppLockService._internal();
  factory AppLockService() => _instance;
  AppLockService._internal();

  final LocalAuthentication _localAuth = LocalAuthentication();

  bool _isLocked = false;
  bool _isBiometricEnabled = false;
  bool _isSupported = false;
  bool _isAuthenticating = false;
  String? _customPin;

  bool get isLocked => _isLocked;
  bool get isBiometricEnabled => _isBiometricEnabled;
  bool get isSupported => _isSupported;
  bool get isAuthenticating => _isAuthenticating;
  bool get hasCustomPin => _customPin != null && _customPin!.isNotEmpty;

  /// Initialize lock settings from SharedPreferences
  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isBiometricEnabled = prefs.getBool('privacy_biometric') ?? false;
      _customPin = await const FlutterSecureStorage().read(key: 'custom_app_pin');

      final canCheckBiometrics = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      _isSupported = canCheckBiometrics || isDeviceSupported;

      _isLocked = _isBiometricEnabled;
      notifyListeners();
      debugPrint('[AppLockService] Initialized: enabled=$_isBiometricEnabled, supported=$_isSupported, locked=$_isLocked');
    } catch (e) {
      debugPrint('[AppLockService] Error initializing app lock: $e');
    }
  }

  /// Trigger biometric or device credential (fingerprint, face, PIN, pattern, password) unlock
  Future<bool> authenticateBiometric({String reason = 'Unlock VITT Sovereign App'}) async {
    if (!_isBiometricEnabled) {
      _isLocked = false;
      notifyListeners();
      return true;
    }

    if (_isAuthenticating) return false;

    _isAuthenticating = true;
    notifyListeners();

    try {
      final authenticated = await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // Allows device PIN/pattern/password if fingerprint unavailable
          useErrorDialogs: true,
        ),
      );

      if (authenticated) {
        _isLocked = false;
        HapticFeedback.mediumImpact();
        debugPrint('[AppLockService] Biometric/password unlock successful');
      }
      return authenticated;
    } catch (e) {
      debugPrint('[AppLockService] Authentication exception: $e');
      return false;
    } finally {
      _isAuthenticating = false;
      notifyListeners();
    }
  }

  /// Verify entered 4-digit PIN for fallback unlock
  bool verifyPin(String enteredPin) {
    if (_customPin != null && _customPin!.isNotEmpty) {
      if (enteredPin == _customPin) {
        _isLocked = false;
        HapticFeedback.mediumImpact();
        notifyListeners();
        return true;
      }
      return false;
    }

    // No PIN configured — reject all PIN attempts (use biometric only)
    return false;
  }

  /// Set custom PIN in persistent storage
  Future<void> setCustomPin(String pin) async {
    await const FlutterSecureStorage().write(key: 'custom_app_pin', value: pin);
    _customPin = pin;
    notifyListeners();
  }

  /// Toggle biometric security
  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('privacy_biometric', enabled);
    _isBiometricEnabled = enabled;
    if (!enabled) {
      _isLocked = false;
    }
    notifyListeners();
  }

  /// Manually lock the app (e.g. on backgrounding or session timeout)
  void lock() {
    if (_isBiometricEnabled && !_isLocked) {
      _isLocked = true;
      notifyListeners();
      debugPrint('[AppLockService] App locked.');
    }
  }

  /// Manually unlock the app
  void unlock() {
    if (_isLocked) {
      _isLocked = false;
      notifyListeners();
      debugPrint('[AppLockService] App unlocked.');
    }
  }
}

/// Global singleton
final appLockService = AppLockService();
