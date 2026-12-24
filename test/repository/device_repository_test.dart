import 'package:drift/drift.dart' hide isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:weforza/database/database.dart';
import 'package:weforza/exceptions/device_exists_exception.dart';
import 'package:weforza/model/device/device_type.dart';
import 'package:weforza/repository/device_repository.dart';
import 'package:weforza/repository/rider_repository.dart';

void main() {
  late WeForzaDatabase database;
  late DeviceRepository deviceRepository;
  late RiderRepository riderRepository;

  setUp(() async {
    database = WeForzaDatabase.memory();
    deviceRepository = DeviceRepository(database);
    riderRepository = RiderRepository(database);

    await Future.wait([
      riderRepository.addRider(.insert(firstName: 'John', lastName: 'Doe', lastUpdated: Value(DateTime(2000)))),
      riderRepository.addRider(.insert(firstName: 'Jane', lastName: 'Roe', lastUpdated: Value(DateTime(2000)))),
    ]);
  });

  tearDown(() => database.close());

  Future<List<Device>> addDevices(Iterable<DevicesCompanion> devices) async {
    return Future.wait([for (final device in devices) deviceRepository.addDevice(device)]);
  }

  DevicesCompanion deviceFor({required String name, required int ownerId, DeviceType type = .phone}) {
    return .insert(name: name, ownerId: ownerId, deviceType: type);
  }

  Future<List<Device>> getAllDevices() => deviceRepository.getAllDevices();

  Future<int> getDeviceCount() => database.devices.count().getSingle();

  Future<int> getRiderId(String firstName) {
    final query = database.selectOnly(database.riders)
      ..addColumns([database.riders.id])
      ..where(database.riders.firstName.equals(firstName));

    return query.map((row) => row.read(database.riders.id)!).getSingle();
  }

  Future<DateTime> getRiderLastUpdated(int id) {
    final query = database.selectOnly(database.riders)
      ..addColumns([database.riders.lastUpdated])
      ..where(database.riders.id.equals(id));

    return query.map((row) => row.read(database.riders.lastUpdated)!).getSingle();
  }

  group('addDevice', () {
    test('inserts and returns the device', () async {
      final johnId = await getRiderId('John');

      final devices = await addDevices([deviceFor(name: 'Pixel', ownerId: johnId, type: .gps)]);
      final device = devices.first;

      expect(device.id, 1);
      expect(device.name, 'Pixel');
      expect(device.ownerId, johnId);
      expect(device.deviceType, DeviceType.gps);
    });

    test('updates the owner lastUpdated', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      await addDevices([deviceFor(name: 'Pixel', ownerId: johnId)]);

      expect((await getRiderLastUpdated(johnId)).isAfter(DateTime(2000)), isTrue);
      expect(await getRiderLastUpdated(janeId), DateTime(2000));
    });

    test('throws DeviceExistsException for the same name and owner', () async {
      final johnId = await getRiderId('John');
      await addDevices([deviceFor(name: 'Pixel', ownerId: johnId)]);

      expect(() => addDevices([deviceFor(name: 'Pixel', ownerId: johnId)]), throwsA(isA<DeviceExistsException>()));
    });

    test('allows the same name for different owners', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      await addDevices([deviceFor(name: 'Pixel', ownerId: johnId), deviceFor(name: 'Pixel', ownerId: janeId)]);

      expect(await getDeviceCount(), 2);
    });

    test('fails for a non-existent owner', () async {
      expect(() => deviceRepository.addDevice(deviceFor(name: 'Pixel', ownerId: 99)), throwsA(isA<Exception>()));
    });
  });

  group('getActiveRiderDevices', () {
    test('returns only devices owned by active riders', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: janeId, type: .watch),
      ]);

      await (database.update(
        database.riders,
      )..where((r) => r.id.equals(janeId))).write(const RidersCompanion(isActive: Value(false)));

      final devices = await deviceRepository.getActiveRiderDevices();

      expect(devices, [(ownerId: johnId, name: 'Pixel')]);
    });

    test('returns empty list when no active riders exist', () async {
      expect(await deviceRepository.getActiveRiderDevices(), isEmpty);
    });
  });

  group('getAllDevices', () {
    test('returns all devices', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: johnId, type: .watch),
        deviceFor(name: 'Pixel', ownerId: janeId),
      ]);

      final devices = await getAllDevices();

      expect(devices, hasLength(3));
      expect(devices[0].name, 'Pixel');
      expect(devices[0].ownerId, johnId);
      expect(devices[0].deviceType, DeviceType.phone);
      expect(devices[1].name, 'Watch');
      expect(devices[1].ownerId, johnId);
      expect(devices[1].deviceType, DeviceType.watch);
      expect(devices[2].name, 'Pixel');
      expect(devices[2].ownerId, janeId);
      expect(devices[2].deviceType, DeviceType.phone);
    });

    test('returns empty list when no devices exist', () async {
      expect(await getAllDevices(), isEmpty);
    });
  });

  group('getAllDevicesGroupedByOwnerId', () {
    test('groups devices by owner id', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: johnId, type: .watch),
        deviceFor(name: 'Pixel', ownerId: janeId),
      ]);

      final grouped = await deviceRepository.getAllDevicesGroupedByOwnerId();
      expect(grouped, {
        johnId: {'Pixel', 'Watch'},
        janeId: {'Pixel'},
      });
    });

    test('returns empty map when no devices exist', () async {
      expect(await deviceRepository.getAllDevicesGroupedByOwnerId(), isEmpty);
    });
  });

  group('getOwnerDevices', () {
    test('returns only devices of the owner', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: johnId, type: .watch),
        deviceFor(name: 'Pixel', ownerId: janeId),
      ]);

      final [johnDevices, janeDevices] = await Future.wait([
        deviceRepository.getOwnerDevices(johnId),
        deviceRepository.getOwnerDevices(janeId),
      ]);

      expect(johnDevices, hasLength(2));
      expect(johnDevices[0].ownerId, johnId);
      expect(johnDevices[0].name, 'Pixel');
      expect(johnDevices[0].deviceType, DeviceType.phone);
      expect(johnDevices[1].ownerId, johnId);
      expect(johnDevices[1].name, 'Watch');
      expect(johnDevices[1].deviceType, DeviceType.watch);

      expect(janeDevices, hasLength(1));
      expect(janeDevices[0].ownerId, janeId);
      expect(janeDevices[0].name, 'Pixel');
      expect(janeDevices[0].deviceType, DeviceType.phone);
    });

    test('returns empty list when owner has no devices', () async {
      final johnId = await getRiderId('John');

      expect(await deviceRepository.getOwnerDevices(johnId), isEmpty);
    });

    test('returns empty list for non-existent owner', () async {
      expect(await deviceRepository.getOwnerDevices(99), isEmpty);
    });
  });

  group('deleteDevice', () {
    test('deletes the device and updates the owner last updated time', () async {
      final johnId = await getRiderId('John');

      final added = await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: johnId),
      ]);

      // Ensure the last update timestamp is deterministic.
      await (database.update(
        database.riders,
      )..where((rider) => rider.id.equals(johnId))).write(RidersCompanion(lastUpdated: Value(DateTime(2000, 2, 2))));

      await deviceRepository.deleteDevice(added.first);

      expect((await getAllDevices()).single.name, 'Watch');
      expect((await getRiderLastUpdated(johnId)).isAfter(DateTime(2000, 2, 2)), isTrue);
    });

    test('does nothing if the device does not exist', () async {
      final johnId = await getRiderId('John');
      await addDevices([deviceFor(name: 'Pixel', ownerId: johnId), deviceFor(name: 'Watch', ownerId: johnId)]);

      final initialDevices = await getAllDevices();
      final lastUpdatedBeforeDelete = await getRiderLastUpdated(johnId);

      await deviceRepository.deleteDevice(Device(id: 999, name: 'd', ownerId: johnId, deviceType: .phone));

      expect(await getAllDevices(), initialDevices);
      expect(await getRiderLastUpdated(johnId), lastUpdatedBeforeDelete);
    });

    test('only removes the specific device', () async {
      final [johnId, janeId] = await Future.wait([getRiderId('John'), getRiderId('Jane')]);

      final johnDevices = await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: johnId),
      ]);
      final janeDevices = await addDevices([deviceFor(name: 'Pixel', ownerId: janeId)]);

      await deviceRepository.deleteDevice(johnDevices.first);

      final allDevices = await getAllDevices();
      expect(allDevices, contains(johnDevices.last));
      expect(allDevices, contains(janeDevices.first));
      expect(allDevices, isNot(contains(johnDevices.first)));
    });
  });

  group('updateDevice', () {
    test('updates the device and returns it', () async {
      final johnId = await getRiderId('John');

      final added = await addDevices([deviceFor(name: 'Pixel', ownerId: johnId)]);
      final addedDevice = added.first;

      final updated = await deviceRepository.updateDevice(
        DevicesCompanion(
          id: Value(addedDevice.id),
          name: const Value('Watch'),
          ownerId: Value(addedDevice.ownerId),
          deviceType: const Value(.watch),
        ),
      );

      expect(updated.id, addedDevice.id);
      expect(updated.ownerId, addedDevice.ownerId);
      expect(updated.name, 'Watch');
      expect(updated.deviceType, DeviceType.watch);
      expect(await getDeviceCount(), 1);
    });

    test('preserves omitted fields on partial update', () async {
      final johnId = await getRiderId('John');
      final added = await addDevices([deviceFor(name: 'Pixel', ownerId: johnId, type: .gps)]);
      final addedDevice = added.first;

      final updated = await deviceRepository.updateDevice(
        DevicesCompanion(id: Value(addedDevice.id), name: const Value('Garmin'), ownerId: Value(addedDevice.ownerId)),
      );

      expect(updated.name, 'Garmin');
      expect(updated.deviceType, DeviceType.gps);
    });

    test('throws if device name collides with another device of the same owner', () async {
      final johnId = await getRiderId('John');

      final devices = await addDevices([
        deviceFor(name: 'Pixel', ownerId: johnId),
        deviceFor(name: 'Watch', ownerId: johnId),
      ]);

      final deviceToUpdate = devices.last;

      await expectLater(
        deviceRepository.updateDevice(
          DevicesCompanion(
            id: Value(deviceToUpdate.id),
            name: const Value('Pixel'),
            ownerId: Value(deviceToUpdate.ownerId),
            deviceType: const Value(.watch),
          ),
        ),
        throwsA(isA<DeviceExistsException>()),
      );
    });
  });
}
