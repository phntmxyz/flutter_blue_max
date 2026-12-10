import "package:flutter_blue_max/flutter_blue_max.dart";
import "package:flutter_blue_max_platform_interface/flutter_blue_max_platform_interface.dart";
import "package:flutter_test/flutter_test.dart";

const _remoteId = DeviceIdentifier("AA:BB:CC:DD:EE:FF");
const _instanceId = 7;
final _primaryService = Guid("180a");
final _service = Guid("180f");
final _characteristic = Guid("2a19");
final _descriptor = Guid("2902");

BmCharacteristicData _characteristicData() {
  return BmCharacteristicData(
    remoteId: _remoteId,
    serviceUuid: _service,
    characteristicUuid: _characteristic,
    primaryServiceUuid: _primaryService,
    instanceId: _instanceId,
    value: [1],
    success: true,
    errorCode: 0,
    errorString: "",
  );
}

BmDescriptorData _descriptorData() {
  return BmDescriptorData(
    remoteId: _remoteId,
    serviceUuid: _service,
    characteristicUuid: _characteristic,
    descriptorUuid: _descriptor,
    primaryServiceUuid: _primaryService,
    instanceId: _instanceId,
    value: [1, 0],
    success: true,
    errorCode: 0,
    errorString: "",
  );
}

void main() {
  group("the object of an event is the one the platform reported", () {
    test("a received characteristic keeps its instance id and primary service", () {
      final characteristic = OnCharacteristicReceivedEvent(_characteristicData()).characteristic;

      expect(characteristic.instanceId, _instanceId);
      expect(characteristic.primaryServiceUuid, _primaryService);
    });

    test("a written characteristic keeps its instance id and primary service", () {
      final characteristic = OnCharacteristicWrittenEvent(_characteristicData()).characteristic;

      expect(characteristic.instanceId, _instanceId);
      expect(characteristic.primaryServiceUuid, _primaryService);
    });

    test("a read descriptor keeps its instance id and primary service", () {
      final descriptor = OnDescriptorReadEvent(_descriptorData()).descriptor;

      expect(descriptor.instanceId, _instanceId);
      expect(descriptor.primaryServiceUuid, _primaryService);
    });

    test("a written descriptor keeps its instance id and primary service", () {
      final descriptor = OnDescriptorWrittenEvent(_descriptorData()).descriptor;

      expect(descriptor.instanceId, _instanceId);
      expect(descriptor.primaryServiceUuid, _primaryService);
    });
  });
}
