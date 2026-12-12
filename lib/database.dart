import 'package:arkham_decks/arkham_card.dart';
import 'package:arkham_decks/cycles.dart';
import 'package:arkham_decks/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter/services.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._instance();
  static Database? _database;
  static final Set<String> _traits = {};

  static const _userMigrations = [
    [
      '''CREATE TABLE decks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      investigator_code TEXT,
      selections TEXT
    )''',
      '''CREATE TABLE deck_cards (
      deck_id INTEGER NOT NULL,
      card_code TEXT NOT NULL,
      count INTEGER NOT NULL,
      side_deck BOOLEAN NOT NULL,
      FOREIGN KEY(deck_id) REFERENCES decks(id),
      PRIMARY KEY(deck_id, card_code, side_deck)
    )''',
      'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    ],
    [
      'ALTER TABLE decks ADD COLUMN previous_deck INTEGER',
      'ALTER TABLE decks ADD COLUMN next_deck INTEGER',
      'ALTER TABLE decks ADD COLUMN xp INTEGER',
      'ALTER TABLE decks ADD COLUMN xp_adjustment INTEGER',
      'ALTER TABLE decks ADD COLUMN xp_spent INTEGER',
    ],
    [
      'ALTER TABLE decks ADD COLUMN alternate_front TEXT',
      'ALTER TABLE decks ADD COLUMN alternate_back TEXT',
    ],
    ['ALTER TABLE decks ADD COLUMN card_pool TEXT'],
    [
      'ALTER TABLE decks ADD COLUMN physical_trauma INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE decks ADD COLUMN mental_trauma INTEGER NOT NULL DEFAULT 0',
    ],
    ['ALTER TABLE decks ADD COLUMN exiles TEXT'],
    ['ALTER TABLE decks ADD COLUMN taboo TEXT'],
  ];

  DatabaseHelper._instance();

  Future<Database> get db async {
    _database ??= await initDb();
    return _database!;
  }

  @visibleForTesting
  static set database(Database db) => _database = db;

  Set<String> get traitsSet {
    return _traits;
  }

  Future<Database> initDb() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final db = await open(
      await getDatabasesPath(),
      await rootBundle.load(url.join("assets", "db", "app.db")),
    );

    // initialize traits
    final nonUniqueTraits = await db.rawQuery(
      'SELECT DISTINCT traits FROM cards',
    );

    for (final row in nonUniqueTraits) {
      final traitsString = row['traits'] as String?;
      if (traitsString == null || traitsString.isEmpty) {
        continue;
      }

      _traits.addAll(
        traitsString
            .replaceAll('.', '')
            .split(' ')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty),
      );
    }

    // initialize cycles
    final cycles = await db.query('cycles');
    final packs = await db.query('packs');
    Cycle.initValues(cycles, packs);

    TabooClause.initValues(await db.query('taboos', orderBy: 'code'));
    Settings.instance.initValues(await db.query('settings'));

    return db;
  }

  @visibleForTesting
  static Future<Database> open(String directory, ByteData bundled) async {
    final cardsPath = join(directory, "working_cards.db");
    final userPath = join(directory, "user.db");

    try {
      await Directory(directory).create(recursive: true);
    } catch (_) {}

    var created = false;
    final userDb = await openDatabase(
      userPath,
      version: _userMigrations.length,
      onCreate: (db, version) {
        created = true;
        return _migrateUser(db, 0, version);
      },
      onUpgrade: _migrateUser,
    );
    if (created) {
      await _migrateLegacyDecks(userDb, cardsPath);
    }
    await userDb.close();

    if (kDebugMode || !await _isCurrent(cardsPath, bundled)) {
      await deleteDatabase(cardsPath);
      await File(cardsPath).writeAsBytes(
        bundled.buffer.asUint8List(
          bundled.offsetInBytes,
          bundled.lengthInBytes,
        ),
        flush: true,
      );
    }

    final db = await openDatabase(cardsPath);
    await db.execute('ATTACH DATABASE ? AS user', [userPath]);
    return db;
  }

  static Future<void> _migrateUser(Database db, int from, int to) async {
    for (final statement in _userMigrations
        .sublist(from, to)
        .expand((s) => s)) {
      await db.execute(statement);
    }
  }

  // user_version lives at byte 60 of the sqlite header
  static Future<bool> _isCurrent(String path, ByteData bundled) async {
    if (!await File(path).exists()) return false;

    final file = await File(path).open();
    final header = await file.read(64);
    await file.close();

    return header.length == 64 &&
        ByteData.sublistView(header).getUint32(60) == bundled.getUint32(60);
  }

  // TODO: drop once every install has run it, decks used to live in working_cards.db
  static Future<void> _migrateLegacyDecks(Database userDb, String path) async {
    if (!await File(path).exists()) return;

    await userDb.execute('ATTACH DATABASE ? AS legacy', [path]);
    final legacyColumns =
        (await userDb.rawQuery(
          'PRAGMA legacy.table_info(decks)',
        )).map((row) => row['name']).toSet();

    if (legacyColumns.isNotEmpty) {
      final columns = [
        'id',
        'name',
        'investigator_code',
        'selections',
      ].where(legacyColumns.contains).join(', ');

      await userDb.execute(
        'INSERT INTO main.decks ($columns) SELECT $columns FROM legacy.decks',
      );
      await userDb.execute(
        'INSERT INTO main.deck_cards SELECT deck_id, card_code, count, side_deck '
        'FROM legacy.deck_cards',
      );
    }

    await userDb.execute('DETACH DATABASE legacy');
  }
}
