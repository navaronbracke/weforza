import 'package:drift/drift.dart';
import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/database/database_migrator.dart';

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

  test('skips deleted ride attendees', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000def","deleted":true,"store":"rideAttendee"}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees without a valid store name', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc1","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc2","store":"","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc3","store":"rideAttendeeFoo","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc4","store":1,"value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc5","store":[],"value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees without a key', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees with an invalid key', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":" ","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":null,"store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":1,"store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":[],"store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees with an invalid value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc1","store":"rideAttendee"}',
      '{"key":"2026-10-20T00:00:00.000abc2","store":"rideAttendee","value":null}',
      '{"key":"2026-10-20T00:00:00.000abc3","store":"rideAttendee","value":1}',
      '{"key":"2026-10-20T00:00:00.000abc4","store":"rideAttendee","value":{}}',
      '{"key":"2026-10-20T00:00:00.000abc5","store":"rideAttendee","value":[]}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees without a valid attendee uuid', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def1","store":"rideAttendee","value":{"date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def2","store":"rideAttendee","value":{"attendee":"","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def3","store":"rideAttendee","value":{"attendee":" ","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def4","store":"rideAttendee","value":{"attendee":null,"date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def5","store":"rideAttendee","value":{"attendee":1,"date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def6","store":"rideAttendee","value":{"attendee":[],"date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def7","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees without a valid ride date', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc1","store":"rideAttendee","value":{"attendee":"abc","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc2","store":"rideAttendee","value":{"attendee":"abc","date":"","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc3","store":"rideAttendee","value":{"attendee":"abc","date":"foo","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc4","store":"rideAttendee","value":{"attendee":"abc","date":null,"isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc5","store":"rideAttendee","value":{"attendee":"abc","date":1,"isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc6","store":"rideAttendee","value":{"attendee":"abc","date":[],"isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees with an invalid isScanned flag', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc1","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":1}}',
      '{"key":"2026-10-20T00:00:00.000abc2","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":"true"}}',
      '{"key":"2026-10-20T00:00:00.000abc3","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":[]}}',
      '{"key":"2026-10-20T00:00:00.000def","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-20T00:00:00.000"}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('treats null isScanned as default value', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"def","store":"member","value":{"active":true,"alias":"","firstname":"Jane","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":null}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final attendee = await database.select(database.rideAttendees).getSingle();

    expect(attendee, const RideAttendee(id: 1, isScanned: true, rideId: 1, riderId: 1));
  });

  test('skips ride attendees whose rider does not exist', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees whose ride does not exist', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-21T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-21T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees whose rider was deleted', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","deleted":true}',
      '{"key":"def","store":"member","value":{"active":true,"alias":"","firstname":"Jane","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees whose ride was deleted', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","deleted":true}',
      '{"key":"2026-10-21T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-21T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-21T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees whose rider record is invalid', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"def","store":"member","value":{"active":true,"alias":"","firstname":"Jane","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-20T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('skips ride attendees whose ride record is invalid', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":"a"}}',
      '{"key":"2026-10-21T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-21T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-21T00:00:00.000","isScanned":true}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    expect(await database.rideAttendees.count().getSingle(), 1);
  });

  test('ignores duplicate ride attendee for the same ride and rider', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc-dup","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":false}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final attendee = await database.select(database.rideAttendees).getSingle();

    expect(attendee, const RideAttendee(id: 1, isScanned: true, rideId: 1, riderId: 1));
  });

  test('throws StateError on duplicate ride attendee key', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":false}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await expectLater(migrator.migrate(), throwsStateError);
    expect(await database.rideAttendees.count().getSingle(), 0);
    expect(oldDatabaseFile.existsSync(), isTrue);
  });

  test('throws StateError when deleted ride attendee shares key with earlier ride attendee', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000abc","deleted":true,"store":"rideAttendee"}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await expectLater(migrator.migrate(), throwsStateError);
    expect(await database.rideAttendees.count().getSingle(), 0);
    expect(oldDatabaseFile.existsSync(), isTrue);
  });

  test('migrates ride attendees', () async {
    await writeLinesToOldDatabaseFile([
      '{"version":1,"sembast":1}',
      '{"key":"abc","store":"member","value":{"active":true,"alias":"","firstname":"John","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"def","store":"member","value":{"active":true,"alias":"","firstname":"Jane","lastname":"Doe","lastUpdated":"2026-10-18 10:00:00.00","profile":null}}',
      '{"key":"2026-10-20T00:00:00.000","store":"ride","value":{"scannedAttendees":1}}',
      '{"key":"2026-10-21T00:00:00.000","store":"ride","value":{"scannedAttendees":0}}',
      '{"key":"2026-10-20T00:00:00.000abc","store":"rideAttendee","value":{"attendee":"abc","date":"2026-10-20T00:00:00.000","isScanned":true}}',
      '{"key":"2026-10-20T00:00:00.000def","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-20T00:00:00.000","isScanned":false}}',
      '{"key":"2026-10-21T00:00:00.000def","store":"rideAttendee","value":{"attendee":"def","date":"2026-10-21T00:00:00.000","isScanned":false}}',
    ], oldDatabaseFile);

    final DatabaseMigrator migrator = createMigrator(database, fileSystem, oldDatabaseDirectory);

    await migrator.migrate();

    final attendees = await database.select(database.rideAttendees).get();

    expect(attendees, [
      const RideAttendee(id: 1, isScanned: true, rideId: 1, riderId: 1),
      const RideAttendee(id: 2, isScanned: false, rideId: 1, riderId: 2),
      const RideAttendee(id: 3, isScanned: false, rideId: 2, riderId: 2),
    ]);
  });
}
