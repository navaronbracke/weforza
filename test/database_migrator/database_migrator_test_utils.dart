import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/database/database_migrator.dart';

DatabaseMigrator createMigrator(WeForzaDatabase database, MemoryFileSystem fileSystem, Directory oldDatabaseDirectory) {
  return .test(database, fileSystem: fileSystem, getDatabaseDirectory: (fileSystem) async => oldDatabaseDirectory);
}

Future<void> writeLinesToOldDatabaseFile(Iterable<String> lines, File file) async {
  await file.create(recursive: true);
  await file.writeAsString(lines.join('\n'));
}
