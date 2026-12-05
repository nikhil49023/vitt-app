import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

/// Sovereign Local Auth & Session Service
/// 100% on-device session management with zero cloud accounts or authentication servers.
class AuthService extends ChangeNotifier {
  bool _isAuthenticated = true;
  bool _isGuestMode = true;
  String _userId = 'sovereign_local_user';

  AuthService() {
    _initialize();
  }

  bool get isAuthenticated => _isAuthenticated;
  bool get isGuestMode => _isGuestMode;
  dynamic get currentUser => null;
  String get currentUserId => _userId;

  Future<void> _initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isGuestMode = prefs.getBool('is_guest_mode') ?? true;
      _userId = prefs.getString('sovereign_user_id') ?? 'sovereign_local_user';
      _isAuthenticated = true;
      notifyListeners();
    } catch (e) {
      debugPrint('[AuthService] Init error: $e');
    }
  }

  void enableGuestMode() async {
    _isGuestMode = true;
    _isAuthenticated = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_guest_mode', true);
  }

  Future<void> signOut() async {
    _isAuthenticated = false;
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    _isAuthenticated = false;
    notifyListeners();
  }
}
