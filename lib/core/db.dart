// lib/core/db.dart
//import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class AppDb {
  static final AppDb _i = AppDb._internal();
  AppDb._internal();
  factory AppDb() => _i;

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, 'billiards.db');

    final database = await openDatabase(
      dbPath,
      version: 3,
      onConfigure: (d) async {
        // OK with execute (no rows returned)
        await d.execute('PRAGMA foreign_keys = ON');

        // MUST use rawQuery here (returns a row); no semicolon.
        try {
          await d.rawQuery('PRAGMA journal_mode=WAL');
        } catch (_) {
          // Fallback if needed (very rare)
          await d.rawQuery('PRAGMA journal_mode=DELETE');
        }

        // OK with execute
        await d.execute('PRAGMA synchronous = NORMAL');
      },
      onCreate: (d, v) async {
        await _runMultiStatement(d, schemaV1);
      },
      onUpgrade: (d, oldV, newV) async {
        if (oldV < 2) {
          // --- MIGRATE payments to allow multiple rows per session ---
          await d.execute('BEGIN TRANSACTION');
          try {
            await d.execute('''
              CREATE TABLE IF NOT EXISTS payments_new (
                id             TEXT PRIMARY KEY,
                session_id     TEXT NOT NULL,
                method         TEXT NOT NULL CHECK (method IN ('cash','card','upi','other')),
                status         TEXT NOT NULL DEFAULT 'paid' CHECK (status IN ('paid','pending','failed','refunded')),
                amount_aed     REAL NOT NULL CHECK (amount_aed >= 0),
                paid_at        INTEGER NOT NULL,
                reference      TEXT,
                staff_user_id  TEXT NOT NULL,
                created_at     INTEGER NOT NULL,
                updated_at     INTEGER NOT NULL,
                FOREIGN KEY (session_id)    REFERENCES sessions(id) ON DELETE RESTRICT,
                FOREIGN KEY (staff_user_id) REFERENCES users(id)    ON DELETE RESTRICT
              )
            ''');

            // Copy old data (if any)
            // Old table had at most 1 row per session; safe to copy as-is
            await d.execute('''
              INSERT INTO payments_new
              (id, session_id, method, status, amount_aed, paid_at, reference, staff_user_id, created_at, updated_at)
              SELECT id, session_id, method, status, amount_aed, paid_at, reference, staff_user_id, created_at, updated_at
              FROM payments
            ''');

            await d.execute('DROP TABLE payments');
            await d.execute('ALTER TABLE payments_new RENAME TO payments');

            // Helpful indexes
            await d.execute('CREATE INDEX IF NOT EXISTS idx_payments_session ON payments(session_id)');
            await d.execute('CREATE INDEX IF NOT EXISTS idx_payments_paidat  ON payments(paid_at DESC)');
            await d.execute('CREATE INDEX IF NOT EXISTS idx_payments_status  ON payments(status)');

            await d.execute('COMMIT');
          } catch (e) {
            await d.execute('ROLLBACK');
            rethrow;
          }
        }

        if (oldV < 3) {
          // --- ADD customers + menu + session_items + customer_id on sessions ---
          await d.execute('BEGIN TRANSACTION');
          try {
            // Add customer_id column to sessions (nullable)
            await d.execute('ALTER TABLE sessions ADD COLUMN customer_id TEXT;');

            // CUSTOMERS
            await d.execute('''
              CREATE TABLE IF NOT EXISTS customers (
                id            TEXT PRIMARY KEY,
                name          TEXT NOT NULL,
                phone         TEXT,
                email         TEXT,
                notes         TEXT,
                created_at    INTEGER NOT NULL,
                updated_at    INTEGER NOT NULL
              );
            ''');
            await d.execute('CREATE INDEX IF NOT EXISTS idx_customers_name ON customers(name);');

            // MENU CATEGORIES
            await d.execute('''
              CREATE TABLE IF NOT EXISTS menu_categories (
                id            TEXT PRIMARY KEY,
                name          TEXT NOT NULL,
                sort_order    INTEGER NOT NULL DEFAULT 0,
                created_at    INTEGER NOT NULL,
                updated_at    INTEGER NOT NULL
              );
            ''');

            // MENU ITEMS
            await d.execute('''
              CREATE TABLE IF NOT EXISTS menu_items (
                id              TEXT PRIMARY KEY,
                category_id     TEXT,
                name            TEXT NOT NULL,
                sku             TEXT,
                type            TEXT NOT NULL DEFAULT 'other' CHECK (type IN ('game','food','drink','other')),
                price_aed       REAL NOT NULL CHECK (price_aed >= 0),
                is_active       INTEGER NOT NULL DEFAULT 1,
                created_at      INTEGER NOT NULL,
                updated_at      INTEGER NOT NULL
              );
            ''');

            // SESSION ITEMS
            await d.execute('''
              CREATE TABLE IF NOT EXISTS session_items (
                id              TEXT PRIMARY KEY,
                session_id      TEXT NOT NULL,
                menu_item_id    TEXT NOT NULL,
                qty             REAL NOT NULL DEFAULT 1 CHECK (qty > 0),
                unit_price_aed  REAL NOT NULL CHECK (unit_price_aed >= 0),
                line_total_aed  REAL NOT NULL CHECK (line_total_aed >= 0),
                created_at      INTEGER NOT NULL,
                updated_at      INTEGER NOT NULL
              );
            ''');

            await d.execute('CREATE INDEX IF NOT EXISTS idx_session_items_session ON session_items(session_id);');

            await d.execute('COMMIT');
          } catch (e) {
            await d.execute('ROLLBACK');
            rethrow;
          }
        }
      },
    );

    return database;
  }

  Future<void> _runMultiStatement(Database d, String sql) async {
    final lines = sql.split('\n');

    final buf = StringBuffer();
    bool inTrigger = false; // inside CREATE TRIGGER ... BEGIN ... END;

    Future<void> _exec(String statement) async {
      final s = statement.trim();
      if (s.isEmpty) return;
      final lower = s.toLowerCase();

      // Some PRAGMAs (like journal_mode) return rows → use rawQuery
      if (lower.startsWith('pragma journal_mode')) {
        await d.rawQuery(s.replaceAll(';', '')); // no semicolon for rawQuery
        return;
      }
      await d.execute(s.endsWith(';') ? s : '$s;');
    }

    for (var raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('--')) continue; // skip comments

      // Detect start of a trigger block
      if (!inTrigger && line.toLowerCase().startsWith('create trigger')) {
        inTrigger = true;
      }

      buf.writeln(line);

      if (inTrigger) {
        // A trigger ends only when we hit a line containing END;
        if (line.toLowerCase().endsWith('end;') || line.toLowerCase() == 'end;') {
          await _exec(buf.toString());
          buf.clear();
          inTrigger = false;
        }
      } else {
        // Normal statement: execute when we hit a semicolon terminator
        if (line.endsWith(';')) {
          await _exec(buf.toString());
          buf.clear();
        }
      }
    }

    // Flush any remaining buffer (in case last stmt lacks trailing newline)
    if (buf.isNotEmpty) {
      await _exec(buf.toString());
    }
  }
}

