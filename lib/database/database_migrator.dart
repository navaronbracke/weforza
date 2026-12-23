import 'dart:convert' show jsonDecode;

import 'package:drift/drift.dart' show Value;
import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:file/memory.dart';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/database/excluded_terms.dart';
import 'package:weforza/model/device/device_type.dart';
import 'package:weforza/validation/device_validator.dart';
import 'package:weforza/validation/rider_validator.dart';

/// This class migrates the old database format to the new Drift format.
///
/// The old database is a text file, with each line being a JSON object.
///
/// The first line is the version specifier, i.e. `{"version":1,"sembast":1}`
/// Subsequent lines are individual records, as individual JSON objects.
///
/// Each record line has a `key`, corresponding to the key of the record.
///
/// For example `{"key":"2026-10-17T00:00:00.000","store":"ride","value":{"scannedAttendees":null}}`
final class DatabaseMigrator {
  /// Create a new [DatabaseMigrator] instance for use with the [LocalFileSystem].
  new(this._database)
    : _fileSystem = const LocalFileSystem(),
      _getDatabaseDirectory = _getApplicationSupportDirectory,
      _closeDatabaseAfterMigration = true;

  /// Create a new [DatabaseMigrator] instance for testing.
  new test(this._database, {required MemoryFileSystem this._fileSystem, required this._getDatabaseDirectory})
    : _closeDatabaseAfterMigration = false;

  /// The name of the old database file.
  static const String oldDatabaseName = 'weforza_database.db';

  /// The name of the settings key for the scan excluded terms filter in the settings record or shared preferences.
  static const String scanExcludedTermsFilterKey = 'scanExcludedTermsFilter';

  /// Whether to close the [WeForzaDatabase] after the migration is completed.
  ///
  /// This is true by default, unless using the [DatabaseMigrator.test] constructor,
  /// which explicitly disables automatic closing of the database.
  final bool _closeDatabaseAfterMigration;

  /// The new database instance to which the old data will be migrated.
  final WeForzaDatabase _database;

  /// The file system used to access the database file.
  final FileSystem _fileSystem;

  /// The function that provides the directory where the database file is stored.
  final Future<Directory> Function(FileSystem fileSystem) _getDatabaseDirectory;

  /// Get the application support directory, using the given [fileSystem].
  static Future<Directory> _getApplicationSupportDirectory(FileSystem fileSystem) {
    return getApplicationSupportDirectory().then((directory) => fileSystem.directory(directory.path));
  }

  /// Migrate the old database data to the new [WeForzaDatabase].
  ///
  /// Does nothing if the old database file does not exist, or is not a valid Sembast database file.
  /// Otherwise the old database file is deleted after its records were written to the new [WeForzaDatabase].
  ///
  /// By default the migration closes the [WeForzaDatabase] after it is complete.
  ///
  /// See [DatabaseMigrator.test], which does not explicitly close the database after the migration.
  Future<void> migrate() async {
    final File oldDatabaseFile = await _getOldDatabaseFile();

    if (!oldDatabaseFile.existsSync()) {
      return;
    }

    final List<String> oldDatabaseLines = await oldDatabaseFile.readAsLines();

    // If the old database file is invalid, just delete it.
    if (oldDatabaseLines.isEmpty || !_isValidDatabaseVersion(oldDatabaseLines.first.trim())) {
      await oldDatabaseFile.delete();

      return;
    }

    final prefs = SharedPreferencesAsync();

    // Read the excluded terms list from shared preferences; remove it only after migration succeeds.
    final List<String>? sharedPreferencesExcludedTermsFilter = await prefs.getStringList(scanExcludedTermsFilterKey);

    final _ExtractedData extractedData = _parseDatabaseLines(
      oldDatabaseLines,
      sharedPreferencesExcludedTermsFilter: sharedPreferencesExcludedTermsFilter ?? const [],
    );

    try {
      await _writeRecords(_database, extractedData);
    } finally {
      if (_closeDatabaseAfterMigration) {
        await _database.close();
      }
    }

    if (sharedPreferencesExcludedTermsFilter != null) {
      await prefs.remove(scanExcludedTermsFilterKey);
    }

    await oldDatabaseFile.delete();
  }

