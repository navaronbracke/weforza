import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/model/ride_attendee_scanning/scanned_ride_attendee.dart';
import 'package:weforza/repository/ride_repository.dart';
import 'package:weforza/repository/rider_repository.dart';

void main() {
  late WeForzaDatabase database;
  late RideRepository rideRepository;
  late RiderRepository riderRepository;

  setUp(() {
    database = WeForzaDatabase.memory();
    rideRepository = RideRepository(database);
    riderRepository = RiderRepository(database);
  });

  tearDown(() => database.close());

  final day1 = DateTime(2026);
  final day2 = DateTime(2026, 1, 2);
  final day3 = DateTime(2026, 1, 3);

  Future<List<RideAttendee>> getAllAttendees() => database.rideAttendees.select().get();

  Future<int> getAttendeeCount() => database.rideAttendees.count().getSingle();

  Future<List<Ride>> getAllRides() => rideRepository.getRides();

  Future<List<Rider>> getAllRiders() => riderRepository.getRiders(.all);

  Future<int> getRideCount() => database.rides.count().getSingle();

  Future<void> addRider(String firstName, {String lastName = 'Doe'}) async {
    await riderRepository.addRider(.insert(firstName: firstName, lastName: lastName));
  }

  RideAttendeesCompanion attendeeFor(Rider rider, {required Ride ride, bool scanned = true}) {
    return RideAttendeesCompanion(riderId: Value(rider.id), rideId: Value(ride.id), isScanned: Value(scanned));
  }

  group('addRides', () {
    test('inserts a ride per date', () async {
      await rideRepository.addRides([day1, day2]);

      final rides = await getAllRides();

      // The getRides query sorts the rides in most recent ride first.
      expect(rides.map((r) => r.date), [day2, day1]);
      expect(await getAttendeeCount(), 0);
    });

    test('inserts nothing for an empty list', () async {
      await rideRepository.addRides([]);

      expect(await getRideCount(), 0);
      expect(await getAttendeeCount(), 0);
    });

    test('stores no scanned attendees by default', () async {
      await rideRepository.addRides([day1]);

      expect((await getAllRides()).single.scannedAttendees, isNull);
      expect(await getAttendeeCount(), 0);
    });
  });

  group('deleteRide', () {
    test('deletes only the given ride', () async {
      await rideRepository.addRides([day1, day2]);
      final rides = await getAllRides();

      await rideRepository.deleteRide(rides.firstWhere((r) => r.date == day1));

      expect((await getAllRides()).single.date, day2);
    });

    test('deletes attendees along with the ride', () async {
      await addRider('John');
      final john = (await getAllRiders()).firstWhere((r) => r.firstName == 'John');

      await rideRepository.addRides([day1]);
      final ride = (await getAllRides()).single;

      await rideRepository.updateRide(ride, [RideAttendeesCompanion(riderId: Value(john.id), rideId: Value(ride.id))]);
      await rideRepository.deleteRide(ride);

      expect(await getRideCount(), 0);
      expect(await rideRepository.getRideAttendees(ride.date), isEmpty);
    });

    test('does not delete attendees of other ride', () async {
      await addRider('John');
      final john = (await getAllRiders()).firstWhere((r) => r.firstName == 'John');

      await rideRepository.addRides([day1, day2]);

      final rides = await getAllRides();
      final ride1 = rides.firstWhere((r) => r.date == day1);
      final ride2 = rides.firstWhere((r) => r.date == day2);

      await rideRepository.updateRide(ride1, [
        RideAttendeesCompanion(riderId: Value(john.id), rideId: Value(ride1.id)),
      ]);

      await rideRepository.deleteRide(ride2);

      expect(await getRideCount(), 1);
      expect(await rideRepository.getRideAttendeesCount(ride1.date), 1);
    });
  });

  group('deleteRideCalendar', () {
    test('does nothing if there are no rides', () async {
      await addRider('John');

      await rideRepository.deleteRideCalendar();

      expect(await getRideCount(), 0);
      expect(await getAttendeeCount(), 0);
      expect(await database.riders.count().getSingle(), 1);
    });

    test('deletes all rides and ride attendees', () async {
      await addRider('John');
      final john = (await getAllRiders()).firstWhere((r) => r.firstName == 'John');

      await rideRepository.addRides([day1, day2]);
      final ride = (await getAllRides()).first;

      await rideRepository.updateRide(ride, [RideAttendeesCompanion(riderId: Value(john.id), rideId: Value(ride.id))]);

      await rideRepository.deleteRideCalendar();

      expect(await getRideCount(), 0);
      expect(await getAttendeeCount(), 0);
      expect(await database.riders.count().getSingle(), 1);
    });
  });

  group('getRideById', () {
    test('returns null if the ride does not exist', () async {
      expect(await rideRepository.getRideById(999), isNull);
    });

    test('returns selected ride', () async {
      await rideRepository.addRides([day1, day2]);
      final ride = (await getAllRides()).firstWhere((r) => r.date == day1);

      final fetchedRide = await rideRepository.getRideById(ride.id);
      expect(fetchedRide, isNotNull);
      expect(fetchedRide?.id, ride.id);
      expect(fetchedRide?.date, ride.date);
    });
  });

  group('getRideAttendees', () {
    test('returns an empty list for an unknown date', () async {
      expect(await rideRepository.getRideAttendees(DateTime(1999)), isEmpty);
    });

    test('returns an empty list for a ride without attendees', () async {
      await rideRepository.addRides([day1]);

      expect(await rideRepository.getRideAttendees(day1), isEmpty);
    });

    test('returns the riders sorted by name', () async {
      await Future.wait([
        addRider('Alice', lastName: 'Smith'),
        addRider('Bob', lastName: 'Zed'),
        addRider('Alice', lastName: 'Jones'),
      ]);

      final riders = await getAllRiders();

      await rideRepository.addRides([day1]);
      final ride = (await getAllRides()).first;

      await rideRepository.updateRide(ride, [for (final rider in riders) attendeeFor(rider, ride: ride)]);

      final attendees = await rideRepository.getRideAttendees(day1);

      expect(attendees, hasLength(3));
      expect(attendees[0].id, riders[0].id);
      expect(attendees[0].firstName, 'Alice');
      expect(attendees[0].lastName, 'Jones');
      expect(attendees[1].id, riders[1].id);
      expect(attendees[1].firstName, 'Alice');
      expect(attendees[1].lastName, 'Smith');
      expect(attendees[2].id, riders[2].id);
      expect(attendees[2].firstName, 'Bob');
      expect(attendees[2].lastName, 'Zed');
    });
  });

  group('getRideAttendeesCount', () {
    test('returns 0 for an unknown date', () async {
      expect(await rideRepository.getRideAttendeesCount(DateTime(1999)), 0);
    });

    test('returns 0 for a ride without attendees', () async {
      await rideRepository.addRides([day1]);

      expect(await rideRepository.getRideAttendeesCount(day1), 0);
    });

    test('returns the attendee count for the ride', () async {
      await Future.wait([addRider('Alice'), addRider('Bob')]);
      final riders = await getAllRiders();

      await rideRepository.addRides([day1]);
      final ride = (await getAllRides()).single;

      await rideRepository.updateRide(ride, [for (final rider in riders) attendeeFor(rider, ride: ride)]);

      expect(await rideRepository.getRideAttendeesCount(day1), 2);
    });

    test('only counts attendees for the first ride on that date', () async {
      await Future.wait([addRider('Alice'), addRider('Bob')]);
      final riders = await getAllRiders();

      await rideRepository.addRides([day1, day1]);
      final rides = await getAllRides();
      final ride1 = rides.firstWhere((r) => r.date == day1);
      final ride2 = rides.lastWhere((r) => r.date == day1);

      await rideRepository.updateRide(ride1, [attendeeFor(riders.first, ride: ride1)]);
      await rideRepository.updateRide(ride2, [for (final rider in riders) attendeeFor(rider, ride: ride2)]);

      expect(await rideRepository.getRideAttendeesCount(day1), 1);
    });
  });

  group('getRideDates', () {
    test('returns empty list if there are no rides', () async {
      expect(await rideRepository.getRideDates(), isEmpty);
    });

    test('getRideDates returns all dates, unordered', () async {
      await rideRepository.addRides([day2, day1, day3]);

      expect(await rideRepository.getRideDates(), unorderedEquals([day1, day2, day3]));
    });
  });

  group('getRides', () {
    test('returns empty list if there are no rides', () async {
      expect(await getAllRides(), isEmpty);
    });

    test('returns all rides and sorts by date descending', () async {
      await rideRepository.addRides([day2, day1, day3]);
      final rides = await getAllRides();

      expect(rides.map((r) => r.date), [day3, day2, day1]);
    });
  });

  group('getRidesCount', () {
    test('returns zero if there are no rides', () async {
      expect(await rideRepository.getRidesCount(), 0);
    });

    test('getRidesCount returns the amount of rides', () async {
      await rideRepository.addRides([day2, day1, day3]);

      expect(await rideRepository.getRidesCount(), 3);
    });
  });

  group('getScanResults', () {
    test('returns empty list if the ride does not exist', () async {
      expect(await rideRepository.getScanResults(DateTime(1)), isEmpty);
    });

    test('returns empty list if ride does not have attendees', () async {
      await rideRepository.addRides([day1]);
      expect(await rideRepository.getScanResults(day1), isEmpty);
    });

    test('only returns results for the first ride on that date', () async {
      await addRider('John');
      final john = (await getAllRiders()).firstWhere((r) => r.firstName == 'John');

      await rideRepository.addRides([day1, day1]);

      final rides = await getAllRides();
      final ride1 = rides.firstWhere((r) => r.date == day1);
      final ride2 = rides.lastWhere((r) => r.date == day1);

      await rideRepository.updateRide(ride1, [
        RideAttendeesCompanion(riderId: Value(john.id), rideId: Value(ride1.id)),
      ]);
      await rideRepository.updateRide(ride2, [
        RideAttendeesCompanion(riderId: Value(john.id), rideId: Value(ride2.id)),
      ]);

      final scanResults = await rideRepository.getScanResults(day1);
      expect(scanResults, hasLength(1));
      expect(scanResults.first.id, john.id);
    });

    test('maps attendees to scan results', () async {
      await Future.wait([addRider('John'), addRider('Jane')]);
      final riders = await getAllRiders();
      final john = riders.firstWhere((r) => r.firstName == 'John');
      final jane = riders.firstWhere((r) => r.firstName == 'Jane');

      await rideRepository.addRides([day1, day2]);
      final rides = await getAllRides();
      final ride1 = rides.firstWhere((r) => r.date == day1);
      final ride2 = rides.firstWhere((r) => r.date == day2);

      // Insert an attendee on another ride first so ride1's attendee IDs do not match rider IDs.
      await rideRepository.updateRide(ride2, [attendeeFor(john, ride: ride2)]);
      await rideRepository.updateRide(ride1, [
        RideAttendeesCompanion(riderId: Value(jane.id), rideId: Value(ride1.id), isScanned: const Value(true)),
        RideAttendeesCompanion(riderId: Value(john.id), rideId: Value(ride1.id), isScanned: const Value(false)),
      ]);

      final scanResults = await rideRepository.getScanResults(ride1.date);

      expect(scanResults, [
        ScannedRideAttendee(id: john.id, isScanned: false),
        ScannedRideAttendee(id: jane.id, isScanned: true),
      ]);
    });
  });

  group('updateRide', () {
    late List<Rider> riders;
    late Ride ride;

    setUp(() async {
      await Future.wait([
        for (final name in ['Anna', 'Ben', 'Carl']) addRider(name),
      ]);

      riders = await getAllRiders();
      await rideRepository.addRides([day1]);
      ride = (await getAllRides()).single;
    });

    test('throws if the ride does not exist', () async {
      final missing = Ride(id: 999, date: day2);

      await expectLater(
        rideRepository.updateRide(missing, [attendeeFor(riders.first, ride: missing)]),
        throwsStateError,
      );
      expect(await getAttendeeCount(), 0);
    });

    test('throws if a rider is included twice in the attendees list', () async {
      expect(
        () => rideRepository.updateRide(ride, [
          attendeeFor(riders.first, ride: ride),
          attendeeFor(riders.first, ride: ride),
        ]),
        throwsA(isA<Exception>()),
      );
    });

    test('throws if a rider does not exist', () async {
      final missingRider = Rider(
        id: 999,
        firstName: 'Missing',
        lastName: 'Rider',
        isActive: true,
        lastUpdated: DateTime.now(),
      );
      await expectLater(
        () => rideRepository.updateRide(ride, [attendeeFor(missingRider, ride: ride)]),
        throwsA(isA<Exception>()),
      );
    });

    test('allows inserting the same rider into different rides', () async {
      await rideRepository.addRides([day2]);
      final ride2 = (await getAllRides()).firstWhere((r) => r.date == day2);

      await expectLater(
        Future.wait(
          [ride, ride2].map((ride) => rideRepository.updateRide(ride, [attendeeFor(riders.first, ride: ride)])),
        ),
        completes,
      );
      expect(await getAttendeeCount(), 2);
    });

    test('inserts new attendees', () async {
      await rideRepository.updateRide(ride, [
        attendeeFor(riders.first, ride: ride),
        attendeeFor(riders.last, ride: ride),
      ]);

      final attendees = await getAllAttendees();

      expect(attendees, hasLength(2));
      expect(attendees.first.riderId, riders.first.id);
      expect(attendees.first.rideId, ride.id);
      expect(attendees.first.isScanned, isTrue);
      expect(attendees.last.riderId, riders.last.id);
      expect(attendees.last.rideId, ride.id);
      expect(attendees.last.isScanned, isTrue);

      final updatedRide = await rideRepository.getRideById(ride.id);

      expect(updatedRide, isNotNull);
      expect(updatedRide?.scannedAttendees, 2);
      expect(updatedRide?.date, ride.date);
    });

    test('inserts new attendees with isScanned set to true as default', () async {
      await rideRepository.updateRide(ride, [
        RideAttendeesCompanion(riderId: Value(riders.first.id), rideId: Value(ride.id)),
      ]);

      final attendees = await getAllAttendees();
      expect(attendees, hasLength(1));
      expect(attendees.first.riderId, riders.first.id);
      expect(attendees.first.rideId, ride.id);
      expect(attendees.first.isScanned, isTrue);
    });

    test('removes attendees that are no longer present', () async {
      await rideRepository.updateRide(ride, riders.map((r) => attendeeFor(r, ride: ride)).toList());

      final attendeesBefore = await getAllAttendees();

      await rideRepository.updateRide(ride, [attendeeFor(riders.first, ride: ride)]);

      final attendeeAfter = await getAllAttendees();
      expect(attendeeAfter, hasLength(1));
      expect(attendeeAfter.first.id, attendeesBefore.first.id);
      expect(attendeeAfter.first.riderId, riders.first.id);
      expect(attendeeAfter.first.rideId, ride.id);
      expect(attendeeAfter.first.isScanned, isTrue);

      final updatedRide = await rideRepository.getRideById(ride.id);

      expect(updatedRide, isNotNull);
      expect(updatedRide?.scannedAttendees, 1);
    });

    test('removes all attendees with an empty list', () async {
      await rideRepository.updateRide(ride, riders.map((r) => attendeeFor(r, ride: ride)).toList());
      await rideRepository.updateRide(ride, []);

      final attendees = await getAllAttendees();
      expect(attendees.where((a) => a.rideId == ride.id), isEmpty);
    });

    test('updates the state for existing attendees instead of replacing them', () async {
      await rideRepository.updateRide(ride, riders.map((r) => attendeeFor(r, ride: ride)).toList());

      final attendeesBefore = await getAllAttendees();

      await rideRepository.updateRide(ride, riders.map((r) => attendeeFor(r, ride: ride, scanned: false)).toList());

      final attendeesAfter = await getAllAttendees();

      expect(attendeesAfter.length, attendeesBefore.length);

      for (var i = 0; i < attendeesBefore.length; i++) {
        expect(attendeesAfter[i].id, attendeesBefore[i].id);
        expect(attendeesAfter[i].riderId, attendeesBefore[i].riderId);
        expect(attendeesAfter[i].rideId, attendeesBefore[i].rideId);
        expect(attendeesAfter[i].isScanned, isFalse);
      }

      final updatedRide = await rideRepository.getRideById(ride.id);

      expect(updatedRide, isNotNull);
      expect(updatedRide?.scannedAttendees, 0);
    });

    test('does not update the attendees of a different ride', () async {
      // Day 1 is already present via the test setup.
      await rideRepository.addRides([day2]);

      final ride2 = (await getAllRides()).firstWhere((r) => r.date == day2);

      await rideRepository.updateRide(ride, [attendeeFor(riders[0], ride: ride)]);
      await rideRepository.updateRide(ride2, [
        attendeeFor(riders[1], ride: ride2),
        attendeeFor(riders[2], ride: ride2),
      ]);

      await rideRepository.updateRide(ride, [attendeeFor(riders[1], ride: ride)]);

      final attendees = await getAllAttendees();
      expect(attendees.where((a) => a.rideId == ride.id).map((a) => a.riderId), [riders[1].id]);
      expect(
        attendees.where((a) => a.rideId == ride2.id).map((a) => a.riderId),
        unorderedEquals([riders[1].id, riders[2].id]),
      );
    });
  });

  test('watchRidesCount emits changes to the number of rides', () async {
    final expectation = expectLater(rideRepository.watchRidesCount(), emitsInOrder([0, 3, 4, 3, 0]));

    await rideRepository.addRides([]);
    await Future<void>.delayed(.zero);

    await rideRepository.addRides([day2, day1, day3]);
    await Future<void>.delayed(.zero);

    await rideRepository.addRides([DateTime(2026, 1, 4)]);
    await Future<void>.delayed(.zero);

    final Ride ride = await getAllRides().then((rides) => rides.first);

    await rideRepository.deleteRide(ride);
    await Future<void>.delayed(.zero);

    await rideRepository.deleteRideCalendar();
    await Future<void>.delayed(.zero);

    await expectation;
  });
}
