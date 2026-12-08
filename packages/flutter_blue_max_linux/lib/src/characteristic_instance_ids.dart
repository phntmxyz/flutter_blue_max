/// The instance ids of the characteristics of every device, as the service discoveries gave them out.
///
/// BlueZ has no id for a characteristic, and the `bluez` package returns a new object for a characteristic on every
/// call, so neither can tell two characteristics with the same UUID apart or find one again later. What identifies a
/// characteristic is its place: the position of its service among the services of the device and its own position in
/// that service, in the order BlueZ lists them.
///
/// A characteristic keeps its id over later discoveries as long as the same UUIDs are found at its place, so a
/// characteristic an app kept from an earlier discovery still gets its values after a reconnect.
class CharacteristicInstanceIds {
  int _lastId = 0;

  final Map<String, List<List<_Place>>> _placesByDevice = {};

  /// Gives every characteristic of [device] its id for the discovery that found [services].
  ///
  /// [services] are the services of the device in the order BlueZ lists them, each with the UUIDs of its
  /// characteristics in that order. A place that had the same UUIDs in the discovery before keeps its id, every other
  /// place gets a new one.
  void assign(String device, List<DiscoveredService> services) {
    final before = _placesByDevice[device] ?? const [];

    final places = <List<_Place>>[];
    for (final (serviceIndex, service) in services.indexed) {
      final placesOfService = <_Place>[];
      for (final (characteristicIndex, characteristicUuid) in service.characteristicUuids.indexed) {
        final uuids = (service: service.uuid, characteristic: characteristicUuid);
        final old = _placeAt(before, serviceIndex, characteristicIndex);
        placesOfService.add((uuids: uuids, id: old != null && old.uuids == uuids ? old.id : ++_lastId));
      }
      places.add(placesOfService);
    }

    _placesByDevice[device] = places;
  }

  /// The id of the characteristic at [characteristicIndex] of the service at [serviceIndex] of [device].
  ///
  /// `null` when the services of the device were not discovered yet, or when the place did not exist in the last
  /// discovery.
  int? idOf(String device, {required int serviceIndex, required int characteristicIndex}) {
    return _placeAt(_placesByDevice[device] ?? const [], serviceIndex, characteristicIndex)?.id;
  }
}

/// A service as a discovery found it: its UUID and the UUIDs of its characteristics, in the order BlueZ lists them.
typedef DiscoveredService = ({String uuid, List<String> characteristicUuids});

/// The UUIDs found at the place of a characteristic and the id that place has.
typedef _Place = ({({String service, String characteristic}) uuids, int id});

_Place? _placeAt(List<List<_Place>> places, int serviceIndex, int characteristicIndex) {
  if (serviceIndex >= places.length) {
    return null;
  }

  final placesOfService = places[serviceIndex];
  if (characteristicIndex >= placesOfService.length) {
    return null;
  }

  return placesOfService[characteristicIndex];
}
