import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_widget_sync_service.dart';
import 'consent_service.dart';
import 'database_helper.dart';
import 'embedding_cache.dart';
import 'package:sqflite/sqflite.dart' as sqlite;
import 'local_ai_service.dart';
import 'notification_transaction_service.dart';
import 'turbovec_service.dart';

class LocalDataPrivacyService {
  Future<bool> export() async {
    final data = await DatabaseHelper().exportLocalData();
    final prefs = await SharedPreferences.getInstance();
    data['consent_history'] = prefs.getStringList('consent_history') ?? [];
    final saved = await FilePicker.platform.saveFile(
      dialogTitle: 'Save your VITT records',
      fileName: 'vitt-export-${DateTime.now().millisecondsSinceEpoch}.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
      ),
    );
    return saved != null;
  }

  Future<void> deleteFinancialData() async {
    final capture = NotificationTransactionService();
    await capture.revokeCaptureConsent();
    await capture.pauseAndClearForDeletion();
    await localAIService.unload();
    await DatabaseHelper().clearAllData();
    EmbeddingCache().dispose();
    final legacyCache = '${await sqlite.getDatabasesPath()}/embedding_cache.db';
    if (await sqlite.databaseExists(legacyCache)) {
      await sqlite.deleteDatabase(legacyCache);
    }
    await TurboVecService().clearPrivateCache();
    // This is app-private storage, never the source files chosen by a picker.
    final docs = await getApplicationDocumentsDirectory();
    if (await docs.exists()) {
      await for (final file in docs.list(followLinks: false)) {
        if (file is File &&
            (file.path.endsWith('.pdf') || file.path.endsWith('.json'))) {
          await file.delete();
        }
      }
    }
    final cache = await getTemporaryDirectory();
    if (await cache.exists()) {
      await for (final entry in cache.list(followLinks: false)) {
        await entry.delete(recursive: true);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith('cached_health_') ||
          key.startsWith('merchant_rules_') ||
          key.startsWith('user_') ||
          key.startsWith('profile_') ||
          key.startsWith('chat_') ||
          key.startsWith('pending_') ||
          key.startsWith('ai_') ||
          key.startsWith('family_')) {
        await prefs.remove(key);
      }
    }
    await ConsentService().record('local_data_deleted', true);
    await AppWidgetSyncService.syncWidgetData(userId: 'local_user');
  }
}
