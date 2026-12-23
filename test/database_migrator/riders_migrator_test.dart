import 'package:drift/drift.dart' hide isNull;
import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/database/database_migrator.dart';
import 'package:weforza/database/riders.dart';

import 'database_migrator_test_utils.dart';

void main() {
  late WeForzaDatabase database;
  late MemoryFileSystem fileSystem;
  late Directory oldDatabaseDirectory;
  late File oldDatabaseFile;

  setUp(() {
    database = .memory();
    fileSystem = MemoryFileSystem();
    oldDatabaseDirectory = fileSystem.systemTempDirectory.childDirectory('old');
    oldDatabaseFile = oldDatabaseDirectory.childFile(DatabaseMigrator.oldDatabaseName);
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData(<String, Object>{});
  });

  tearDown(() async {
    await database.close();
  });

  test('skips deleted riders', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"123","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"456","store":"member","deleted":true}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders without a valid store name', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"001","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"002","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"003", "store":"","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"004", "store":"memberFoo","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"005", "store":1,"value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders without a key', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"000","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with an invalid key', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"000","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":" ","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":1,"store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with an invalid value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member"}',
      '{"key":"3","store":"member","value":null}',
      '{"key":"4","store":"member","value":1}',
      '{"key":"5","store":"member","value":{}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders without a first name', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"3","store":"member","value":{"active":true,"alias":"","firstname":"","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"4","store":"member","value":{"active":true,"alias":"","firstname":[],"lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with a too long first name', () async {
    final nameAndAliasMax = Riders.nameAndAliasLength.max;

    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":"${'A' * nameAndAliasMax + 'a'}","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with invalid characters in first name', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth&","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with blank first name value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":" ","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders without a last name', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"3","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"4","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":[],"lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with a too long last name', () async {
    final nameAndAliasMax = Riders.nameAndAliasLength.max;

    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"${'A' * nameAndAliasMax + 'a'}","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with invalid characters in last name', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"25","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey&","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with blank last name value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":" ","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with an invalid alias', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":[],"firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"3","store":"member","value":{"active":true,"alias":1,"firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with an alias that is too long', () async {
    final nameAndAliasMax = Riders.nameAndAliasLength.max;

    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"${'A' * nameAndAliasMax + 'a'}","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with a blank alias', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":" ","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with invalid characters in alias', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"&","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('skips riders with an invalid last updated timestamp', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"","profile":null}}',
      '{"key":"3","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"foo","profile":null}}',
      '{"key":"4","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","profile":null}}',
      '{"key":"5","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":null,"profile":null}}',
      '{"key":"6","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":{},"profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('treats invalid profile uri as null', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"a","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":true,"alias":"b","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":1}}',
      '{"key":"3","store":"member","value":{"active":true,"alias":"c","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":"foo"}}',
      '{"key":"4","store":"member","value":{"active":true,"alias":"d","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":"foo://bar.png"}}',
      '{"key":"5","store":"member","value":{"active":true,"alias":"e","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":""}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final uriQuery = database.riders.selectOnly()..addColumns([database.riders.profileImageUri]);

    final uris = await uriQuery.get().then((rows) => rows.map((r) => r.read(database.riders.profileImageUri)));

    expect(uris.toList(), List.filled(5, null));
  });

  test('migrates riders', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"b","store":"member","value":{"active":false,"alias":"","firstname":"John","lastname":"Smith","lastUpdated":"2026-10-19 10:01:44.00","profile":"file:///data/user/0/be.weforza.app/1.jpg"}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final riders = await database.riders.select().get();

    expect(riders, [
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'KS',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
      Rider(
        id: 2,
        firstName: 'John',
        lastName: 'Smith',
        alias: '',
        isActive: false,
        lastUpdated: DateTime.parse('2026-10-19T10:01:44.000'),
        profileImageUri: Uri.parse('file:///data/user/0/be.weforza.app/1.jpg'),
      ),
    ]);
  });

  test('treats missing isActive as default value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final rider = await database.riders.select().getSingle();

    expect(
      rider,
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'KS',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
    );
  });

  test('treats null isActive as default value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":null,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final rider = await database.riders.select().getSingle();

    expect(
      rider,
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'KS',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
    );
  });

  test('treats missing alias as null', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final rider = await database.riders.select().getSingle();

    expect(
      rider,
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
    );
  });

  test('treats missing profile image as null', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03"}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final rider = await database.riders.select().getSingle();

    expect(
      rider,
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'KS',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
    );
  });

  test('skips riders with an invalid active flag', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"1","store":"member","value":{"active":true,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"2","store":"member","value":{"active":1,"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"3","store":"member","value":{"active":"true","alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"4","store":"member","value":{"active":[],"alias":"","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.riders.count().getSingle(), 1);
  });

  test('migrates content profile uri', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":"content://media/external/images/media/1"}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final rider = await database.riders.select().getSingle();

    expect(
      rider,
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'KS',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
        profileImageUri: Uri.parse('content://media/external/images/media/1'),
      ),
    );
  });

  test('allows two riders with the same first and last name if they have different aliases', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"b","store":"member","value":{"active":true,"alias":"Ken","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final riders = await database.riders.select().get();

    expect(riders, [
      Rider(
        id: 1,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'KS',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
      Rider(
        id: 2,
        firstName: 'Kenneth',
        lastName: 'Saey',
        alias: 'Ken',
        isActive: true,
        lastUpdated: DateTime.parse('2026-10-18T10:01:40.000'),
      ),
    ]);
  });

  test('throws StateError on duplicate rider key', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"a","store":"member","value":{"active":false,"alias":"JD","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-19 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await expectLater(migrator.migrate(), throwsStateError);
    expect(await database.riders.count().getSingle(), 0);
    expect(oldDatabaseFile.existsSync(), isTrue);
  });

  test('throws StateError when deleted rider shares key with earlier rider', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"a","store":"member","deleted":true}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await expectLater(migrator.migrate(), throwsStateError);
    expect(await database.riders.count().getSingle(), 0);
    expect(oldDatabaseFile.existsSync(), isTrue);
  });

  test('throws StateError when two riders have the same first name, last name and alias', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"a","store":"member","value":{"active":true,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-18 10:01:40.03","profile":null}}',
      '{"key":"b","store":"member","value":{"active":false,"alias":"KS","firstname":"Kenneth","lastname":"Saey","lastUpdated":"2026-10-19 10:01:40.03","profile":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await expectLater(migrator.migrate(), throwsStateError);
    expect(await database.riders.count().getSingle(), 0);
    expect(oldDatabaseFile.existsSync(), isTrue);
  });
}
