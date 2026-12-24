import 'package:drift/drift.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/model/ride_attendee_scanning/scanned_ride_attendee.dart';

/// This class represents the repository that manages the rides.
class RideRepository {
  const new(this._database);

  /// The database instance.
  final WeForzaDatabase _database;

  /// Add [Ride]s for the given [dates].
  Future<void> addRides(Iterable<DateTime> dates) {
    if (dates.isEmpty) {
      return Future.value();
    }

    return _database.batch(
      (batch) => batch.insertAll(_database.rides, [for (final date in dates) RidesCompanion.insert(date: date)]),
    );
  }

  /// Delete the given [ride].
  Future<void> deleteRide(Ride ride) => _database.delete(_database.rides).delete(ride);

  /// Delete the entire ride calendar.
  Future<void> deleteRideCalendar() => _database.delete(_database.rides).go();

  /// Get the attendees of the ride with the given [date].
  Future<List<Rider>> getRideAttendees(DateTime date) async {
    final rideId = await _getRideIdByDate(date);

    if (rideId == null) {
      return const [];
    }

    final attendeeQuery =
        _database.select(_database.rideAttendees).join([
            innerJoin(_database.riders, _database.riders.id.equalsExp(_database.rideAttendees.riderId)),
          ])
          ..where(_database.rideAttendees.rideId.equals(rideId))
          ..orderBy([
            .asc(_database.riders.firstName),
            .asc(_database.riders.lastName),
            .asc(_database.riders.alias, nulls: .last),
          ]);

    return attendeeQuery.map((row) => row.readTable(_database.riders)).get();
  }

  /// Get the amount of attendees of the ride with the given [date].
  Future<int> getRideAttendeesCount(DateTime date) async {
    final rideId = await _getRideIdByDate(date);

    if (rideId == null) {
      return 0;
    }

    return await _database.rideAttendees.count(where: (t) => t.rideId.equals(rideId)).getSingleOrNull() ?? 0;
  }

  /// Get the ride with the given [id], or `null` if it does not exist.
  Future<Ride?> getRideById(int id) async {
    final query = _database.select(_database.rides)..where((t) => t.id.equals(id));

    return await query.getSingleOrNull();
  }

  /// Get the dates of the rides in the calendar.
  ///
  /// The returned list is not sorted on [Ride.date].
  Future<List<DateTime>> getRideDates() async {
    final query = _database.selectOnly(_database.rides)..addColumns([_database.rides.date]);
    final rows = await query.map((row) => row.read(_database.rides.date)).get();

    return [for (final row in rows) ?row];
  }

  /// Get the list of rides, sorted by date in descending order.
  Future<List<Ride>> getRides() {
    return (_database.select(_database.rides)..orderBy([(ride) => .desc(ride.date)])).get();
  }

  /// Get the amount of rides in the calendar.
  Future<int> getRidesCount() async {
    return await _database.rides.count().getSingleOrNull() ?? 0;
  }

  /// Get the attendees of the ride with the given [date], as scan results.
  Future<List<ScannedRideAttendee>> getScanResults(DateTime date) async {
    final rideId = await _getRideIdByDate(date);

    if (rideId == null) {
      return const [];
    }

    final attendeesQuery = _database.selectOnly(_database.rideAttendees)
      ..addColumns([_database.rideAttendees.riderId, _database.rideAttendees.isScanned])
      ..where(_database.rideAttendees.rideId.equals(rideId));

    return attendeesQuery
        .map(
          (row) => ScannedRideAttendee(
            id: row.read(_database.rideAttendees.riderId)!,
            isScanned: row.read(_database.rideAttendees.isScanned)!,
          ),
        )
        .get();
  }

  /// Update the given [ride] and its [attendees].
  ///
  /// Throws a [StateError] if the [ride] does not exist.
  Future<void> updateRide(Ride ride, List<RideAttendeesCompanion> attendees) {
    return _database.transaction(() async {
      // The column defaults to true when the value is absent.
      final int scannedAttendees = attendees.where((a) => !a.isScanned.present || a.isScanned.value).length;

      final int updatedRows = await (_database.update(
        _database.rides,
      )..where((t) => t.id.equals(ride.id))).write(RidesCompanion(scannedAttendees: Value(scannedAttendees)));

      if (updatedRows == 0) {
        throw StateError('The ride with id ${ride.id} does not exist.');
      }

      final existingAttendees = await _getAttendeesForRide(ride.id);

      final Map<int, ({int id, int riderId, bool isScanned})> existingAttendeesByRider = {
        for (final attendee in existingAttendees) attendee.riderId: attendee,
      };

      // The new (or existing attendees) are provided via the attendees parameter,
      // the removed ones are absent from that list.
      final Set<int> attendeeIds = {for (final attendee in attendees) attendee.riderId.value};
      final Set<int> removedAttendeeIds = {
        for (final attendee in existingAttendees)
          if (!attendeeIds.contains(attendee.riderId)) attendee.id,
      };

      // Remove the attendees that are scheduled for removal.
      if (removedAttendeeIds.isNotEmpty) {
        await (_database.delete(_database.rideAttendees)..where((t) => t.id.isIn(removedAttendeeIds))).go();
      }

      final inserts = <RideAttendeesCompanion>[];
      final updates = <(int, RideAttendeesCompanion)>[];

      // For the existing or new attendees, compute their inserts or updates.
      for (final attendee in attendees) {
        final existingAttendee = existingAttendeesByRider[attendee.riderId.value];

        if (existingAttendee == null) {
          inserts.add(attendee);

          continue;
        }

        // If the isScanned value has not changed, skip updating.
        if (!attendee.isScanned.present || attendee.isScanned.value == existingAttendee.isScanned) {
          continue;
        }

        updates.add((existingAttendee.id, RideAttendeesCompanion(isScanned: attendee.isScanned)));
      }

      await _database.batch((batch) {
        batch.insertAll(_database.rideAttendees, inserts);

        for (final (int id, RideAttendeesCompanion value) in updates) {
          batch.update(_database.rideAttendees, value, where: (t) => t.id.equals(id));
        }
      });
    });
  }

  /// Get a [Stream] of changes to the amount of rides.
  Stream<int> watchRidesCount() => _database.rides.count().watchSingleOrNull().map((count) => count ?? 0);

  /// Get the existing attendees for a ride.
  Future<List<({int id, bool isScanned, int riderId})>> _getAttendeesForRide(int rideId) async {
    final existingAttendeesQuery = _database.selectOnly(_database.rideAttendees)
      ..addColumns([_database.rideAttendees.id, _database.rideAttendees.riderId, _database.rideAttendees.isScanned])
      ..where(_database.rideAttendees.rideId.equals(rideId));

    return await existingAttendeesQuery
        .map(
          (row) => (
            id: row.read(_database.rideAttendees.id)!,
            riderId: row.read(_database.rideAttendees.riderId)!,
            isScanned: row.read(_database.rideAttendees.isScanned)!,
          ),
        )
        .get();
  }

  Future<int?> _getRideIdByDate(DateTime date) {
    final query = _database.selectOnly(_database.rides)
      ..addColumns([_database.rides.id])
      ..where(_database.rides.date.equals(date))
      ..limit(1);

    return query.map((row) => row.read(_database.rides.id)).getSingleOrNull();
  }
}