  Future<File> _getOldDatabaseFile() async {
    final Directory oldDatabaseDir = await _getDatabaseDirectory(_fileSystem);

    return _fileSystem.file(join(oldDatabaseDir.path, oldDatabaseName));
  }

  bool _isValidDatabaseVersion(String line) {
    try {
      final Map<String, Object?> parsedLine = jsonDecode(line) as Map<String, Object?>;

      return switch (parsedLine) {
        {'version': int _, 'sembast': int _} => true,
        _ => false,
      };
    } catch (_) {
      return false;
    }
  }

  _ExtractedData _parseDatabaseLines(List<String> lines, {required List<String> sharedPreferencesExcludedTermsFilter}) {
    final Map<String, _ExtractedRide> extractedRides = {};
    final Map<String, _ExtractedRider> extractedRiders = {};
    final Map<String, _ExtractedDevice> extractedDevices = {};
    final Map<String, _ExtractedRideAttendee> extractedRideAttendees = {};
    final Map<String, Set<String>> seenKeysByStore = {};
    final Set<DateTime> seenRideDates = {};
    final Set<({String firstName, String lastName, String? alias})> seenRiderNames = {};
    Set<String>? extractedExcludedTermsFilter;

    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i].trim();

      if (i == 0) {
        if (!_isValidDatabaseVersion(line)) {
          break;
        }

        continue;
      }

