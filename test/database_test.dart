import 'dart:io';
import 'dart:typed_data';

import 'package:arkham_decks/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late ByteData bundled;
  late Directory directory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    bundled = ByteData.sublistView(
      File(join('assets', 'db', 'app.db')).readAsBytesSync(),
    );
  });

  setUp(() => directory = Directory.systemTemp.createTempSync('arkham_db'));
  tearDown(() => directory.deleteSync(recursive: true));

  test('decks from a combined legacy db move to user.db', () async {
    final legacyPath = join(directory.path, 'working_cards.db');
    final legacy = await openDatabase(legacyPath);
    await legacy.execute(
      'CREATE TABLE decks (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, '
      'investigator_code TEXT, size INT NOT NULL, signatures_count INT, selections TEXT)',
    );
    await legacy.execute(
      'CREATE TABLE deck_cards (deck_id INTEGER NOT NULL, card_code TEXT NOT NULL, '
      'count INTEGER NOT NULL, side_deck BOOLEAN NOT NULL)',
    );
    await legacy.insert('decks', {
      'id': 7,
      'name': 'Roland',
      'investigator_code': '01001',
      'size': 30,
      'signatures_count': 3,
      'selections': '{}',
    });
    await legacy.insert('deck_cards', {
      'deck_id': 7,
      'card_code': '01006',
      'count': 1,
      'side_deck': 0,
    });
    await legacy.close();

    final db = await DatabaseHelper.open(directory.path, bundled);

    expect(await db.rawQuery('SELECT id, name, selections FROM decks'), [
      {'id': 7, 'name': 'Roland', 'selections': '{}'},
    ]);
    expect(
      await db.rawQuery(
        'SELECT cards.name FROM deck_cards '
        'JOIN cards ON cards.code = deck_cards.card_code',
      ),
      [
        {'name': "Roland's .38 Special"},
      ],
    );
    await db.close();
  });

  test('decks survive a new bundled card db', () async {
    var db = await DatabaseHelper.open(directory.path, bundled);
    await db.insert('decks', {'name': 'Agnes'});
    await db.close();

    final newer = ByteData.sublistView(
      Uint8List.fromList(bundled.buffer.asUint8List()),
    )..setUint32(60, bundled.getUint32(60) + 1);
    db = await DatabaseHelper.open(directory.path, newer);

    expect(await db.rawQuery('SELECT name FROM decks'), [
      {'name': 'Agnes'},
    ]);
    expect(
      (await db.rawQuery('PRAGMA main.user_version')).first.values.first,
      bundled.getUint32(60) + 1,
    );
    await db.close();
  });
}
