import 'package:flutter/services.dart';

/// Home widgets deliberately contain no financial values in this release.
class AppWidgetSyncService {
  static const MethodChannel _channel = MethodChannel('com.vitt/app_widget');
  static Future<void> syncWidgetData({required String userId}) async {
    try {
      await _channel.invokeMethod('updateWidget', {
        'spentToday': '••••',
        'safeBudget': 'Open VITT',
      });
    } on PlatformException {
      /* Widget unavailable; ledger remains usable. */
    }
  }
}
