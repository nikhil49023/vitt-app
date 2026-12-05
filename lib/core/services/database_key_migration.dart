/// Crash recoverable key migration. Secrets must only be written through the
/// secure store callbacks. A failed probe never destroys or replaces a database.
class DatabaseKeyMigration {
  static const primarySlot = 'vitt_db_aes_key';
  static const pendingSlot = 'vitt_db_pending_aes_key';
  static const legacyConstant = 'vitt_sovereign_local_aes256_secure_key_2026';

  static Future<String> resolve({
    required bool exists,
    required Future<String?> Function(String) readSecure,
    required Future<void> Function(String, String) writeSecure,
    required Future<void> Function(String) deleteSecure,
    required Future<String?> Function() readLegacy,
    required Future<void> Function() deleteLegacy,
    required String Function() generate,
    required Future<bool> Function(String) probe,
    required Future<void> Function(String, String) rekey,
  }) async {
    // Fail closed if Keystore is unavailable; never create another fallback.
    final primary = await readSecure(primarySlot);
    final pending = await readSecure(pendingSlot);
    if (!exists) {
      final key = primary ?? generate();
      await writeSecure(primarySlot, key);
      return key;
    }
    final legacy = await readLegacy();
    String? working;
    for (final key in {pending, primary, legacy, legacyConstant}) {
      if (key != null && key.isNotEmpty && await probe(key)) {
        working = key;
        break;
      }
    }
    if (working == null) {
      throw StateError(
        'Cannot unlock the existing ledger. No data was removed.',
      );
    }
    if (working == primary && working != legacy && working != legacyConstant) {
      await deleteLegacy();
      if (pending != null) await deleteSecure(pendingSlot);
      return working;
    }
    final target = working == pending ? working : (pending ?? generate());
    // Persist the recovery key before changing any encrypted pages.
    await writeSecure(pendingSlot, target);
    if (working != target) await rekey(working, target);
    if (!await probe(target)) {
      throw StateError('Ledger key verification failed.');
    }
    await writeSecure(primarySlot, target);
    await deleteLegacy();
    await deleteSecure(pendingSlot);
    return target;
  }
}
