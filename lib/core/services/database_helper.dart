import 'database_key_migration.dart';
import 'scheduled_payment_dates.dart';
import 'database_connection_policy.dart';
import 'performance_monitor.dart';
import 'dart:math' as math;
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'transaction_categorizer.dart';
import '../constants/categories.dart';
import 'turbovec_service.dart';

/// Budget alert event emitted after a transaction is inserted
final budgetAlertController =
    StreamController<Map<String, dynamic>>.broadcast();

/// Database Helper for local SQLite management with AES-256 SQLCipher encryption
/// Handles offline data storage for Transactions, Budgets, and Goals
class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal() : _indexWrites = true;

  @visibleForTesting
  DatabaseHelper.forTesting(Database database)
    : _database = database,
      _indexWrites = false;

  final bool _indexWrites;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  void _committed(Iterable<int> ids) {
    _changes.add(null);
    if (!_indexWrites) return;
    for (final id in ids.where((id) => id > 0)) {
      unawaited(_refreshSearch(id));
    }
  }

  Future<void> _refreshSearch(int id) async {
    try {
      final row = await getTransactionById(id);
      if (row == null) return;
      if (row['type'] == 'expense') {
        final alert = await checkBudgetThreshold(
          row['category'] as String,
          (row['amount'] as num).toDouble(),
        );
        if (alert != null && alert['shouldNotify'] == true) {
          _lastBudgetAlert = alert;
          budgetAlertController.add(alert);
        }
      }
      await TurboVecService().indexTransaction(row);
    } catch (_) {
      debugPrint('[DatabaseHelper] Search refresh deferred');
    }
  }

  Database? _database;
  Future<Database>? _opening;
  Future<void>? _checkpointing;
  DateTime? _lastCheckpoint;
  int _maintenanceRequests = 0;
  Future<void> _maintenanceTail = Future.value();

  Future<void> _maintain(Future<void> Function() work) {
    _maintenanceRequests++;
    final task = _maintenanceTail.then((_) async {
      try {
        try {
          await _checkpointing;
        } catch (_) {
          /* Optional maintenance. */
        }
        await work();
      } finally {
        _maintenanceRequests--;
      }
    });
    // A failed operation must not poison subsequent maintenance attempts.
    _maintenanceTail = task.catchError((Object _) {});
    return task;
  }

  /// Never opens the database. SQLite serializes this with operations on its
  /// connection; destructive maintenance and close wait for an in-flight pass.
  Future<void> checkpointIfOpen() async {
    final db = _database;
    if (db == null ||
        !db.isOpen ||
        _opening != null ||
        _maintenanceRequests > 0 ||
        _checkpointing != null) {
      return;
    }
    if (_lastCheckpoint != null &&
        DateTime.now().difference(_lastCheckpoint!) <
            const Duration(minutes: 1)) {
      return;
    }
    final monitor = PerformanceMonitor();
    final task = monitor.measure(
      'wal_checkpoint_ms',
      monitor.newRequestId(),
      () async {
        await db.rawQuery('PRAGMA wal_checkpoint(PASSIVE)');
      },
    );
    _checkpointing = task;
    try {
      await task;
      _lastCheckpoint = DateTime.now();
    } finally {
      _checkpointing = null;
    }
  }

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  Future<Database> get database async {
    if (_database != null) return _database!;
    try {
      return _database = await (_opening ??= _initDatabase());
    } finally {
      _opening = null;
    }
  }

  Future<Database> _initDatabase() async {
    final path = join(await getDatabasesPath(), 'vitt.db');
    final prefs = await SharedPreferences.getInstance();
    Future<bool> probe(String key) async {
      Database? candidate;
      try {
        candidate = await openDatabase(
          path,
          password: key,
          singleInstance: false,
        );
        await candidate.rawQuery('SELECT count(*) FROM sqlite_master');
        return true;
      } catch (_) {
        return false;
      } finally {
        await candidate?.close();
      }
    }

    final password = await DatabaseKeyMigration.resolve(
      exists: await databaseExists(path),
      readSecure: (slot) => _secureStorage.read(key: slot),
      writeSecure: (slot, value) =>
          _secureStorage.write(key: slot, value: value),
      deleteSecure: (slot) => _secureStorage.delete(key: slot),
      readLegacy: () async => prefs.getString('vitt_db_fallback_key'),
      deleteLegacy: () async {
        await prefs.remove('vitt_db_fallback_key');
      },
      generate: () => base64Url.encode(
        List<int>.generate(32, (_) => math.Random.secure().nextInt(256)),
      ),
      probe: probe,
      rekey: (oldKey, newKey) async {
        final db = await openDatabase(
          path,
          password: oldKey,
          singleInstance: false,
        );
        try {
          await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
          await db.rawQuery('PRAGMA journal_mode=DELETE');
          final escaped = newKey.replaceAll("'", "''");
          await db.execute("PRAGMA rekey = '$escaped'");
        } finally {
          await db.close();
        }
      },
    );

    Future<Database> open() async {
      return await openDatabase(
        path,
        password: password,
        version: 19,
        onConfigure: DatabaseConnectionPolicy.configure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onOpen: (db) async {
          await _ensureTablesExist(db);
        },
      );
    }

    return open();
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    debugPrint('Upgrading database from v$oldVersion to v$newVersion');

    if (oldVersion < 2) {
      // Add user_streak table if it doesn't exist
      await db.execute('''
        CREATE TABLE IF NOT EXISTS user_streak(
          id INTEGER PRIMARY KEY DEFAULT 1,
          current_streak INTEGER DEFAULT 0,
          longest_streak INTEGER DEFAULT 0,
          last_activity_date TEXT,
          total_days_active INTEGER DEFAULT 0
        )
      ''');

      // Insert default row if not exists
      final existing = await db.query(
        'user_streak',
        where: 'id = ?',
        whereArgs: [1],
      );
      if (existing.isEmpty) {
        await db.insert('user_streak', {
          'id': 1,
          'current_streak': 0,
          'longest_streak': 0,
          'last_activity_date': null,
          'total_days_active': 0,
        });
      }
      debugPrint('user_streak table created/verified');
    }

    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS scheduled_payments(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          amount REAL NOT NULL,
          category TEXT NOT NULL,
          due_date TEXT NOT NULL,
          recurrence_anchor_date TEXT,
          frequency TEXT DEFAULT 'monthly',
          is_autopay INTEGER DEFAULT 0,
          is_active INTEGER DEFAULT 1,
          reminder_days INTEGER DEFAULT 3,
          notes TEXT
        )
      ''');
    }

    if (oldVersion < 4) {
      // Normalize legacy category names in transactions
      await db.execute(
        "UPDATE transactions SET category = 'Transportation' WHERE LOWER(category) = 'transport'",
      );
      await db.execute(
        "UPDATE transactions SET category = 'Utilities' WHERE LOWER(category) IN ('bills', 'bills & utilities')",
      );
      await db.execute(
        "UPDATE transactions SET category = 'Healthcare' WHERE LOWER(category) IN ('health', 'medical')",
      );
      await db.execute(
        "UPDATE transactions SET category = 'Rent & Housing' WHERE LOWER(category) IN ('rent/housing', 'rent', 'housing')",
      );

      // Normalize legacy category names in budgets
      await db.execute(
        "UPDATE budgets SET category = 'Transportation' WHERE LOWER(category) = 'transport'",
      );
      await db.execute(
        "UPDATE budgets SET category = 'Utilities' WHERE LOWER(category) IN ('bills', 'bills & utilities')",
      );
      await db.execute(
        "UPDATE budgets SET category = 'Healthcare' WHERE LOWER(category) IN ('health', 'medical')",
      );
      await db.execute(
        "UPDATE budgets SET category = 'Rent & Housing' WHERE LOWER(category) IN ('rent/housing', 'rent', 'housing')",
      );

      debugPrint('Migrated legacy category names to canonical names (v4)');
    }

    if (oldVersion < 5) {
      // Add Brainstorming/Ideas canvas tables
      await db.execute('''
        CREATE TABLE IF NOT EXISTS brainstorm_sessions(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          persona TEXT DEFAULT 'neutral',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_archived INTEGER DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS brainstorm_messages(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          session_id INTEGER NOT NULL,
          role TEXT NOT NULL,
          content TEXT NOT NULL,
          persona TEXT,
          is_critique INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          FOREIGN KEY (session_id) REFERENCES brainstorm_sessions(id) ON DELETE CASCADE
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS brainstorm_canvas_items(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          session_id INTEGER NOT NULL,
          title TEXT NOT NULL,
          content TEXT NOT NULL,
          category TEXT DEFAULT 'idea',
          position_x REAL DEFAULT 0,
          position_y REAL DEFAULT 0,
          color_hex INTEGER,
          created_at TEXT NOT NULL,
          FOREIGN KEY (session_id) REFERENCES brainstorm_sessions(id) ON DELETE CASCADE
        )
      ''');

      debugPrint('Created brainstorming canvas tables (v5)');
    }

    if (oldVersion < 6) {
      // Local family groups support for offline Android mode
      await db.execute('''
        CREATE TABLE IF NOT EXISTS groups(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          description TEXT,
          created_by TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS group_members(
          group_id INTEGER NOT NULL,
          user_id TEXT NOT NULL,
          role TEXT DEFAULT 'member',
          joined_at TEXT NOT NULL,
          PRIMARY KEY (group_id, user_id),
          FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE
        )
      ''');

      debugPrint('Created family group tables (v6)');
    }

    if (oldVersion < 7) {
      // Add SMS-parsed fields to transactions for balance tracking
      await db.execute('ALTER TABLE transactions ADD COLUMN balance REAL');
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN account_last4 TEXT',
      );
      await db.execute('ALTER TABLE transactions ADD COLUMN bank TEXT');

      debugPrint(
        'Added balance/account_last4/bank columns to transactions (v7)',
      );
    }

    if (oldVersion < 8) {
      // UPI ID -> Contact name mapping cache for humanized transaction labels
      await db.execute('''
        CREATE TABLE IF NOT EXISTS upi_contact_mappings(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          upi_id TEXT NOT NULL,
          upi_key TEXT NOT NULL UNIQUE,
          contact_name TEXT NOT NULL,
          source TEXT DEFAULT 'manual',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      debugPrint('Created upi_contact_mappings table (v8)');
    }

    if (oldVersion < 9) {
      // Add notes column to transactions (used by SMS parsing)
      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN notes TEXT');
        debugPrint('Added notes column to transactions (v9)');
      } catch (e) {
        // Column may already exist if created fresh
        debugPrint('notes column may already exist: $e');
      }

      // Create app_settings table for data source preferences
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings(
          key TEXT PRIMARY KEY,
          value TEXT,
          updated_at TEXT
        )
      ''');
      debugPrint('Created app_settings table (v9)');
    }

    if (oldVersion < 10) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS chat_sessions(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS chat_messages(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          session_id INTEGER NOT NULL,
          role TEXT NOT NULL,
          content TEXT NOT NULL,
          timestamp TEXT NOT NULL,
          action_type TEXT,
          action_data TEXT,
          is_error INTEGER DEFAULT 0,
          thinking TEXT,
          FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
        )
      ''');
      debugPrint('Created chat history tables (v10)');
    }

    // v11: Performance indexes for frequently queried columns
    if (oldVersion < 11) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions(category)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_type ON transactions(type)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_category_date ON transactions(category, date)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_budgets_category ON budgets(category)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_scheduled_payments_due_date ON scheduled_payments(due_date)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_scheduled_payments_active ON scheduled_payments(is_active)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_goals_deadline ON goals(deadline)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_brainstorm_messages_session ON brainstorm_messages(session_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON chat_messages(session_id)',
      );
      debugPrint('Created performance indexes (v11)');
    }

    // v12: Embedding cache + vector index metadata tables
    if (oldVersion < 12) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS embedding_cache (
          id          INTEGER PRIMARY KEY AUTOINCREMENT,
          text_hash   TEXT NOT NULL UNIQUE,
          embedding   BLOB NOT NULL,
          dimension   INTEGER NOT NULL DEFAULT 256,
          model_ver   TEXT,
          created_at  TEXT NOT NULL,
          tx_id       INTEGER REFERENCES transactions(id) ON DELETE CASCADE
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_embedding_cache_hash ON embedding_cache(text_hash)',
      );

      await db.execute('''
        CREATE TABLE IF NOT EXISTS vector_index_meta (
          id              INTEGER PRIMARY KEY DEFAULT 1,
          last_indexed_at TEXT,
          tx_count        INTEGER DEFAULT 0,
          model_version   TEXT
        )
      ''');
      debugPrint('Created embedding_cache and vector_index_meta tables (v12)');
    }

    if (oldVersion < 13) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS vault_folders (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          description TEXT,
          created_at TEXT NOT NULL
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS vault_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          folder_id INTEGER,
          file_path TEXT NOT NULL,
          raw_ocr_text TEXT,
          extracted_amount REAL,
          extracted_date TEXT,
          extracted_vendor TEXT,
          category TEXT,
          is_reimbursed INTEGER DEFAULT 0,
          created_at TEXT NOT NULL,
          file_hash TEXT,
          tx_id INTEGER,
          FOREIGN KEY (folder_id) REFERENCES vault_folders(id) ON DELETE CASCADE,
          FOREIGN KEY (tx_id) REFERENCES transactions(id) ON DELETE SET NULL
        )
      ''');

      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_vault_items_folder ON vault_items(folder_id)',
      );

      debugPrint('Created vault_folders and vault_items tables (v13)');
    }

    if (oldVersion < 14) {
      try {
        await db.execute(
          'ALTER TABLE vault_items ADD COLUMN tx_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL',
        );
        debugPrint('Upgraded vault_items table: Added tx_id column (v14)');
      } catch (e) {
        debugPrint('ALTER TABLE vault_items failed: $e');
      }
    }

    if (oldVersion < 15) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS pending_upi_payments(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          upi_id TEXT NOT NULL,
          merchant_name TEXT NOT NULL,
          amount REAL NOT NULL,
          category TEXT NOT NULL,
          initiated_at TEXT NOT NULL,
          confirmed INTEGER DEFAULT 0,
          confirmed_at TEXT
        )
      ''');
      debugPrint('Created pending_upi_payments table (v15)');
    }

    if (oldVersion < 16) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS split_groups(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          created_at TEXT NOT NULL,
          is_settled INTEGER DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS split_members(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          group_id INTEGER NOT NULL,
          name TEXT NOT NULL,
          phone TEXT,
          FOREIGN KEY (group_id) REFERENCES split_groups(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS split_expenses(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          group_id INTEGER NOT NULL,
          title TEXT NOT NULL,
          amount REAL NOT NULL,
          paid_by TEXT NOT NULL,
          split_type TEXT DEFAULT 'equal',
          date TEXT NOT NULL,
          FOREIGN KEY (group_id) REFERENCES split_groups(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS khata_entries(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          person_name TEXT NOT NULL,
          phone TEXT,
          type TEXT NOT NULL,
          amount REAL NOT NULL,
          note TEXT,
          due_date TEXT,
          created_at TEXT NOT NULL,
          is_settled INTEGER DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS khata_settlements(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          khata_id INTEGER NOT NULL,
          amount REAL NOT NULL,
          settled_at TEXT NOT NULL,
          transaction_ref TEXT,
          FOREIGN KEY (khata_id) REFERENCES khata_entries(id) ON DELETE CASCADE
        )
      ''');
      debugPrint('Created split_groups and khata tables (v16)');
    }

    if (oldVersion < 17) {
      await _ensureTablesExist(db);
      debugPrint('Ensured all split tables and schemas exist (v17)');
    }

    if (oldVersion < 18) {
      await _ensureTablesExist(db);
    }
    if (oldVersion < 19) {
      await migrateScheduledPaymentAnchors(db);
    }
  }

  Future<void> _ensureTablesExist(Database db) async {
    await db.execute('''
        CREATE TABLE IF NOT EXISTS split_groups(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          created_at TEXT NOT NULL,
          is_settled INTEGER DEFAULT 0
        )
      ''');
    await db.execute('''
        CREATE TABLE IF NOT EXISTS split_members(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          group_id INTEGER NOT NULL,
          name TEXT NOT NULL,
          phone TEXT,
          FOREIGN KEY (group_id) REFERENCES split_groups(id) ON DELETE CASCADE
        )
      ''');
    await db.execute('''
        CREATE TABLE IF NOT EXISTS split_expenses(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          group_id INTEGER NOT NULL,
          title TEXT NOT NULL,
          amount REAL NOT NULL,
          paid_by TEXT NOT NULL,
          split_type TEXT DEFAULT 'equal',
          date TEXT NOT NULL,
          FOREIGN KEY (group_id) REFERENCES split_groups(id) ON DELETE CASCADE
        )
      ''');
    await db.execute('''
        CREATE TABLE IF NOT EXISTS khata_entries(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          person_name TEXT NOT NULL,
          phone TEXT,
          type TEXT NOT NULL,
          amount REAL NOT NULL,
          note TEXT,
          due_date TEXT,
          created_at TEXT NOT NULL,
          is_settled INTEGER DEFAULT 0
        )
      ''');
    await db.execute('''
        CREATE TABLE IF NOT EXISTS khata_settlements(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          khata_id INTEGER NOT NULL,
          amount REAL NOT NULL,
          settled_at TEXT NOT NULL,
          transaction_ref TEXT,
          FOREIGN KEY (khata_id) REFERENCES khata_entries(id) ON DELETE CASCADE
        )
      ''');
    // Ensure transactions table exists with all standard columns
    await db.execute('''
        CREATE TABLE IF NOT EXISTS transactions(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          amount REAL NOT NULL,
          description TEXT NOT NULL,
          category TEXT NOT NULL,
          date TEXT NOT NULL,
          type TEXT NOT NULL,
          paymentMethod TEXT,
          merchant TEXT,
          is_synced INTEGER DEFAULT 0,
          notes TEXT,
          balance REAL,
          account_last4 TEXT,
          bank TEXT,
          source_hash TEXT
        )
      ''');

    const requiredColumns = [
      'paymentMethod TEXT',
      'merchant TEXT',
      'is_synced INTEGER DEFAULT 0',
      'notes TEXT',
      'balance REAL',
      'account_last4 TEXT',
      'bank TEXT',
      'source_hash TEXT',
    ];
    final columns = (await db.rawQuery(
      'PRAGMA table_info(transactions)',
    )).map((column) => column['name']).toSet();
    for (final colDef in requiredColumns) {
      if (!columns.contains(colDef.split(' ').first)) {
        await db.execute('ALTER TABLE transactions ADD COLUMN $colDef');
      }
    }
    // Schema failures must prevent opening, never disable deduplication.
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_transactions_source_hash '
      'ON transactions(source_hash) WHERE source_hash IS NOT NULL',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions(category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_scheduled_due ON scheduled_payments(is_active, due_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_expenses_group ON split_expenses(group_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_members_group ON split_members(group_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_khata_settlements_khata ON khata_settlements(khata_id)',
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    debugPrint('Creating Database tables...');

    // Transactions Table
    await db.execute('''
      CREATE TABLE transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        description TEXT NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        type TEXT NOT NULL,
        paymentMethod TEXT,
        merchant TEXT,
        is_synced INTEGER DEFAULT 0,
        notes TEXT,
        balance REAL,
        account_last4 TEXT,
        bank TEXT,
        source_hash TEXT
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_transactions_source_hash '
      'ON transactions(source_hash) WHERE source_hash IS NOT NULL',
    );

    // Budgets Table (Category based)
    await db.execute('''
      CREATE TABLE budgets(
        category TEXT PRIMARY KEY,
        limit_amount REAL NOT NULL,
        spent_amount REAL DEFAULT 0.0,
        period TEXT DEFAULT 'monthly'
      )
    ''');

    // Goals Table
    await db.execute('''
      CREATE TABLE goals(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        saved_amount REAL DEFAULT 0.0,
        deadline TEXT,
        color_hex INTEGER
      )
    ''');

    // Scheduled Payments Table
    await db.execute('''
      CREATE TABLE scheduled_payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        amount REAL NOT NULL,
        category TEXT NOT NULL,
        due_date TEXT NOT NULL,
        recurrence_anchor_date TEXT,
        frequency TEXT DEFAULT 'monthly',
        is_autopay INTEGER DEFAULT 0,
        is_active INTEGER DEFAULT 1,
        reminder_days INTEGER DEFAULT 3,
        notes TEXT
      )
    ''');

    // User Streak Table for Daily Engagement
    await db.execute('''
      CREATE TABLE user_streak(
        id INTEGER PRIMARY KEY DEFAULT 1,
        current_streak INTEGER DEFAULT 0,
        longest_streak INTEGER DEFAULT 0,
        last_activity_date TEXT,
        total_days_active INTEGER DEFAULT 0
      )
    ''');

    // Insert default streak row
    await db.insert('user_streak', {
      'id': 1,
      'current_streak': 0,
      'longest_streak': 0,
      'last_activity_date': null,
      'total_days_active': 0,
    });

    // Brainstorming Sessions Table
    await db.execute('''
      CREATE TABLE brainstorm_sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        persona TEXT DEFAULT 'neutral',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_archived INTEGER DEFAULT 0
      )
    ''');

    // Brainstorming Messages Table (Chat history)
    await db.execute('''
      CREATE TABLE brainstorm_messages(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        persona TEXT,
        is_critique INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (session_id) REFERENCES brainstorm_sessions(id) ON DELETE CASCADE
      )
    ''');

    // Brainstorming Canvas Items (Anchored ideas)
    await db.execute('''
      CREATE TABLE brainstorm_canvas_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        category TEXT DEFAULT 'idea',
        position_x REAL DEFAULT 0,
        position_y REAL DEFAULT 0,
        color_hex INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (session_id) REFERENCES brainstorm_sessions(id) ON DELETE CASCADE
      )
    ''');

    // UPI Contact Mapping Table
    await db.execute('''
      CREATE TABLE upi_contact_mappings(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        upi_id TEXT NOT NULL,
        upi_key TEXT NOT NULL UNIQUE,
        contact_name TEXT NOT NULL,
        source TEXT DEFAULT 'manual',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Family Groups Table
    await db.execute('''
      CREATE TABLE groups(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        created_by TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    // Family Group Members Table
    await db.execute('''
      CREATE TABLE group_members(
        group_id INTEGER NOT NULL,
        user_id TEXT NOT NULL,
        role TEXT DEFAULT 'member',
        joined_at TEXT NOT NULL,
        PRIMARY KEY (group_id, user_id),
        FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE
      )
    ''');

    // App Settings Table for data source preferences
    await db.execute('''
      CREATE TABLE app_settings(
        key TEXT PRIMARY KEY,
        value TEXT,
        updated_at TEXT
      )
    ''');

    // Chat History Tables
    await db.execute('''
      CREATE TABLE chat_sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE chat_messages(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        action_type TEXT,
        action_data TEXT,
        is_error INTEGER DEFAULT 0,
        thinking TEXT,
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
      )
    ''');

    // Performance indexes for frequently queried columns
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions(category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_type ON transactions(type)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_category_date ON transactions(category, date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_budgets_category ON budgets(category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_scheduled_payments_due_date ON scheduled_payments(due_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_scheduled_payments_active ON scheduled_payments(is_active)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_goals_deadline ON goals(deadline)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_brainstorm_messages_session ON brainstorm_messages(session_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON chat_messages(session_id)',
    );

    // Vault tables
    await db.execute('''
      CREATE TABLE vault_folders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE vault_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folder_id INTEGER,
        file_path TEXT NOT NULL,
        raw_ocr_text TEXT,
        extracted_amount REAL,
        extracted_date TEXT,
        extracted_vendor TEXT,
        category TEXT,
        is_reimbursed INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        file_hash TEXT,
        tx_id INTEGER,
        FOREIGN KEY (folder_id) REFERENCES vault_folders(id) ON DELETE CASCADE,
        FOREIGN KEY (tx_id) REFERENCES transactions(id) ON DELETE SET NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_vault_items_folder ON vault_items(folder_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_vault_items_vendor ON vault_items(extracted_vendor)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_vault_items_category ON vault_items(category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_vault_items_reimbursed ON vault_items(is_reimbursed)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_vault_items_tx_id ON vault_items(tx_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_upi_payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        upi_id TEXT NOT NULL,
        merchant_name TEXT NOT NULL,
        amount REAL NOT NULL,
        category TEXT NOT NULL,
        initiated_at TEXT NOT NULL,
        confirmed INTEGER DEFAULT 0,
        confirmed_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS embedding_cache(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        text_hash TEXT NOT NULL UNIQUE,
        embedding BLOB NOT NULL,
        dimension INTEGER NOT NULL DEFAULT 256,
        model_ver TEXT,
        created_at TEXT NOT NULL,
        tx_id INTEGER REFERENCES transactions(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_embedding_cache_hash ON embedding_cache(text_hash)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS vector_index_meta(
        id INTEGER PRIMARY KEY DEFAULT 1,
        last_indexed_at TEXT,
        tx_count INTEGER DEFAULT 0,
        model_version TEXT
      )
    ''');

    await _ensureTablesExist(db);

    debugPrint('Database tables created successfully');
  }

  // --- Transactions CRUD ---

  Future<Map<String, dynamic>?> getTransactionById(int id) async {
    final db = await database;
    final results = await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Compute a lightweight source_hash fingerprint for deduplication.
  /// Uses a stable string digest so that re-importing the same PDF never
  /// creates duplicate rows.
  static String _computeSourceHash(
    double amount,
    String description,
    String date,
    String type, {
    int occurrence = 1,
    bool legacy = false,
  }) {
    // Normalise all fields before hashing to tolerate minor formatting differences
    final trimmedDate = date.trim();
    final datePrefix = trimmedDate.length >= 10
        ? trimmedDate.substring(0, 10)
        : trimmedDate;
    final key =
        '${amount.toStringAsFixed(2)}|${description.trim().toLowerCase()}|$datePrefix|${type.trim().toLowerCase()}';
    if (legacy) {
      // 31-bit hash written by earlier builds; only used to recognise rows
      // that were imported before the SHA-256 fingerprint.
      int hash = 5381;
      for (final codeUnit in key.codeUnits) {
        hash = ((hash << 5) + hash) ^ codeUnit;
        hash &= 0x7FFFFFFF;
      }
      return hash.toRadixString(16).padLeft(8, '0');
    }
    // Identical same-day rows (two Rs 20 chai payments) are distinct
    // transactions; the occurrence ordinal keeps re-imports idempotent
    // without collapsing them.
    final suffix = occurrence > 1 ? '|#$occurrence' : '';
    return sha256.convert(utf8.encode('$key$suffix')).toString().substring(0, 32);
  }

  /// Idempotent derived-state refresh after capture commits atomically.
  Future<void> refreshAfterCapturedTransaction(Map<String, dynamic> row) async {
    await recalculateBudgetSpending();
    try {
      await TurboVecService().indexTransaction(row);
    } catch (_) {
      debugPrint('[DatabaseHelper] Search index refresh deferred');
    }
  }

  /// List of valid columns in the SQLite `transactions` table.
  static const Set<String> transactionColumns = {
    'id',
    'amount',
    'description',
    'category',
    'date',
    'type',
    'paymentMethod',
    'merchant',
    'is_synced',
    'notes',
    'balance',
    'account_last4',
    'bank',
    'source_hash',
  };

  /// Robust amount parser handling numbers, currency symbols (₹, Rs, INR, $),
  /// comma/dot thousands/decimal separators, parentheses, and negative signs.
  static double parseRobustAmount(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) {
      if (value.isNaN || value.isInfinite) return 0.0;
      return value.toDouble().abs();
    }
    var str = value.toString().trim();
    if (str.isEmpty) return 0.0;

    // Remove wrapping parentheses e.g. "(1,250.00)"
    if (str.startsWith('(') && str.endsWith(')')) {
      str = str.substring(1, str.length - 1);
    }

    // Strip currency words/abbreviations with optional periods e.g. "Rs.", "Re.", "INR"
    str = str.replaceAll(
      RegExp(r'\b(?:rs|re|inr)\.?', caseSensitive: false),
      ' ',
    );

    // Keep only numbers, dot, comma, minus, plus
    str = str.replaceAll(RegExp(r'[^0-9.,\-+]'), '');
    if (str.isEmpty) return 0.0;

    // Handle thousand vs decimal separators
    if (str.contains(',') && str.contains('.')) {
      if (str.lastIndexOf('.') > str.lastIndexOf(',')) {
        // Standard 1,250.50
        str = str.replaceAll(',', '');
      } else {
        // European 1.250,50
        str = str.replaceAll('.', '').replaceAll(',', '.');
      }
    } else if (str.contains(',')) {
      final lastComma = str.lastIndexOf(',');
      if (str.length - lastComma - 1 == 2) {
        // Decimal comma 1250,50
        str = str.replaceAll(',', '.');
      } else {
        // Thousand comma 1,250
        str = str.replaceAll(',', '');
      }
    }

    final parsed = double.tryParse(str);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) return 0.0;
    return parsed.abs();
  }

  /// Robust direction / type parser converting all debit/credit, DR/CR,
  /// outflow/inflow, and amount sign indicators to canonical 'expense' or 'income'.
  static String parseRobustType(
    dynamic rawType,
    dynamic rawAmount,
    String description,
  ) {
    final typeStr = rawType?.toString().trim().toLowerCase() ?? '';

    if (typeStr == 'income' ||
        typeStr == 'credit' ||
        typeStr == 'cr' ||
        typeStr == 'credited' ||
        typeStr == 'received' ||
        typeStr == 'deposit' ||
        typeStr == 'inflow' ||
        typeStr == '+' ||
        typeStr == 'salary' ||
        typeStr == 'refund') {
      return 'income';
    }
    if (typeStr == 'expense' ||
        typeStr == 'debit' ||
        typeStr == 'dr' ||
        typeStr == 'debited' ||
        typeStr == 'spent' ||
        typeStr == 'paid' ||
        typeStr == 'withdrawal' ||
        typeStr == 'outflow' ||
        typeStr == '-') {
      return 'expense';
    }

    if (rawAmount != null) {
      final amtStr = rawAmount.toString().toLowerCase();
      if (amtStr.contains('cr') || amtStr.contains('+')) return 'income';
      if (amtStr.contains('dr') || amtStr.contains('-')) return 'expense';
      if (rawAmount is num && rawAmount < 0) return 'expense';
    }

    final descLower = description.toLowerCase();
    if (descLower.contains('salary credited') ||
        descLower.contains('interest credited') ||
        descLower.contains('dividend credited') ||
        descLower.contains('refund') ||
        descLower.contains('cashback') ||
        descLower.contains('payment received')) {
      return 'income';
    }

    return 'expense';
  }

  /// Robust date parser handling DateTime objects, unix timestamps (seconds or ms),
  /// ISO8601, DD/MM/YYYY, DD-MM-YYYY, DD.MM.YYYY, named month formats ("15 Jan 2026"),
  /// relative dates ("today", "yesterday"), falling back gracefully to today's date.
  static String parseRobustDate(dynamic value) {
    if (value == null) {
      return DateTime.now().toIso8601String().split('T').first;
    }
    if (value is DateTime) {
      return '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    }
    if (value is num) {
      final ms = value > 100000000000 ? value.toInt() : (value * 1000).toInt();
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }

    var str = value.toString().trim();
    if (str.isEmpty) {
      return DateTime.now().toIso8601String().split('T').first;
    }

    final lower = str.toLowerCase();
    if (lower == 'today') {
      final now = DateTime.now();
      return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    }
    if (lower == 'yesterday') {
      final yest = DateTime.now().subtract(const Duration(days: 1));
      return '${yest.year.toString().padLeft(4, '0')}-${yest.month.toString().padLeft(2, '0')}-${yest.day.toString().padLeft(2, '0')}';
    }

    final directParse = DateTime.tryParse(str);
    if (directParse != null) {
      return '${directParse.year.toString().padLeft(4, '0')}-${directParse.month.toString().padLeft(2, '0')}-${directParse.day.toString().padLeft(2, '0')}';
    }

    const monthMap = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
      'january': 1,
      'february': 2,
      'march': 3,
      'april': 4,
      'june': 6,
      'july': 7,
      'august': 8,
      'september': 9,
      'october': 10,
      'november': 11,
      'december': 12,
    };

    final namedMonthMatch = RegExp(
      r'(\d{1,2})[\s\-\/\.]*([A-Za-z]+)[\s\-\/\.]*(\d{2,4})',
    ).firstMatch(str);
    if (namedMonthMatch != null) {
      final day = int.tryParse(namedMonthMatch.group(1) ?? '') ?? 1;
      final mStr = namedMonthMatch.group(2)!.toLowerCase();
      final month = monthMap[mStr] ?? 1;
      var year =
          int.tryParse(namedMonthMatch.group(3) ?? '') ?? DateTime.now().year;
      if (year < 100) year += 2000;
      return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    }

    final monthFirstMatch = RegExp(
      r'([A-Za-z]+)[\s\-\/\.]*(\d{1,2})[,\s\-\/\.]*(\d{2,4})',
    ).firstMatch(str);
    if (monthFirstMatch != null) {
      final mStr = monthFirstMatch.group(1)!.toLowerCase();
      final month = monthMap[mStr] ?? 1;
      final day = int.tryParse(monthFirstMatch.group(2) ?? '') ?? 1;
      var year =
          int.tryParse(monthFirstMatch.group(3) ?? '') ?? DateTime.now().year;
      if (year < 100) year += 2000;
      return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    }

    final ddmmyyyy = RegExp(
      r'(\d{1,2})[/\-\.](\d{1,2})[/\-\.](\d{2,4})',
    ).firstMatch(str);
    if (ddmmyyyy != null) {
      final day = int.tryParse(ddmmyyyy.group(1) ?? '') ?? 1;
      final month = int.tryParse(ddmmyyyy.group(2) ?? '') ?? 1;
      var year = int.tryParse(ddmmyyyy.group(3) ?? '') ?? DateTime.now().year;
      if (year < 100) year += 2000;
      return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    }

    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  /// Transforms ANY transaction input map (with arbitrary key casing, aliases,
  /// raw formats, strings, or numbers) into a strictly validated, sanitized
  /// database row ready for SQLite insertion.
  static Map<String, dynamic> normalizeTransactionRow(
    Map<String, dynamic> raw,
  ) {
    // 1. Resolve Amount
    final rawAmount =
        raw['amount'] ??
        raw['amt'] ??
        raw['price'] ??
        raw['total'] ??
        raw['cost'] ??
        raw['value'] ??
        raw['val'] ??
        raw['transaction_amount'] ??
        raw['tx_amount'] ??
        raw['net_amount'];
    final amount = parseRobustAmount(rawAmount);

    // 2. Resolve Description
    final rawDesc =
        raw['description'] ??
        raw['desc'] ??
        raw['narration'] ??
        raw['title'] ??
        raw['details'] ??
        raw['name'] ??
        raw['particulars'] ??
        raw['remark'] ??
        raw['remarks'] ??
        raw['note'] ??
        raw['notes'] ??
        raw['merchant'] ??
        'Transaction';
    var description = rawDesc
        .toString()
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .trim();
    description = description.replaceAll(RegExp(r'\s{2,}'), ' ');
    if (description.isEmpty ||
        description == 'null' ||
        description == 'undefined') {
      description = 'Transaction';
    }

    // 3. Resolve Merchant
    final rawMerchant =
        raw['merchant'] ??
        raw['merchant_name'] ??
        raw['vendor'] ??
        raw['store'] ??
        raw['payee'] ??
        raw['counterparty'] ??
        raw['beneficiary'];
    var merchant = rawMerchant?.toString().trim();
    if (merchant == null ||
        merchant.isEmpty ||
        merchant == 'Unknown' ||
        merchant == 'null' ||
        RegExp(r'^\d+$').hasMatch(merchant) ||
        RegExp(r'^X+\d+$', caseSensitive: false).hasMatch(merchant)) {
      merchant = TransactionCategorizer.extractCleanMerchant(description);
    }
    if (merchant == 'Transaction' && description != 'Transaction') {
      merchant = description;
    }

    // 4. Resolve Type / Direction
    final rawType =
        raw['type'] ??
        raw['direction'] ??
        raw['txType'] ??
        raw['tx_type'] ??
        raw['transaction_type'] ??
        raw['flow'] ??
        raw['cr_dr'];
    final type = parseRobustType(rawType, rawAmount, description);

    // 5. Resolve Date
    final rawDate =
        raw['date'] ??
        raw['datetime'] ??
        raw['dateTime'] ??
        raw['timestamp'] ??
        raw['created_at'] ??
        raw['tx_date'] ??
        raw['transaction_date'] ??
        raw['time'] ??
        raw['day'];
    final date = parseRobustDate(rawDate);

    // 6. Resolve Category
    final rawCategory =
        raw['category'] ??
        raw['cat'] ??
        raw['category_name'] ??
        raw['tag'] ??
        raw['genre'];
    var category = rawCategory?.toString().trim();
    if (category == null ||
        category.isEmpty ||
        category.toLowerCase() == 'other' ||
        category.toLowerCase() == 'uncategorized' ||
        category == 'null') {
      category = TransactionCategorizer.categorize('$merchant $description');
      if (category == 'Other') {
        category = TransactionCategorizer.categorize(description);
      }
    }
    category = Categories.normalize(category);

    // 7. Resolve Payment Method
    final rawPayment =
        raw['paymentMethod'] ??
        raw['payment_method'] ??
        raw['paymentMode'] ??
        raw['payment_mode'] ??
        raw['mode'] ??
        raw['method'] ??
        raw['channel'] ??
        raw['rail'] ??
        raw['source'] ??
        raw['account_type'];
    final paymentMethod = rawPayment?.toString().trim();

    // 8. Resolve Bank
    final rawBank =
        raw['bank'] ??
        raw['bank_name'] ??
        raw['bankName'] ??
        raw['institution'] ??
        raw['issuer'];
    final bank = rawBank?.toString().trim();

    // 9. Resolve Account Last 4
    final rawLast4 =
        raw['account_last4'] ??
        raw['accountLast4'] ??
        raw['account_number'] ??
        raw['accountNumber'] ??
        raw['account'] ??
        raw['acc'] ??
        raw['last4'] ??
        raw['card_last4'];
    String? accountLast4 = rawLast4?.toString().trim();
    if (accountLast4 != null && accountLast4.length > 4) {
      accountLast4 = accountLast4.substring(accountLast4.length - 4);
    }

    // 10. Resolve Notes
    final rawNotes =
        raw['notes'] ??
        raw['note'] ??
        raw['memo'] ??
        raw['comment'] ??
        raw['comments'];
    final notes = rawNotes?.toString().trim();

    // 11. Resolve Balance
    final rawBalance =
        raw['balance'] ??
        raw['bal'] ??
        raw['available_balance'] ??
        raw['closing_balance'];
    final balance = rawBalance != null ? parseRobustAmount(rawBalance) : null;

    // 12. Resolve Source Hash
    final rawHash =
        raw['source_hash'] ??
        raw['sourceHash'] ??
        raw['hash'] ??
        raw['fingerprint'];
    final sourceHash = rawHash?.toString().trim();

    final result = <String, dynamic>{
      'amount': amount,
      'description': description,
      'merchant': merchant,
      'category': category,
      'date': date,
      'type': type,
    };

    if (paymentMethod != null && paymentMethod.isNotEmpty) {
      result['paymentMethod'] = paymentMethod;
    }
    if (bank != null && bank.isNotEmpty) result['bank'] = bank;
    if (accountLast4 != null && accountLast4.isNotEmpty) {
      result['account_last4'] = accountLast4;
    }
    if (notes != null && notes.isNotEmpty) result['notes'] = notes;
    if (balance != null) result['balance'] = balance;
    if (sourceHash != null && sourceHash.isNotEmpty) {
      result['source_hash'] = sourceHash;
    }
    if (raw['is_synced'] != null) {
      result['is_synced'] = (raw['is_synced'] == 1 || raw['is_synced'] == true)
          ? 1
          : 0;
    }
    if (raw['id'] != null && raw['id'] is num && (raw['id'] as num) > 0) {
      result['id'] = (raw['id'] as num).toInt();
    }

    return result;
  }

  /// Returns the committed id, -2 for a known source duplicate, or -1 for
  /// failure. Never retry by dropping fields or altering schema during a write.
  Future<int> insertTransaction(Map<String, dynamic> row) async {
    try {
      final db = await database;
      final id = await db.transaction((txn) async {
        final id = await _insertTransaction(txn, row);
        if (id > 0) await _recalculateBudgetSpending(txn);
        return id;
      });
      if (id > 0) _committed([id]);
      return id;
    } catch (_) {
      debugPrint('[DatabaseHelper] Transaction was not saved');
      return -1;
    }
  }

  Future<int> _insertTransaction(
    DatabaseExecutor db,
    Map<String, dynamic> row, {
    Map<String, int>? importOccurrences,
  }) async {
    final normalized = normalizeTransactionRow(row)..remove('id');
    final amount = normalized['amount'] as double;
    if (!amount.isFinite || amount <= 0) {
      throw const FormatException('Enter an amount greater than zero.');
    }
    final isImport =
        (row['import_source']?.toString().isNotEmpty ?? false) ||
        normalized['paymentMethod'] == 'Document Import';
    var hash = normalized['source_hash'] as String?;
    String? legacyHash;
    if (hash == null && isImport) {
      final baseHash = _computeSourceHash(
        amount,
        normalized['description'] as String,
        normalized['date'] as String,
        normalized['type'] as String,
      );
      final occurrence = importOccurrences == null
          ? 1
          : (importOccurrences[baseHash] = (importOccurrences[baseHash] ?? 0) + 1);
      hash = occurrence == 1
          ? baseHash
          : _computeSourceHash(
              amount,
              normalized['description'] as String,
              normalized['date'] as String,
              normalized['type'] as String,
              occurrence: occurrence,
            );
      if (occurrence == 1) {
        legacyHash = _computeSourceHash(
          amount,
          normalized['description'] as String,
          normalized['date'] as String,
          normalized['type'] as String,
          legacy: true,
        );
      }
      normalized['source_hash'] = hash;
    }
    if (legacyHash != null &&
        (await db.query(
          'transactions',
          columns: ['id'],
          where: 'source_hash = ?',
          whereArgs: [legacyHash],
          limit: 1,
        )).isNotEmpty) {
      return -2;
    }
    if (hash != null) {
      final existing = await db.query(
        'transactions',
        columns: ['id'],
        where: 'source_hash = ?',
        whereArgs: [hash],
        limit: 1,
      );
      if (existing.isNotEmpty) return -2;
    }
    // The surrounding transaction serializes the source check and insertion.
    // A unique constraint remains the final guard against another writer.
    return db.insert('transactions', normalized);
  }

  /// All accepted rows and derived budget amounts commit together. A malformed
  /// row rolls back this batch; callers can correct it and safely retry.
  Future<List<int>> insertTransactionsBatch(
    List<Map<String, dynamic>> rows,
  ) async {
    final db = await database;
    final results = await db.transaction((txn) async {
      final ids = <int>[];
      final importOccurrences = <String, int>{};
      for (final row in rows) {
        ids.add(
          await _insertTransaction(
            txn,
            row,
            importOccurrences: importOccurrences,
          ),
        );
      }
      await _recalculateBudgetSpending(txn);
      return ids;
    });
    if (results.any((id) => id > 0)) _committed(results);
    return results;
  }

  // Stores the last budget alert for UI consumption
  Map<String, dynamic>? _lastBudgetAlert;

  /// Get and clear the last budget alert
  Map<String, dynamic>? consumeBudgetAlert() {
    final alert = _lastBudgetAlert;
    _lastBudgetAlert = null;
    return alert;
  }

  // ==================== INCOME VS EXPENSE CATEGORIES ====================

  /// Categories for income transactions (delegates to Categories)
  static List<String> get incomeCategories => Categories.income;

  /// Categories for expense transactions (delegates to Categories)
  static List<String> get expenseCategories => Categories.expense;

  /// Get categories by transaction type
  List<String> getCategoriesForType(String type) {
    return Categories.getForType(type);
  }

  // ==================== BUDGET THRESHOLD ALERTS ====================

  /// Check if transaction puts budget over 75% threshold
  /// Returns alert info if threshold crossed, null otherwise
  Future<Map<String, dynamic>?> checkBudgetThreshold(
    String category,
    double amount,
  ) async {
    final db = await database;

    try {
      final now = DateTime.now();
      final firstDayOfMonth =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-01';

      final nextMonth = DateTime(
        now.year,
        now.month + 1,
      ).toIso8601String().substring(0, 10);

      // Get budget for this category
      final budgetRows = await db.query(
        'budgets',
        where: 'LOWER(category) = ?',
        whereArgs: [category.toLowerCase()],
      );

      if (budgetRows.isEmpty) return null; // No budget set for this category

      final budget = budgetRows.first;
      final limitAmount = (budget['limit_amount'] as num?)?.toDouble() ?? 0;

      if (limitAmount <= 0) return null;

      // Calculate total spent this month including this transaction
      final spentResult = await db.rawQuery(
        '''
        SELECT COALESCE(SUM(amount), 0) as total_spent
        FROM transactions
        WHERE LOWER(category) = ?
          AND LOWER(type) IN ('expense', 'debit')
          AND date >= ? AND date < ?
      ''',
        [category.toLowerCase(), firstDayOfMonth, nextMonth],
      );

      final previouslySpent =
          (spentResult.first['total_spent'] as num?)?.toDouble() ?? 0;
      final totalSpent = previouslySpent;
      final percentage = (totalSpent / limitAmount) * 100;

      // Check thresholds: 75%, 90%, 100%
      if (percentage >= 75) {
        String alertLevel;
        String message;

        if (percentage >= 100) {
          alertLevel = 'critical';
          message =
              '🔴 Budget exceeded! ₹${totalSpent.toStringAsFixed(0)} of ₹${limitAmount.toStringAsFixed(0)} spent on $category';
        } else if (percentage >= 90) {
          alertLevel = 'warning';
          message =
              '🟠 Almost out! ${percentage.toStringAsFixed(0)}% of $category budget used';
        } else {
          alertLevel = 'caution';
          message =
              '🟡 ${percentage.toStringAsFixed(0)}% of $category budget used';
        }

        return {
          'category': category,
          'limit': limitAmount,
          'spent': totalSpent,
          'percentage': percentage,
          'alertLevel': alertLevel,
          'message': message,
          'shouldNotify': percentage >= 75, // Trigger notification at 75%+
        };
      }

      return null;
    } catch (e) {
      debugPrint('Error checking budget threshold: $e');
      return null;
    }
  }

  /// Generate a unique signature of the current transactions state
  /// to track changes (insertions, deletions, updates)
  Future<String> getTransactionsSignature() async {
    try {
      final db = await database;
      final res = await db.rawQuery(
        'SELECT COUNT(*) as cnt, MAX(id) as max_id, SUM(amount) as sum_amt FROM transactions',
      );
      if (res.isNotEmpty) {
        final row = res.first;
        return '${row['cnt']}_${row['max_id']}_${row['sum_amt']}';
      }
    } catch (e) {
      debugPrint('[DatabaseHelper] Error generating signature: $e');
    }
    return '';
  }

  Future<List<Map<String, dynamic>>> getTransactions({
    int limit = 50,
    int offset = 0,
    String? category,
    String? type,
    String? startDate,
    String? endDate,
    bool largestFirst = false,
  }) async {
    final db = await database;
    String? whereClause;
    List<dynamic> whereArgs = [];
    List<String> conditions = [];

    if (category != null) {
      conditions.add('category = ?');
      whereArgs.add(category);
    }
    if (type != null) {
      conditions.add('type = ?');
      whereArgs.add(type);
    }
    if (startDate != null) {
      conditions.add('date >= ?');
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      conditions.add('substr(date, 1, 10) <= ?');
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    if (conditions.isNotEmpty) {
      whereClause = conditions.join(' AND ');
    }

    return await db.query(
      'transactions',
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: largestFirst
          ? 'amount DESC, date DESC, id DESC'
          : 'date DESC, id DESC',
      limit: limit,
      offset: offset,
    );
  }

  /// Sort the complete filtered set in SQLite before applying the limit.
  Future<List<Map<String, dynamic>>> getLargestExpenseTransactions({
    required String startDate,
    required String endDate,
    int limit = 3,
  }) => getTransactions(
    type: 'expense',
    startDate: startDate,
    endDate: endDate,
    limit: limit,
    largestFirst: true,
  );

  Future<int> deleteTransaction(int id) async {
    final db = await database;
    final count = await db.transaction((txn) async {
      final count = await txn.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (count > 0) await _recalculateBudgetSpending(txn);
      return count;
    });
    if (count > 0) _committed([]);
    return count;
  }

  /// Edits are patches: fields absent from the request retain their stored
  /// values. Never normalize a partial row into a new, default transaction.
  Future<int> updateTransaction(Map<String, dynamic> row) async {
    try {
      final id = int.tryParse(row['id']?.toString() ?? '');
      if (id == null || id <= 0) return 0;
      final db = await database;
      final count = await db.transaction((txn) async {
        final previous = await txn.query(
          'transactions',
          where: 'id = ?',
          whereArgs: [id],
        );
        if (previous.isEmpty) return 0;
        final patch = Map<String, dynamic>.from(row)
          ..removeWhere((key, _) => !transactionColumns.contains(key))
          ..remove('id');
        if (patch.isEmpty) return 0;
        final merged = {...previous.single, ...patch};
        final normalized = normalizeTransactionRow(merged);
        final amount = normalized['amount'] as double;
        if (!amount.isFinite || amount <= 0) {
          throw const FormatException('Invalid amount');
        }
        // Only write requested fields; retain original timestamps and provenance.
        final updates = <String, dynamic>{
          for (final key in patch.keys) key: normalized[key],
        };
        final count = await txn.update(
          'transactions',
          updates,
          where: 'id = ?',
          whereArgs: [id],
        );
        if (count > 0) await _recalculateBudgetSpending(txn);
        return count;
      });
      if (count > 0) _committed([id]);
      return count;
    } catch (_) {
      debugPrint('[DatabaseHelper] Transaction edit was not saved');
      return 0;
    }
  }

  Future<bool> updateTransactionCategory(int id, String newCategory) async =>
      await updateTransaction({
        'id': id,
        'category': Categories.normalize(newCategory),
      }) >
      0;

  Future<Map<String, double>> getCategoryBreakdown({
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;
    String whereClause = "LOWER(type) IN ('expense', 'debit')";
    List<dynamic> whereArgs = [];

    if (startDate != null) {
      whereClause += " AND date >= ?";
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      whereClause += " AND substr(date, 1, 10) <= ?";
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    final result = await db.rawQuery('''
      SELECT category, SUM(amount) as total
      FROM transactions
      WHERE type IN ('expense', 'debit')
      AND $whereClause
      GROUP BY category
    ''', whereArgs);

    return {
      for (var row in result)
        row['category'] as String: (row['total'] as num).toDouble(),
    };
  }

  /// Get transactions for a specific category (for budget details view)
  Future<List<Map<String, dynamic>>> getTransactionsByCategory(
    String category, {
    int limit = 20,
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;
    List<String> conditions = ['LOWER(category) = LOWER(?)'];
    List<dynamic> whereArgs = [category];

    // Default to current month if no dates provided
    if (startDate == null) {
      final now = DateTime.now();
      startDate = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
    }
    conditions.add('date >= ?');
    whereArgs.add(
      startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
    );

    if (endDate != null) {
      conditions.add('substr(date, 1, 10) <= ?');
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    final whereClause = conditions.join(' AND ');

    return await db.query(
      'transactions',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
  }

  /// Get savings-related transactions (for goals screen)
  Future<List<Map<String, dynamic>>> getSavingsTransactions({
    int limit = 20,
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;

    // Keywords that indicate savings/investment transactions
    final savingsKeywords = [
      'saving',
      'savings',
      'investment',
      'invest',
      'fd',
      'fixed deposit',
      'rd',
      'recurring deposit',
      'mutual fund',
      'mf',
      'sip',
      'ppf',
      'nps',
      'elss',
      'deposit',
      'interest earned',
      'dividend',
    ];

    // Build LIKE conditions for each keyword
    final likeConditions = savingsKeywords
        .map(
          (kw) =>
              "(LOWER(description) LIKE '%$kw%' OR LOWER(category) LIKE '%$kw%')",
        )
        .join(' OR ');

    String whereClause =
        "LOWER(type) IN ('income', 'credit', 'deposit') AND ($likeConditions)";
    List<dynamic> whereArgs = [];

    if (startDate != null) {
      whereClause += " AND date >= ?";
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      whereClause += " AND substr(date, 1, 10) <= ?";
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    return await db.rawQuery(
      '''
      SELECT * FROM transactions
      WHERE $whereClause
      ORDER BY date DESC
      LIMIT ?
    ''',
      [...whereArgs, limit],
    );
  }

  /// Get income transactions (for goals screen income section)
  Future<List<Map<String, dynamic>>> getIncomeTransactions({
    int limit = 10,
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;

    String whereClause = "LOWER(type) IN ('income', 'credit', 'deposit')";
    List<dynamic> whereArgs = [];

    if (startDate != null) {
      whereClause += " AND date >= ?";
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      whereClause += " AND substr(date, 1, 10) <= ?";
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    return await db.query(
      'transactions',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getDailyCashflow({
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;
    String whereClause = "1=1";
    List<dynamic> whereArgs = [];

    if (startDate != null) {
      whereClause += " AND date >= ?";
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      whereClause += " AND substr(date, 1, 10) <= ?";
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    return await db.rawQuery('''
      SELECT date, type, SUM(amount) as total
      FROM transactions
      WHERE $whereClause
      GROUP BY date, type
      ORDER BY date
    ''', whereArgs);
  }

  Future<Map<String, dynamic>?> getTransactionSummary({
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;
    String whereClause = "1=1";
    List<dynamic> whereArgs = [];

    if (startDate != null) {
      whereClause += " AND date >= ?";
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      whereClause += " AND substr(date, 1, 10) <= ?";
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    final result = await db.rawQuery('''
      SELECT
        SUM(CASE WHEN LOWER(type) IN ('income', 'credit', 'deposit') THEN amount ELSE 0 END) as total_income,
        SUM(CASE WHEN LOWER(type) IN ('expense', 'debit') THEN amount ELSE 0 END) as total_expenses
      FROM transactions
      WHERE $whereClause
    ''', whereArgs);

    if (result.isNotEmpty) {
      return result.first;
    }
    return null;
  }

  /// SQL-aggregated category summary. Returns category, total amount, count, and type breakdown.
  /// Replaces 200-row Dart scan with a single GROUP BY query (<2ms on 10K rows).
  Future<List<Map<String, dynamic>>> getTransactionSummaryByCategory({
    String? startDate,
    String? endDate,
  }) async {
    final db = await database;
    String whereClause = "1=1";
    List<dynamic> whereArgs = [];

    if (startDate != null) {
      whereClause += " AND date >= ?";
      whereArgs.add(
        startDate.length >= 10 ? startDate.substring(0, 10) : startDate,
      );
    }
    if (endDate != null) {
      whereClause += " AND substr(date, 1, 10) <= ?";
      whereArgs.add(endDate.length >= 10 ? endDate.substring(0, 10) : endDate);
    }

    return await db.rawQuery('''
      SELECT
        category,
        SUM(CASE WHEN LOWER(type) IN ('expense', 'debit') THEN amount ELSE 0 END) as total_expense,
        SUM(CASE WHEN LOWER(type) IN ('income', 'credit', 'deposit') THEN amount ELSE 0 END) as total_income,
        COUNT(*) as tx_count
      FROM transactions
      WHERE $whereClause
      GROUP BY category
      ORDER BY total_expense DESC
    ''', whereArgs);
  }

  /// SQL-aggregated monthly trend. Returns month, total expense, total income.
  Future<List<Map<String, dynamic>>> getMonthlyTrend({
    int months = 3,
  }) async {
    final db = await database;
    final cutoff = DateTime.now().subtract(Duration(days: months * 31));
    final cutoffStr =
        '${cutoff.year}-${cutoff.month.toString().padLeft(2, '0')}-01';

    return await db.rawQuery(
      '''
      SELECT
        substr(date, 1, 7) as month,
        SUM(CASE WHEN LOWER(type) IN ('expense', 'debit') THEN amount ELSE 0 END) as total_expense,
        SUM(CASE WHEN LOWER(type) IN ('income', 'credit', 'deposit') THEN amount ELSE 0 END) as total_income
      FROM transactions
      WHERE date >= ?
      GROUP BY substr(date, 1, 7)
      ORDER BY month ASC
    ''',
      [cutoffStr],
    );
  }

  // --- Budgets ---

  Future<int> createBudget(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert(
      'budgets',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateBudget(Map<String, dynamic> row) async {
    final db = await database;
    final category = row['category'];
    return await db.update(
      'budgets',
      row,
      where: 'category = ?',
      whereArgs: [category],
    );
  }

  Future<int> deleteBudget(String category) async {
    final db = await database;
    return await db.delete(
      'budgets',
      where: 'category = ?',
      whereArgs: [category],
    );
  }

  Future<List<Map<String, dynamic>>> getBudgets() async {
    final db = await database;
    final now = DateTime.now();
    // Format YYYY-MM-DD for first day of month (e.g., "2026-02-01")
    final firstDayOfMonth =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-01';

    final nextMonth = DateTime(
      now.year,
      now.month + 1,
      1,
    ).toIso8601String().substring(0, 10);

    // 1. Query configured budgets and join with current month's transactions
    final explicitBudgets = await db.rawQuery(
      '''
      SELECT
        b.category as id,
        b.category,
        b.limit_amount as amount,
        b.period,
        COALESCE(t.spent, 0) as spent_amount
      FROM budgets b
      LEFT JOIN (
        SELECT category, SUM(amount) as spent
        FROM transactions
        WHERE LOWER(type) IN ('expense', 'debit') AND date >= ? AND date < ?
        GROUP BY category
      ) t ON LOWER(b.category) = LOWER(t.category)
    ''',
      [firstDayOfMonth, nextMonth],
    );

    // 2. Fetch any transaction categories spent this month not yet in budgets table
    final unbudgetedSpent = await db.rawQuery(
      '''
      SELECT
        category,
        SUM(amount) as spent
      FROM transactions
      WHERE LOWER(type) IN ('expense', 'debit') AND date >= ? AND date < ?
        AND LOWER(category) NOT IN (SELECT LOWER(category) FROM budgets)
      GROUP BY category
    ''',
      [firstDayOfMonth, nextMonth],
    );

    final List<Map<String, dynamic>> combined = List.from(explicitBudgets);
    for (final row in unbudgetedSpent) {
      final cat = row['category'] as String? ?? 'Other';
      final spent = (row['spent'] as num?)?.toDouble() ?? 0.0;
      final autoLimit = math.max(5000.0, (spent * 1.5).roundToDouble());
      combined.add({
        'id': null,
        'category': cat,
        'amount': autoLimit,
        'period': 'monthly',
        'spent_amount': spent,
        'is_auto': 1,
      });
    }

    return combined;
  }

  /// Generate automated budgets based on historical spending
  /// Analyzes last 3 months of transactions and creates budgets with 20% buffer
  Future<Map<String, dynamic>> generateAutoBudgets({
    double? monthlyIncome,
  }) async {
    final db = await database;

    try {
      // Get spending by category for last 3 months
      final threeMonthsAgo = DateTime.now().subtract(const Duration(days: 90));
      final threeMonthsAgoStr =
          '${threeMonthsAgo.year}-${threeMonthsAgo.month.toString().padLeft(2, '0')}-01';

      final spendingByCategory = await db.rawQuery(
        '''
        SELECT
          category,
          AVG(monthly_total) as avg_monthly_spend,
          COUNT(DISTINCT strftime('%Y-%m', date)) as months_active
        FROM (
          SELECT
            category,
            strftime('%Y-%m', date) as month,
            SUM(amount) as monthly_total
          FROM transactions
          WHERE LOWER(type) IN ('expense', 'debit') AND date >= ?
          GROUP BY category, strftime('%Y-%m', date)
        )
        GROUP BY category
        HAVING avg_monthly_spend > 0
        ORDER BY avg_monthly_spend DESC
      ''',
        [threeMonthsAgoStr],
      );

      if (spendingByCategory.isEmpty) {
        return {
          'success': false,
          'message': 'No spending history found. Add some transactions first.',
          'budgets_created': 0,
        };
      }

      // Calculate total average monthly spending
      double totalMonthlySpend = 0;
      for (final row in spendingByCategory) {
        totalMonthlySpend +=
            (row['avg_monthly_spend'] as num?)?.toDouble() ?? 0;
      }

      // If income is provided, ensure budgets respect 50-30-20 rule
      double budgetMultiplier = 1.2; // 20% buffer by default
      if (monthlyIncome != null && monthlyIncome > 0) {
        final maxSpend =
            monthlyIncome * 0.8; // 80% for needs + wants (20% savings)
        if (totalMonthlySpend * budgetMultiplier > maxSpend) {
          // Scale down budgets to fit within 80% of income
          budgetMultiplier = maxSpend / totalMonthlySpend;
        }
      }

      int budgetsCreated = 0;
      final createdBudgets = <Map<String, dynamic>>[];

      for (final row in spendingByCategory) {
        final category = row['category'] as String;
        final avgSpend = (row['avg_monthly_spend'] as num?)?.toDouble() ?? 0;

        // Calculate budget limit with buffer
        final budgetLimit = (avgSpend * budgetMultiplier).roundToDouble();

        // Skip categories with very small spending
        if (budgetLimit < 100) continue;

        // Insert or replace budget
        await db.insert('budgets', {
          'category': category,
          'limit_amount': budgetLimit,
          'spent_amount': 0.0,
          'period': 'monthly',
        }, conflictAlgorithm: ConflictAlgorithm.replace);

        budgetsCreated++;
        createdBudgets.add({
          'category': category,
          'limit': budgetLimit,
          'avg_spend': avgSpend,
        });
      }

      debugPrint('Auto-generated $budgetsCreated budgets');

      return {
        'success': true,
        'message':
            'Created $budgetsCreated budgets based on your spending history.',
        'budgets_created': budgetsCreated,
        'budgets': createdBudgets,
        'total_monthly_budget': totalMonthlySpend * budgetMultiplier,
      };
    } catch (e) {
      debugPrint('Error generating auto-budgets: $e');
      return {
        'success': false,
        'message': 'Failed to generate budgets: $e',
        'budgets_created': 0,
      };
    }
  }

  // --- Goals ---

  Future<int> createGoal(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert('goals', row);
  }

  Future<int> updateGoal(Map<String, dynamic> row) async {
    final db = await database;
    final id = row['id'];
    return await db.update('goals', row, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteGoal(int id) async {
    final db = await database;
    return await db.delete('goals', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getGoals() async {
    final db = await database;
    return await db.query('goals');
  }

  // --- Family Groups ---

  Future<int> createGroup(
    String name,
    String userId, {
    String? description,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();

    return await db.transaction<int>((txn) async {
      final groupId = await txn.insert('groups', {
        'name': name,
        'description': description,
        'created_by': userId,
        'created_at': now,
      });

      await txn.insert('group_members', {
        'group_id': groupId,
        'user_id': userId,
        'role': 'admin',
        'joined_at': now,
      });

      return groupId;
    });
  }

  Future<List<Map<String, dynamic>>> getUserGroups(String userId) async {
    final db = await database;
    return await db.rawQuery(
      '''
      SELECT
        g.id,
        g.name,
        g.description,
        g.created_by,
        g.created_at,
        gm.role,
        COUNT(gm2.user_id) as member_count
      FROM groups g
      JOIN group_members gm ON g.id = gm.group_id
      LEFT JOIN group_members gm2 ON g.id = gm2.group_id
      WHERE gm.user_id = ?
      GROUP BY g.id, g.name, g.description, g.created_by, g.created_at, gm.role
      ORDER BY g.created_at DESC
    ''',
      [userId],
    );
  }

  Future<List<Map<String, dynamic>>> getGroupMembers(int groupId) async {
    final db = await database;
    return await db.query(
      'group_members',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'joined_at ASC',
    );
  }

  Future<bool> addGroupMember(
    int groupId,
    String userId, {
    String role = 'member',
  }) async {
    final db = await database;
    try {
      await db.insert(
        'group_members',
        {
          'group_id': groupId,
          'user_id': userId,
          'role': role,
          'joined_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      return true;
    } catch (e) {
      debugPrint('Error adding group member: $e');
      return false;
    }
  }

  /// Non-destructive v19 migration. Existing dates become the best available
  /// anchor; an earlier historical due day cannot be reconstructed from v18.
  static Future<void> migrateScheduledPaymentAnchors(
    DatabaseExecutor db,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info(scheduled_payments)');
    if (!columns.any((c) => c['name'] == 'recurrence_anchor_date')) {
      await db.execute(
        'ALTER TABLE scheduled_payments ADD COLUMN recurrence_anchor_date TEXT',
      );
    }
    await db.execute(
      'UPDATE scheduled_payments SET recurrence_anchor_date = due_date WHERE recurrence_anchor_date IS NULL',
    );
  }

  /// Rollover and anchor persistence commit together to avoid date drift.
  Future<Map<String, dynamic>?> markScheduledPaymentPaid(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'scheduled_payments',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isEmpty) return null;
      final row = rows.single;
      if (row['is_active'] != 1) return null;
      final current = ScheduledPaymentDates.parse(row['due_date'].toString());
      if (current == null) {
        throw FormatException('Payment due date is invalid.');
      }
      final anchorText =
          row['recurrence_anchor_date']?.toString() ??
          row['due_date'].toString();
      final anchor = ScheduledPaymentDates.parse(anchorText);
      if (anchor == null) {
        throw FormatException('Payment recurrence date is invalid.');
      }
      final next = ScheduledPaymentDates.next(
        current,
        row['frequency']?.toString() ?? 'monthly',
        anchor,
      );
      final patch = <String, dynamic>{
        'recurrence_anchor_date': anchorText,
        if (next != null) 'due_date': next.toIso8601String().substring(0, 10),
        if (next == null) 'is_active': 0,
      };
      await txn.update(
        'scheduled_payments',
        patch,
        where: 'id = ?',
        whereArgs: [id],
      );
      return {...row, ...patch};
    });
  }

  // --- Scheduled Payments ---

  Future<int> createScheduledPayment(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert('scheduled_payments', {
      ...row,
      'recurrence_anchor_date':
          row['recurrence_anchor_date'] ?? row['due_date'],
    });
  }

  Future<List<Map<String, dynamic>>> getScheduledPayments() async {
    final db = await database;
    return await db.query('scheduled_payments', orderBy: 'due_date ASC');
  }

  Future<int> updateScheduledPayment(Map<String, dynamic> row) async {
    final db = await database;
    final id = row['id'];
    final patch = Map<String, dynamic>.from(row);
    if (patch.containsKey('due_date')) {
      if (ScheduledPaymentDates.parse(patch['due_date'].toString()) == null) {
        throw FormatException('Payment due date is invalid.');
      }
      patch['recurrence_anchor_date'] = patch['due_date'];
    }
    return await db.update(
      'scheduled_payments',
      patch,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteScheduledPayment(int id) async {
    final db = await database;
    return await db.delete(
      'scheduled_payments',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Get current streak data
  Future<Map<String, dynamic>?> getStreak() async {
    final db = await database;
    final result = await db.query(
      'user_streak',
      where: 'id = ?',
      whereArgs: [1],
    );
    if (result.isNotEmpty) return result.first;
    return null;
  }

  /// Update streak - call this when user opens app or performs action
  Future<Map<String, dynamic>> updateStreak() async {
    final db = await database;
    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    // Get current streak data
    final current = await getStreak();

    if (current == null) {
      // Initialize if not exists
      await db.insert('user_streak', {
        'id': 1,
        'current_streak': 1,
        'longest_streak': 1,
        'last_activity_date': todayStr,
        'total_days_active': 1,
      });
      return {'current_streak': 1, 'longest_streak': 1, 'total_days_active': 1};
    }

    final lastActivityStr = current['last_activity_date'] as String?;

    // If already logged today, return current data
    if (lastActivityStr == todayStr) {
      return current;
    }

    int currentStreak = current['current_streak'] as int? ?? 0;
    int longestStreak = current['longest_streak'] as int? ?? 0;
    int totalDays = current['total_days_active'] as int? ?? 0;

    if (lastActivityStr != null) {
      final lastDate = DateTime.tryParse(lastActivityStr);
      if (lastDate != null) {
        final difference = now.difference(lastDate).inDays;

        if (difference == 1) {
          // Consecutive day - increment streak
          currentStreak++;
        } else if (difference > 1) {
          // Streak broken - reset
          currentStreak = 1;
        }
      }
    } else {
      currentStreak = 1;
    }

    // Update longest streak if needed
    if (currentStreak > longestStreak) {
      longestStreak = currentStreak;
    }

    totalDays++;

    await db.update(
      'user_streak',
      {
        'current_streak': currentStreak,
        'longest_streak': longestStreak,
        'last_activity_date': todayStr,
        'total_days_active': totalDays,
      },
      where: 'id = ?',
      whereArgs: [1],
    );

    return {
      'current_streak': currentStreak,
      'longest_streak': longestStreak,
      'total_days_active': totalDays,
    };
  }

  /// Recalculate budgets spending from transactions
  Future<void> recalculateBudgetSpending() async {
    final db = await database;
    await db.transaction(_recalculateBudgetSpending);
  }

  Future<void> _recalculateBudgetSpending(DatabaseExecutor db) async {
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(
      now.year,
      now.month,
      1,
    ).toIso8601String().substring(0, 10);
    final nextMonth = DateTime(
      now.year,
      now.month + 1,
      1,
    ).toIso8601String().substring(0, 10);

    // Get all categories with their monthly spending
    final spending = await db.rawQuery(
      '''
      SELECT category, SUM(amount) as total
      FROM transactions
      WHERE LOWER(type) IN ('expense', 'debit') AND date >= ? AND date < ?
      GROUP BY category
    ''',
      [firstDayOfMonth, nextMonth],
    );

    // Reset all budget spent amounts to 0 first
    await db.rawUpdate('UPDATE budgets SET spent_amount = 0');

    // Group spending by normalized category
    final normalizedSpending = <String, double>{};
    for (var row in spending) {
      final category = row['category'] as String?;
      final total = (row['total'] as num?)?.toDouble() ?? 0;
      if (category != null) {
        final normCat = Categories.normalize(category);
        normalizedSpending[normCat] =
            (normalizedSpending[normCat] ?? 0) + total;
      }
    }

    // Update each budget based on normalized categories
    final budgets = await db.query('budgets');
    for (var b in budgets) {
      final bCat = b['category'] as String?;
      if (bCat != null) {
        final bNormCat = Categories.normalize(bCat);
        final spent = normalizedSpending[bNormCat] ?? 0.0;
        await db.update(
          'budgets',
          {'spent_amount': spent},
          where: 'category = ?',
          whereArgs: [b['category']],
        );
      }
    }

    debugPrint(
      'Budget spending recalculated for ${spending.length} categories',
    );
  }

  // --- Brainstorming Sessions CRUD ---

  Future<int> createBrainstormSession(
    String title, {
    String persona = 'neutral',
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return await db.insert('brainstorm_sessions', {
      'title': title,
      'persona': persona,
      'created_at': now,
      'updated_at': now,
      'is_archived': 0,
    });
  }

  Future<List<Map<String, dynamic>>> getBrainstormSessions({
    bool includeArchived = false,
  }) async {
    final db = await database;
    final whereClause = includeArchived ? null : 'is_archived = ?';
    final whereArgs = includeArchived ? null : [0];
    return await db.query(
      'brainstorm_sessions',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'updated_at DESC',
    );
  }

  Future<Map<String, dynamic>?> getBrainstormSession(int sessionId) async {
    final db = await database;
    final results = await db.query(
      'brainstorm_sessions',
      where: 'id = ?',
      whereArgs: [sessionId],
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<void> updateBrainstormSession(
    int sessionId, {
    String? title,
    String? persona,
  }) async {
    final db = await database;
    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (title != null) updates['title'] = title;
    if (persona != null) updates['persona'] = persona;

    await db.update(
      'brainstorm_sessions',
      updates,
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> archiveBrainstormSession(int sessionId) async {
    final db = await database;
    await db.update(
      'brainstorm_sessions',
      {'is_archived': 1, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> deleteBrainstormSession(int sessionId) async {
    final db = await database;
    // Foreign key constraints will cascade delete messages and canvas items
    await db.delete(
      'brainstorm_sessions',
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  // --- Brainstorming Messages CRUD ---

  Future<int> addBrainstormMessage({
    required int sessionId,
    required String role,
    required String content,
    String? persona,
    bool isCritique = false,
  }) async {
    final db = await database;
    final messageId = await db.insert('brainstorm_messages', {
      'session_id': sessionId,
      'role': role,
      'content': content,
      'persona': persona,
      'is_critique': isCritique ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
    });

    // Update session's updated_at timestamp
    await db.update(
      'brainstorm_sessions',
      {'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [sessionId],
    );

    return messageId;
  }

  Future<List<Map<String, dynamic>>> getBrainstormMessages(
    int sessionId,
  ) async {
    final db = await database;
    return await db.query(
      'brainstorm_messages',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'created_at ASC',
    );
  }

  Future<void> deleteBrainstormMessage(int messageId) async {
    final db = await database;
    await db.delete(
      'brainstorm_messages',
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  Future<void> clearBrainstormMessages(int sessionId) async {
    final db = await database;
    await db.delete(
      'brainstorm_messages',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );
  }

  /// Permanently erase all local user tables (transactions, budgets, goals, chats, settings)
  /// in a strict transactional operation.
  /// Remove all ledger rows atomically, children before parents. Never drops
  /// schemas or keys, so failures can be retried without losing access.
  Future<void> clearAllData() => _maintain(() async {
    final db = await database;
    await db.execute('PRAGMA secure_delete=ON');
    await db.transaction((txn) async {
      await txn.execute('PRAGMA defer_foreign_keys=ON');
      final tables = await txn.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata'",
      );
      for (final table in tables) {
        final name = (table['name'] as String).replaceAll('"', '""');
        await txn.execute('DELETE FROM "$name"');
      }
    });
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    await db.execute('VACUUM');
  });

  Future<Map<String, dynamic>> exportLocalData() async {
    final db = await database;
    return db.transaction((txn) async {
      final result = <String, dynamic>{
        'format_version': 1,
        'export_date': DateTime.now().toUtc().toIso8601String(),
      };
      final tables = await txn.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT IN ('android_metadata', 'embedding_cache', 'embeddings', 'vector_index_meta')",
      );
      for (final table in tables) {
        final name = table['name'] as String;
        result[name] = await txn.query(name);
      }
      return result;
    });
  }

  // --- Brainstorming Canvas Items CRUD ---

  Future<int> addCanvasItem({
    required int sessionId,
    required String title,
    required String content,
    String category = 'idea',
    double positionX = 0,
    double positionY = 0,
    int? colorHex,
  }) async {
    final db = await database;
    return await db.insert('brainstorm_canvas_items', {
      'session_id': sessionId,
      'title': title,
      'content': content,
      'category': category,
      'position_x': positionX,
      'position_y': positionY,
      'color_hex': colorHex,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getCanvasItems(int sessionId) async {
    final db = await database;
    return await db.query(
      'brainstorm_canvas_items',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'created_at DESC',
    );
  }

  Future<void> updateCanvasItem(
    int itemId, {
    String? title,
    String? content,
    String? category,
    double? positionX,
    double? positionY,
    int? colorHex,
  }) async {
    final db = await database;
    final updates = <String, dynamic>{};
    if (title != null) updates['title'] = title;
    if (content != null) updates['content'] = content;
    if (category != null) updates['category'] = category;
    if (positionX != null) updates['position_x'] = positionX;
    if (positionY != null) updates['position_y'] = positionY;
    if (colorHex != null) updates['color_hex'] = colorHex;

    if (updates.isNotEmpty) {
      await db.update(
        'brainstorm_canvas_items',
        updates,
        where: 'id = ?',
        whereArgs: [itemId],
      );
    }
  }

  Future<void> deleteCanvasItem(int itemId) async {
    final db = await database;
    await db.delete(
      'brainstorm_canvas_items',
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  // --- UPI Contact Mapping ---

  String _normalizeUpiKey(String upiId) {
    return upiId.trim().toLowerCase();
  }

  Future<void> upsertUpiContactMapping({
    required String upiId,
    required String contactName,
    String source = 'manual',
  }) async {
    final cleanedUpi = upiId.trim();
    final cleanedName = contactName.trim();
    if (cleanedUpi.isEmpty || cleanedName.isEmpty) return;

    final now = DateTime.now().toIso8601String();
    final db = await database;
    await db.insert(
      'upi_contact_mappings',
      {
        'upi_id': cleanedUpi,
        'upi_key': _normalizeUpiKey(cleanedUpi),
        'contact_name': cleanedName,
        'source': source,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getUpiContactMapping(String upiId) async {
    final key = _normalizeUpiKey(upiId);
    if (key.isEmpty) return null;
    final db = await database;
    final rows = await db.query(
      'upi_contact_mappings',
      where: 'upi_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final value = rows.first['contact_name']?.toString().trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  Future<void> close() => _maintain(() async {
    final db = _database ?? await _opening;
    await db?.close();
    _database = null;
    _opening = null;
  });

  // --- General Chat Sessions CRUD ---

  Future<int> createChatSession(String title) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return await db.insert('chat_sessions', {
      'title': title,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, dynamic>>> getChatSessions() async {
    final db = await database;
    return await db.query(
      'chat_sessions',
      orderBy: 'updated_at DESC',
    );
  }

  Future<int> deleteChatSession(int sessionId) async {
    final db = await database;
    return await db.delete(
      'chat_sessions',
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<int> renameChatSession(int sessionId, String newTitle) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return await db.update(
      'chat_sessions',
      {
        'title': newTitle,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<int> insertChatMessage(int sessionId, Map<String, dynamic> row) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();

    // Ensure updated_at is refreshed on session
    await db.update(
      'chat_sessions',
      {'updated_at': now},
      where: 'id = ?',
      whereArgs: [sessionId],
    );

    return await db.insert('chat_messages', {
      'session_id': sessionId,
      'role': row['role'] ?? 'user',
      'content': row['content'] ?? '',
      'timestamp': row['timestamp'] ?? now,
      'action_type': row['action_type'],
      'action_data': row['action_data'] != null
          ? jsonEncode(row['action_data'])
          : null,
      'is_error': (row['is_error'] == true || row['is_error'] == 1) ? 1 : 0,
      'thinking': row['thinking'],
    });
  }

  Future<List<Map<String, dynamic>>> getChatMessages(int sessionId) async {
    final db = await database;
    return await db.query(
      'chat_messages',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'timestamp ASC',
    );
  }

  Future<void> clearChatMessages(int sessionId) async {
    final db = await database;
    await db.delete(
      'chat_messages',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );
  }

  /// Search past messages in a chat session for relevant context matching words in the current query.
  /// Used for offline keyword-based RAG over chat history.
  Future<List<Map<String, dynamic>>> searchRelevantChatMessages(
    int sessionId,
    String query, {
    int limit = 5,
  }) async {
    try {
      final db = await database;
      // Extract keywords (length > 3 to ignore common short words/stopwords)
      final stopWords = {
        'what',
        'with',
        'your',
        'about',
        'from',
        'this',
        'that',
        'then',
        'them',
        'have',
        'were',
        'here',
        'there',
        'they',
      };
      final words = query
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .map((w) => w.replaceAll(RegExp(r'[^\w]'), ''))
          .where((w) => w.length > 3 && !stopWords.contains(w))
          .toList();

      if (words.isEmpty) return [];

      final List<String> conditions = [];
      final List<dynamic> args = [sessionId];

      for (final word in words) {
        final escapedWord = word.replaceAll('%', '\\%').replaceAll('_', '\\_');
        conditions.add("LOWER(content) LIKE ?");
        args.add("%$escapedWord%");
      }

      final whereClause = "session_id = ? AND (${conditions.join(' OR ')})";

      return await db.query(
        'chat_messages',
        where: whereClause,
        whereArgs: args,
        limit: limit,
        orderBy: 'timestamp DESC',
      );
    } catch (e) {
      debugPrint('[DatabaseHelper] searchRelevantChatMessages error: $e');
      return [];
    }
  }

  // --- Vault Folders & Items CRUD ---

  Future<int> insertVaultFolder(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert('vault_folders', row);
  }

  Future<List<Map<String, dynamic>>> getVaultFolders() async {
    final db = await database;
    return await db.query('vault_folders', orderBy: 'created_at DESC');
  }

  Future<int> deleteVaultFolder(int id) async {
    final db = await database;
    return await db.delete(
      'vault_folders',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateVaultFolder(
    int id,
    String name,
    String? description,
  ) async {
    final db = await database;
    return await db.update(
      'vault_folders',
      {
        'name': name,
        'description': description,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> insertVaultItem(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert('vault_items', row);
  }

  Future<Map<String, dynamic>?> getVaultItemById(int id) async {
    final db = await database;
    final results = await db.query(
      'vault_items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<List<Map<String, dynamic>>> getVaultItems(int folderId) async {
    final db = await database;
    return await db.query(
      'vault_items',
      where: 'folder_id = ?',
      whereArgs: [folderId],
      orderBy: 'created_at DESC',
    );
  }

  Future<int> deleteVaultItem(int id) async {
    final db = await database;
    return await db.delete(
      'vault_items',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateVaultItemReimbursement(int id, int isReimbursed) async {
    final db = await database;
    return await db.update(
      'vault_items',
      {'is_reimbursed': isReimbursed},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateVaultItem(int id, Map<String, dynamic> row) async {
    final db = await database;
    return await db.update(
      'vault_items',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> linkVaultItemToTransaction(int itemId, int? txId) async {
    final db = await database;
    return await db.update(
      'vault_items',
      {'tx_id': txId},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  Future<List<Map<String, dynamic>>> searchMatchingTransactions({
    required double amount,
    String? date,
    String? vendor,
  }) async {
    final db = await database;

    // We match transactions:
    // 1. Where amount is within 5% of the receipt amount (to allow for small differences or tips)
    final lowAmount = amount * 0.95;
    final highAmount = amount * 1.05;

    String queryStr =
        'SELECT * FROM transactions WHERE amount >= ? AND amount <= ?';
    List<dynamic> args = [lowAmount, highAmount];

    return await db.rawQuery('$queryStr ORDER BY date DESC LIMIT 10', args);
  }

  // --- Split & Khata CRUD ---

  Future<int> insertSplitGroup(Map<String, dynamic> row) async {
    final db = await database;
    await _ensureTablesExist(db);
    return await db.insert('split_groups', row);
  }

  Future<List<Map<String, dynamic>>> getSplitGroups() async {
    final db = await database;
    await _ensureTablesExist(db);
    return await db.query('split_groups', orderBy: 'id DESC');
  }

  Future<int> deleteSplitGroup(int id) async {
    final db = await database;
    await db.delete('split_expenses', where: 'group_id = ?', whereArgs: [id]);
    await db.delete('split_members', where: 'group_id = ?', whereArgs: [id]);
    return await db.delete('split_groups', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertSplitExpense(Map<String, dynamic> row) async {
    final db = await database;
    await _ensureTablesExist(db);
    return await db.insert('split_expenses', row);
  }

  Future<List<Map<String, dynamic>>> getSplitExpenses(int groupId) async {
    final db = await database;
    await _ensureTablesExist(db);
    return await db.query(
      'split_expenses',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'id DESC',
    );
  }

  Future<int> insertKhataEntry(Map<String, dynamic> row) async {
    final db = await database;
    await _ensureTablesExist(db);
    return await db.insert('khata_entries', row);
  }

  Future<List<Map<String, dynamic>>> getKhataEntries() async {
    final db = await database;
    await _ensureTablesExist(db);
    return await db.query('khata_entries', orderBy: 'id DESC');
  }

  Future<int> updateKhataSettledStatus(int id, int isSettled) async {
    final db = await database;
    return await db.update(
      'khata_entries',
      {'is_settled': isSettled},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteKhataEntry(int id) async {
    final db = await database;
    await db.delete(
      'khata_settlements',
      where: 'khata_id = ?',
      whereArgs: [id],
    );
    return await db.delete('khata_entries', where: 'id = ?', whereArgs: [id]);
  }
}

/// Global instance
final databaseHelper = DatabaseHelper();