      try {
        final Map<String, Object?> parsedLine = jsonDecode(line) as Map<String, Object?>;
        const validStoreNames = {'ride', 'member', 'device', 'rideAttendee'};

        if (parsedLine case {'store': final String store, 'key': final String key}
            when validStoreNames.contains(store)) {
          if (!seenKeysByStore.putIfAbsent(store, () => {}).add(key)) {
            // The keys in the old database are used as primary keys, so they should be unique per table.
            throw StateError('Duplicate key "$key" in store "$store".');
          }
        }

        // Deleted lines are marked as deleted explicitly with a 'deleted' key set to true.
        if (parsedLine case {'deleted': true, 'store': final String store, 'key': final String key}) {
          switch (store) {
            case 'ride':
              extractedRides.remove(key);
            case 'member':
              extractedRiders.remove(key);
            case 'device':
              extractedDevices.remove(key);
            case 'rideAttendee':
              extractedRideAttendees.remove(key);
          }

          continue;
        }

        if (parsedLine case {
          'store': 'ride',
          'key': final String timestamp,
          'value': {'scannedAttendees': final num? scannedRiders},
        }) {
          if (scannedRiders != null && (!scannedRiders.isFinite || scannedRiders is! int || scannedRiders < 0)) {
            continue;
          }

          final DateTime? date = DateTime.tryParse(timestamp);

          if (date == null) {
            continue;
          }

          if (!seenRideDates.add(date)) {
            throw StateError('Duplicate ride date "$date".');
          }

          extractedRides[timestamp] = _ExtractedRide(date: date, scannedAttendees: scannedRiders?.toInt());

          continue;
        }

        if (parsedLine case {
          'store': 'member',
          'key': final String uuid,
          'value': {
            'firstname': final String firstName,
            'lastname': final String lastName,
            'lastUpdated': final String lastUpdatedAsString,
          },
        }) {
          if (uuid.trim().isEmpty) {
            continue;
          }

          final optionalFields = _parseOptionalRiderFields(parsedLine);

          if (optionalFields == null) {
            continue;
          }

          if (!RiderValidator.isValidRiderName(alias: optionalFields.alias, firstName: firstName, lastName: lastName)) {
            continue;
          }

          final DateTime? lastUpdated = DateTime.tryParse(lastUpdatedAsString);

          if (lastUpdated == null) {
            continue;
          }

          if (!seenRiderNames.add((firstName: firstName, lastName: lastName, alias: optionalFields.alias))) {
            throw StateError('Duplicate rider "$firstName $lastName" with alias "${optionalFields.alias}".');
          }

          extractedRiders[uuid] = _ExtractedRider(
            active: optionalFields.isActive,
            alias: optionalFields.alias,
            firstName: firstName,
            lastName: lastName,
            lastUpdated: lastUpdated,
            profileImage: optionalFields.profileImage,
            uuid: uuid,
          );

          continue;
        }

        if (parsedLine case {
          'store': 'device',
          'key': final String deviceKey,
          'value': {'deviceName': final String deviceName, 'owner': final String ownerUuid},
        }) {
          if (ownerUuid.trim().isEmpty || DateTime.tryParse(deviceKey) == null) {
            continue;
          }

          if (DeviceValidator.validateDeviceName(deviceName) != null) {
            continue;
          }

          final DeviceType deviceType = switch (parsedLine) {
            {'value': {'type': final int type}} => DeviceType.fromTypeIndex(type),
            _ => .unknown,
          };

          extractedDevices[deviceKey] = _ExtractedDevice(name: deviceName, ownerId: ownerUuid, type: deviceType);

          continue;
        }

        if (parsedLine case {
          'store': 'rideAttendee',
          // The key is the ride date, as ISO string followed by the UUID of the attendee.
          'key': final String attendeeKey,
          'value': {
            'attendee': final String attendeeUuid,
            'date': final String rideDate,
            'isScanned': final bool? isScanned,
          },
        }) {
          if (attendeeKey.trim().isEmpty) {
            continue;
          }

          extractedRideAttendees[attendeeKey] = _ExtractedRideAttendee(
            isScanned: isScanned ?? true,
            rideDate: DateTime.parse(rideDate),
            uuid: attendeeUuid,
          );

          continue;
        }

        if (parsedLine case {
          'store': 'settings',
          'key': 'APPLICATION_SETTINGS',
          'value': {'excludedTermsFilter': final List<Object?>? value},
        }) {
          extractedExcludedTermsFilter = value?.whereType<String>().toSet() ?? {};
        }
      } on StateError {
        rethrow;
      } catch (_) {
        // Skip invalid entries.
      }
    }

    return _ExtractedData(
      rides: extractedRides,
      riders: extractedRiders,
      devices: extractedDevices,
      rideAttendees: extractedRideAttendees,
      excludedTermsFilter: {...?extractedExcludedTermsFilter, ...sharedPreferencesExcludedTermsFilter}
          .map((term) => term.trim())
          .where((term) => term.isNotEmpty && term.length <= ExcludedTerms.termLength.max)
          .toSet(),
    );
  }

  /// Parse the optional rider record fields from the provided record line.
  ///
  /// Returns null if the optional fields are invalid.
  ({String? alias, bool isActive, Uri? profileImage})? _parseOptionalRiderFields(Map<String, Object?> parsedLine) {
    final String? alias;
    final bool isActive;
    final Uri? profileImage;

    switch (parsedLine) {
      case {'store': 'member', 'key': final String _, 'value': {'alias': final String? value}}:
        alias = value;
      // If the alias is malformed, skip the line.
      case {'store': 'member', 'key': final String _, 'value': {'alias': final Object? _}}:
        return null;
      default:
        alias = null;
    }

    switch (parsedLine) {
      case {'store': 'member', 'key': final String _, 'value': {'active': final bool? value}}:
        isActive = value ?? true;
      // If the active field is malformed, skip the line.
      case {'store': 'member', 'key': final String _, 'value': {'active': final Object? _}}:
        return null;
      default:
        isActive = true;
    }

    switch (parsedLine) {
      case {'store': 'member', 'key': final String _, 'value': {'profile': final String? value}}:
        profileImage = _parseProfileImageUri(value);
      // If the profile field is malformed, ignore it.
      default:
        profileImage = null;
    }

    return (alias: alias, isActive: isActive, profileImage: profileImage);
  }

  Uri? _parseProfileImageUri(String? uriString) {
    if (uriString == null || uriString.isEmpty) {
      return null;
    }

    final Uri? uri = Uri.tryParse(uriString);

    if (uri == null) {
      return null;
    }

    if (uri.isScheme('file') || uri.isScheme('content')) {
      return uri;
    }

    return null;
  }

  Future<void> _writeRecords(WeForzaDatabase database, _ExtractedData data) {
    return database.transaction(() async {
      final Map<String, int> riderIds = {};

      for (final rider in data.riders.values) {
        riderIds[rider.uuid] = await database
            .into(database.riders)
            .insert(
              RidersCompanion.insert(
                alias: Value(rider.alias),
                firstName: rider.firstName,
                isActive: Value(rider.active),
                lastName: rider.lastName,
                lastUpdated: Value(rider.lastUpdated),
                profileImageUri: Value(rider.profileImage),
              ),
            );
      }

      final Map<DateTime, int> rideIds = {};

      for (final ride in data.rides.values) {
        rideIds[ride.date] = await database
            .into(database.rides)
            .insert(RidesCompanion.insert(date: ride.date, scannedAttendees: Value(ride.scannedAttendees)));
      }

      final Set<({String deviceName, int ownerId})> addedDevices = {};

      for (final device in data.devices.values) {
        final int? ownerId = riderIds[device.ownerId];

        if (ownerId == null) {
          continue;
        }

        final deviceKey = (deviceName: device.name, ownerId: ownerId);

        if (!addedDevices.add(deviceKey)) {
          throw StateError('Duplicate device "${device.name}" for owner $ownerId.');
        }

        await database
            .into(database.devices)
            .insert(DevicesCompanion.insert(deviceType: device.type, name: device.name, ownerId: ownerId));
      }

      for (final attendee in data.rideAttendees.values) {
        final int? riderId = riderIds[attendee.uuid];
        final int? rideId = rideIds[attendee.rideDate];

        if (riderId == null || rideId == null) {
          continue;
        }

        await database
            .into(database.rideAttendees)
            .insert(
              RideAttendeesCompanion.insert(isScanned: Value(attendee.isScanned), rideId: rideId, riderId: riderId),
              mode: .insertOrIgnore,
            );
      }

      for (final term in data.excludedTermsFilter) {
        await database
            .into(database.excludedTerms)
            .insert(ExcludedTermsCompanion.insert(term: term), mode: .insertOrIgnore);
      }
    });
  }
}

