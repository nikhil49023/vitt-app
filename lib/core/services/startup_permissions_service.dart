import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Notification Permissions Service — Deferred & User-Initiated
///
/// Compliant with Google Play Store hygiene:
/// Zero permissions are requested on app startup.
/// Permissions are strictly deferred until explicit user interaction in Settings
/// or when configuring transaction notifications.
class StartupPermissionsService {
  static final StartupPermissionsService _instance =
      StartupPermissionsService._internal();
  factory StartupPermissionsService() => _instance;
  StartupPermissionsService._internal();

  /// Explicitly request notification permissions only upon user action
  Future<bool> requestNotificationPermissionOnUserAction(BuildContext? context) async {
    debugPrint('[Permissions] Requesting notification permissions on explicit user action...');
    
    // Request local notification permission
    final status = await Permission.notification.request();
    
    // Request Firebase push notification permissions if supported
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('[Permissions] Firebase Messaging permission error: $e');
    }

    return status.isGranted;
  }

  /// Backward-compatible wrapper for user-initiated permission requests
  Future<void> requestStartupPermissions(BuildContext context) async {
    await requestNotificationPermissionOnUserAction(context);
  }

  Future<bool> hasPermission(dynamic permission) async {
    return await Permission.notification.isGranted;
  }

  Future<bool> hasAllCriticalPermissions() async {
    return await Permission.notification.isGranted;
  }
}

/// Global instance
final startupPermissions = StartupPermissionsService();
