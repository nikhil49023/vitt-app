import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/database_key_migration.dart';

void main() {
  late Map<String, String> secure;
  String? legacy;
  String? disk;
  bool failPrimary = false;
  int rekeys = 0;
  Future<String> resolve({bool exists = true, bool locked = false}) => DatabaseKeyMigration.resolve(
    exists: exists,
    readSecure: (slot) async { if (locked) throw StateError('Keystore locked'); return secure[slot]; },
    writeSecure: (slot, value) async {
      if (slot == DatabaseKeyMigration.primarySlot && failPrimary) throw StateError('process interrupted');
      secure[slot] = value;
    },
    deleteSecure: (slot) async { secure.remove(slot); },
    readLegacy: () async => legacy,
    deleteLegacy: () async { legacy = null; },
    generate: () => 'random-private-key',
    probe: (key) async => key == disk,
    rekey: (oldKey, newKey) async { expect(oldKey, disk); disk = newKey; rekeys++; },
  );
  setUp(() { secure = {}; legacy = null; disk = null; failPrimary = false; rekeys = 0; });
  test('new ledger creates a secure key only', () async {
    expect(await resolve(exists: false), 'random-private-key');
    expect(legacy, isNull);
    expect(rekeys, 0);
  });
  test('migrates plaintext preference and removes it after verification', () async {
    disk = legacy = 'old-key';
    expect(await resolve(), 'random-private-key');
    expect(disk, 'random-private-key');
    expect(legacy, isNull);
    expect(secure.keys, [DatabaseKeyMigration.primarySlot]);
  });
  test('migrates shared constant without discarding the ledger', () async {
    disk = DatabaseKeyMigration.legacyConstant;
    expect(await resolve(), 'random-private-key');
    expect(rekeys, 1);
  });
  test('recovers interruption after rekey before primary key save', () async {
    disk = legacy = 'old-key'; failPrimary = true;
    await expectLater(resolve(), throwsStateError);
    expect(legacy, 'old-key');
    expect(secure[DatabaseKeyMigration.pendingSlot], disk);
    failPrimary = false;
    expect(await resolve(), 'random-private-key');
    expect(rekeys, 1);
    expect(legacy, isNull);
  });
  test('unavailable secure storage never falls back or rekeys', () async {
    disk = legacy = 'old-key';
    await expectLater(resolve(locked: true), throwsStateError);
    expect(disk, 'old-key'); expect(rekeys, 0);
  });
  test('unknown key fails without overwriting data or generating a new key', () async {
    disk = 'lost-key';
    await expectLater(resolve(), throwsStateError);
    expect(disk, 'lost-key'); expect(secure, isEmpty);
  });
  test('existing primary key remains stable', () async {
    secure[DatabaseKeyMigration.primarySlot] = disk = 'secure-key';
    expect(await resolve(), 'secure-key'); expect(rekeys, 0);
  });
}
