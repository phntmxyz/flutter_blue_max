import "package:flutter_blue_max_linux/src/characteristic_instance_ids.dart";
import "package:flutter_test/flutter_test.dart";

const _battery = (uuid: "180f", characteristicUuids: ["2a19"]);
const _echo = (uuid: "7e570001", characteristicUuids: ["7e570101", "7e570102", "7e570101"]);
const _dynamic = (uuid: "7e570002", characteristicUuids: ["7e570201"]);

void main() {
  group("CharacteristicInstanceIds", () {
    test("a device without a discovery has no ids", () {
      final ids = CharacteristicInstanceIds();

      expect(ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0), isNull);
    });

    test("every characteristic of a discovery gets its own id, also two with the same UUID", () {
      final ids = CharacteristicInstanceIds()..assign("AA:BB", [_battery, _echo]);

      final all = [
        ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0),
        ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 0),
        ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 1),
        ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 2),
      ];

      expect(all, everyElement(isNotNull));
      expect(all.toSet(), hasLength(all.length));
    });

    test("a place that the discovery did not have has no id", () {
      final ids = CharacteristicInstanceIds()..assign("AA:BB", [_battery]);

      expect(ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 1), isNull);
      expect(ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 0), isNull);
    });

    test("a characteristic keeps its id when a later discovery finds the same services", () {
      final ids = CharacteristicInstanceIds()..assign("AA:BB", [_battery, _echo]);
      final before = ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 2);

      ids.assign("AA:BB", [_battery, _echo]);

      expect(ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 2), before);
    });

    test("a service added behind the others leaves their ids alone and gets new ones", () {
      final ids = CharacteristicInstanceIds()..assign("AA:BB", [_battery, _echo]);
      final battery = ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0);
      final echo = ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 1);

      ids.assign("AA:BB", [_battery, _echo, _dynamic]);

      expect(ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0), battery);
      expect(ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 1), echo);
      final added = ids.idOf("AA:BB", serviceIndex: 2, characteristicIndex: 0);
      expect(added, isNotNull);
      expect(added, isNot(anyOf(battery, echo)));
    });

    test("a place where another characteristic is found now gets a new id", () {
      final ids = CharacteristicInstanceIds()..assign("AA:BB", [_battery, _echo]);
      final before = ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 0);

      ids.assign("AA:BB", [_battery, _dynamic]);

      final after = ids.idOf("AA:BB", serviceIndex: 1, characteristicIndex: 0);
      expect(after, isNotNull);
      expect(after, isNot(before));
    });

    test("the ids of two devices do not overlap", () {
      final ids = CharacteristicInstanceIds()
        ..assign("AA:BB", [_battery])
        ..assign("CC:DD", [_battery]);

      expect(
        ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0),
        isNot(ids.idOf("CC:DD", serviceIndex: 0, characteristicIndex: 0)),
      );
    });

    test("a discovery of one device keeps the ids of another", () {
      final ids = CharacteristicInstanceIds()..assign("AA:BB", [_battery]);
      final before = ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0);

      ids.assign("CC:DD", [_echo]);

      expect(ids.idOf("AA:BB", serviceIndex: 0, characteristicIndex: 0), before);
    });
  });
}