/// SINGLE-SHOP SCHEMA (embedded)
/// Note: we DO NOT seed an admin user here. We'll create it at runtime in AuthService.ensureAdminSeed().
const String schemaV1 = r"""

/* SETTINGS (single row id=1) */
CREATE TABLE IF NOT EXISTS settings (
  id                INTEGER PRIMARY KEY CHECK (id = 1),
  currency_code     TEXT NOT NULL DEFAULT 'AED',
  timezone          TEXT NOT NULL DEFAULT 'Asia/Dubai',
  tax_percent       REAL NOT NULL DEFAULT 0.0,
  rounding_rule     TEXT NOT NULL DEFAULT 'none' CHECK (rounding_rule IN ('none','nearest_0_25','nearest_0_5','nearest_1_0')),
  default_presets   TEXT NOT NULL DEFAULT '30,60,90',
  overdue_grace_min INTEGER NOT NULL DEFAULT 5,
  created_at        INTEGER NOT NULL,
  updated_at        INTEGER NOT NULL
);
CREATE TRIGGER IF NOT EXISTS trg_settings_updated_at
AFTER UPDATE ON settings
FOR EACH ROW BEGIN
  UPDATE settings SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = 1;
END;

/* USERS */
CREATE TABLE IF NOT EXISTS users (
  id             TEXT PRIMARY KEY,
  full_name      TEXT NOT NULL,
  email          TEXT NOT NULL UNIQUE,
  password_hash  TEXT NOT NULL,
  role           TEXT NOT NULL CHECK (role IN ('Admin','Manager','Staff')),
  status         TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','disabled')),
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_users_status ON users(status);
CREATE TRIGGER IF NOT EXISTS trg_users_updated_at
AFTER UPDATE ON users
FOR EACH ROW BEGIN
  UPDATE users SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = NEW.id;
END;

/* CUSTOMERS */
CREATE TABLE IF NOT EXISTS customers (
  id            TEXT PRIMARY KEY,
  name          TEXT NOT NULL,
  phone         TEXT,
  email         TEXT,
  notes         TEXT,
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_customers_name ON customers(name);

/* DEVICES (optional metadata for ESP32/IoT Hub) */
CREATE TABLE IF NOT EXISTS devices (
  id                 TEXT PRIMARY KEY,
  name               TEXT NOT NULL,
  device_identifier  TEXT NOT NULL UNIQUE,
  iothub_host        TEXT,
  last_seen          INTEGER,
  firmware_version   TEXT,
  created_at         INTEGER NOT NULL,
  updated_at         INTEGER NOT NULL
);
CREATE TRIGGER IF NOT EXISTS trg_devices_updated_at
AFTER UPDATE ON devices
FOR EACH ROW BEGIN
  UPDATE devices SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = NEW.id;
END;

/* BILLIARD TABLES */
CREATE TABLE IF NOT EXISTS tables (
  id             TEXT PRIMARY KEY,
  table_number   INTEGER NOT NULL,
  name           TEXT,
  status         TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','maintenance','retired')),
  relay_channel  INTEGER NOT NULL CHECK (relay_channel BETWEEN 1 AND 64),
  base_rate_aed  REAL NOT NULL DEFAULT 0,
  notes          TEXT,
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL,
  UNIQUE (table_number),
  UNIQUE (relay_channel)
);
CREATE INDEX IF NOT EXISTS idx_tables_active ON tables(status);
CREATE TRIGGER IF NOT EXISTS trg_tables_updated_at
AFTER UPDATE ON tables
FOR EACH ROW BEGIN
  UPDATE tables SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = NEW.id;
END;

/* PRICING RULES (optional) */
CREATE TABLE IF NOT EXISTS pricing_rules (
  id            TEXT PRIMARY KEY,
  table_id      TEXT,
  name          TEXT NOT NULL,
  days_mask     INTEGER,      -- Sun=1<<0 .. Sat=1<<6
  start_min     INTEGER,      -- minutes from 00:00
  end_min       INTEGER,
  rate_aed      REAL,
  discount_pct  REAL,
  active        INTEGER NOT NULL DEFAULT 1,
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL,
  FOREIGN KEY (table_id) REFERENCES tables(id) ON DELETE CASCADE,
  CHECK (rate_aed IS NOT NULL OR discount_pct IS NOT NULL),
  CHECK (discount_pct IS NULL OR (discount_pct >= 0 AND discount_pct <= 100))
);
CREATE INDEX IF NOT EXISTS idx_pricing_active ON pricing_rules(active);
CREATE INDEX IF NOT EXISTS idx_pricing_table ON pricing_rules(table_id, active);
CREATE TRIGGER IF NOT EXISTS trg_pricing_updated_at
AFTER UPDATE ON pricing_rules
FOR EACH ROW BEGIN
  UPDATE pricing_rules SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = NEW.id;
END;

/* MENU CATEGORIES */
CREATE TABLE IF NOT EXISTS menu_categories (
  id            TEXT PRIMARY KEY,
  name          TEXT NOT NULL,
  sort_order    INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);

/* MENU ITEMS */
CREATE TABLE IF NOT EXISTS menu_items (
  id              TEXT PRIMARY KEY,
  category_id     TEXT,
  name            TEXT NOT NULL,
  sku             TEXT,
  type            TEXT NOT NULL DEFAULT 'other' CHECK (type IN ('game','food','drink','other')),
  price_aed       REAL NOT NULL CHECK (price_aed >= 0),
  is_active       INTEGER NOT NULL DEFAULT 1,
  created_at      INTEGER NOT NULL,
  updated_at      INTEGER NOT NULL
);

/* SESSIONS */
CREATE TABLE IF NOT EXISTS sessions (
  id               TEXT PRIMARY KEY,
  table_id         TEXT NOT NULL,
  staff_user_id    TEXT NOT NULL,
  status           TEXT NOT NULL DEFAULT 'running' CHECK (status IN ('running','ended','paid','overdue')),
  started_at       INTEGER NOT NULL,
  ended_at         INTEGER,
  rate_aed_per_hr  REAL NOT NULL,
  subtotal_aed     REAL,
  total_aed        REAL,
  customer_id      TEXT,
  notes            TEXT,
  created_at       INTEGER NOT NULL,
  updated_at       INTEGER NOT NULL,
  FOREIGN KEY (table_id)      REFERENCES tables(id) ON DELETE CASCADE,
  FOREIGN KEY (staff_user_id) REFERENCES users(id)  ON DELETE RESTRICT
);
CREATE INDEX IF NOT EXISTS idx_sessions_active ON sessions(status);
CREATE INDEX IF NOT EXISTS idx_sessions_table_time ON sessions(table_id, started_at DESC);
CREATE TRIGGER IF NOT EXISTS trg_sessions_updated_at
AFTER UPDATE ON sessions
FOR EACH ROW BEGIN
  UPDATE sessions SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = NEW.id;
END;

/* SESSION ITEMS */
CREATE TABLE IF NOT EXISTS session_items (
  id              TEXT PRIMARY KEY,
  session_id      TEXT NOT NULL,
  menu_item_id    TEXT NOT NULL,
  qty             REAL NOT NULL DEFAULT 1 CHECK (qty > 0),
  unit_price_aed  REAL NOT NULL CHECK (unit_price_aed >= 0),
  line_total_aed  REAL NOT NULL CHECK (line_total_aed >= 0),
  created_at      INTEGER NOT NULL,
  updated_at      INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_session_items_session ON session_items(session_id);

/* PAYMENTS */
CREATE TABLE IF NOT EXISTS payments (
  id             TEXT PRIMARY KEY,
  session_id     TEXT NOT NULL,
  method         TEXT NOT NULL CHECK (method IN ('cash','card','upi','other')),
  status         TEXT NOT NULL DEFAULT 'paid' CHECK (status IN ('paid','pending','failed','refunded')),
  amount_aed     REAL NOT NULL,
  paid_at        INTEGER NOT NULL,
  reference      TEXT,
  staff_user_id  TEXT NOT NULL,
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL,
  FOREIGN KEY (session_id)    REFERENCES sessions(id) ON DELETE RESTRICT,
  FOREIGN KEY (staff_user_id) REFERENCES users(id)    ON DELETE RESTRICT
);
CREATE INDEX IF NOT EXISTS idx_payments_session ON payments(session_id);
CREATE INDEX IF NOT EXISTS idx_payments_paidat  ON payments(paid_at DESC);
CREATE INDEX IF NOT EXISTS idx_payments_status  ON payments(status);
CREATE TRIGGER IF NOT EXISTS trg_payments_updated_at
AFTER UPDATE ON payments
FOR EACH ROW BEGIN
  UPDATE payments SET updated_at = CAST(strftime('%s','now') AS INTEGER)*1000 WHERE id = NEW.id;
END;

/* AUDIT LOG */
CREATE TABLE IF NOT EXISTS audit_log (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  occurred_at   INTEGER NOT NULL,
  actor_user_id TEXT,
  entity        TEXT NOT NULL,
  entity_id     TEXT,
  action        TEXT NOT NULL,
  details_json  TEXT,
  FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS idx_audit_time ON audit_log(occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_log(entity, entity_id);

/* VIEWS */
CREATE VIEW IF NOT EXISTS v_active_sessions AS
SELECT
  s.id AS session_id,
  s.table_id,
  s.staff_user_id,
  s.status,
  s.started_at,
  s.ended_at,
  s.rate_aed_per_hr,
  CAST(((strftime('%s','now')*1000 - s.started_at + 59999) / 60000) AS INTEGER) AS minutes_elapsed,
  ROUND((((strftime('%s','now')*1000 - s.started_at) / 3600000.0) * s.rate_aed_per_hr), 2) AS estimated_subtotal_aed
FROM sessions s
WHERE s.status IN ('running','overdue');

/* MINIMAL SEED (settings + two tables) */
INSERT OR IGNORE INTO settings (id, currency_code, timezone, tax_percent, rounding_rule, default_presets, overdue_grace_min, created_at, updated_at)
VALUES (1, 'AED', 'Asia/Dubai', 0.0, 'none', '30,60,90', 5,
        CAST(strftime('%s','now') AS INTEGER)*1000,
        CAST(strftime('%s','now') AS INTEGER)*1000);

INSERT OR IGNORE INTO tables (id, table_number, name, status, relay_channel, base_rate_aed, created_at, updated_at)
VALUES 
('t-01', 1, 'Table 1', 'active', 1, 25.00, CAST(strftime('%s','now') AS INTEGER)*1000, CAST(strftime('%s','now') AS INTEGER)*1000),
('t-02', 2, 'Table 2', 'active', 2, 25.00, CAST(strftime('%s','now') AS INTEGER)*1000, CAST(strftime('%s','now') AS INTEGER)*1000);
""";
