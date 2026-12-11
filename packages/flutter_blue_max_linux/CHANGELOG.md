## Unreleased
* Fix `setNotifyValue` ending in a timeout after 15 seconds. BlueZ writes the Client Characteristic Configuration Descriptor itself and reports no write, so the plugin now reports it once BlueZ is done. This also made `discoverServices` fail for every device that has the Service Changed characteristic.
* Fix `lastValue`, `lastValueStream` and `isNotifying` staying empty. Reads, writes, notifications and descriptor operations reported no instance id, because the id of a characteristic was looked up by an object that `bluez` creates anew on every call. The plugin now knows a characteristic by its place among the services of the device.
* Fix operations on a characteristic whose UUID occurs more than once in a service failing with a `StateError`.
* A characteristic that an app builds by hand, without an instance id, no longer receives notifications, as on Android. Its reads and writes still work. Take the characteristic from the discovered services to get notifications.
* An operation on a characteristic that is not found, or that the request does not tell apart, now fails with a message that says to discover the services again.
* Deprecate `resetInstanceIds`, `instanceIdToCharMap`, `charToInstanceIdMap` and `instanceIdToDeviceMap`, which the plugin no longer uses.

## 6.1.0
* Fix `readDescriptor` reading the value of the characteristic instead of the descriptor.
* Allow `bluez` 0.9.
* Document the public API.

## 6.0.0
* First public release as `flutter_blue_max_linux` (fork of `flutter_blue_plus_linux`). Version numbers below 6.0.0 refer to the original FlutterBluePlus history and are not published under this name. No functional changes; L2CAP is not supported on Linux.

## 3.0.2
* Return unknown state if adaptors list empty (#1190)
* Return empty name if adaptors list empty (#1191)
* Return start scan false if adaptors list empty (#1193)
* Return stop scan false if adaptors list empty (#1194)
* Return turn off false if adaptors list empty (#1195)
* Return turn on false if adaptors list empty (#1196)

## 3.0.1
* Implement on turn on response stream (#1174)

## 3.0.0
* Update platform interface version to 3.0.0

## 2.0.0
* Replace void return types with bool return types

## 1.0.0
* Initial release