final class _ExtractedData {
  new({
    required this.rides,
    required this.riders,
    required this.devices,
    required this.rideAttendees,
    required this.excludedTermsFilter,
  });

  final Map<String, _ExtractedRide> rides;
  final Map<String, _ExtractedRider> riders;
  final Map<String, _ExtractedDevice> devices;
  final Map<String, _ExtractedRideAttendee> rideAttendees;
  final Set<String> excludedTermsFilter;
}

final class _ExtractedDevice {
  new({required this.name, required this.ownerId, required this.type});

  /// The human-readable name of the device.
  final String name;

  /// The UUID of the owner of this device.
  final String ownerId;

  /// The type of this device.
  final DeviceType type;
}

final class _ExtractedRide {
  new({required this.date, required this.scannedAttendees});

  /// The date on which this ride occurs in the calendar.
  final DateTime date;

  /// The amount of attendees that were automatically scanned for this ride.
  ///
  /// This variable is purely used for statistics and is not exported.
  final int? scannedAttendees;
}

final class _ExtractedRideAttendee {
  new({required this.isScanned, required this.rideDate, required this.uuid});

  /// Whether the attendee was scanned.
  ///
  /// If this is false, the attendee was manually selected.
  final bool isScanned;

  /// The date of the ride that belongs to this record.
  final DateTime rideDate;

  /// The UUID of the attendee that belongs to this record.
  final String uuid;
}

final class _ExtractedRider {
  new({
    required this.active,
    required this.alias,
    required this.firstName,
    required this.lastName,
    required this.lastUpdated,
    required this.profileImage,
    required this.uuid,
  });

  /// Whether this rider is currently an active ride participant.
  final bool active;

  /// The rider's alias.
  final String? alias;

  /// The rider's first name.
  final String firstName;

  /// The rider's last name.
  final String lastName;

  /// The last time the rider's information was updated.
  final DateTime lastUpdated;

  /// The [Uri] to the rider's profile image.
  final Uri? profileImage;

  /// The rider's UUID.
  final String uuid;
}
