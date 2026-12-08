import "dart:async";

import "package:bluez/bluez.dart";
import "package:flutter/foundation.dart" show visibleForTesting;
import "package:flutter_blue_max_linux/src/characteristic_instance_ids.dart";
import "package:flutter_blue_max_platform_interface/flutter_blue_max_platform_interface.dart";
import "package:rxdart/rxdart.dart";

/// The Client Characteristic Configuration Descriptor, which switches the notifications of a characteristic on and off.
final Guid _cccdUuid = Guid("00002902-0000-1000-8000-00805f9b34fb");

/// The value of the Client Characteristic Configuration Descriptor for the subscription of this client, after BlueZ
/// started or stopped it.
///
/// BlueZ writes the descriptor itself: it subscribes to notifications when the characteristic has them ([canNotify])
/// and to indications otherwise. It keeps the descriptor set while another client of BlueZ is still subscribed, so
/// after a stop this is what holds for this client, not necessarily what the device has stored.
@visibleForTesting
List<int> cccdValueAfterSubscription({required bool enable, required bool canNotify}) {
  if (!enable) {
    return [0x00, 0x00];
  }

  if (canNotify) {
    return [0x01, 0x00];
  }

  return [0x02, 0x00];
}

/// Linux implementation of [FlutterBlueMaxPlatform], built on BlueZ.
final class FlutterBlueMaxLinux extends FlutterBlueMaxPlatform {
  final _client = BlueZClient();
  final _instanceIds = CharacteristicInstanceIds();

  var _initialized = false;
  var _logLevel = LogLevel.none;

  final _onCharacteristicReadController = StreamController<BmCharacteristicData>.broadcast();
  final _onCharacteristicWrittenController = StreamController<BmCharacteristicData>.broadcast();
  final _onDescriptorReadController = StreamController<BmDescriptorData>.broadcast();
  final _onDescriptorWrittenController = StreamController<BmDescriptorData>.broadcast();
  final _onDiscoveredServicesController = StreamController<BmDiscoverServicesResult>.broadcast();
  final _onReadRssiController = StreamController<BmReadRssiResult>.broadcast();
  final _onTurnOnResponseController = StreamController<BmTurnOnResponse>.broadcast();

  /// Emits whenever the Bluetooth adapter state changes.
  @override
  Stream<BmBluetoothAdapterState> get onAdapterStateChanged {
    return _client.adaptersChanged.where(
      (adapters) {
        return adapters.isNotEmpty;
      },
    ).switchMap(
      (adapters) {
        return adapters.first.propertiesChanged.where(
          (properties) {
            return properties.contains("Powered");
          },
        ).map(
          (properties) {
            return BmBluetoothAdapterState(
              adapterState: adapters.first.powered ? BmAdapterStateEnum.on : BmAdapterStateEnum.off,
            );
          },
        );
      },
    );
  }

  /// Emits whenever the bond state of a device changes.
  @override
  Stream<BmBondStateResponse> get onBondStateChanged {
    return _client.devicesChanged.switchMap(
      (devices) {
        return MergeStream(
          devices.map(
            (device) {
              return device.propertiesChanged.where(
                (properties) {
                  return properties.contains("Paired");
                },
              ).map(
                (properties) {
                  return BmBondStateResponse(
                    remoteId: device.remoteId,
                    bondState: device.paired ? BmBondStateEnum.bonded : BmBondStateEnum.none,
                    prevState: null,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  /// Emits values received from a characteristic, from a read or a notification.
  @override
  Stream<BmCharacteristicData> get onCharacteristicReceived {
    return _onCharacteristicReadController.stream.mergeWith([
      _client.devicesChanged.switchMap(
        (devices) {
          final streams = <Stream<BmCharacteristicData>>[];

          for (final device in devices) {
            for (final (serviceIndex, service) in device.gattServices.indexed) {
              for (final (characteristicIndex, characteristic) in service.characteristics.indexed) {
                streams.add(
                  characteristic.propertiesChanged.where(
                    (properties) {
                      return properties.contains("Value");
                    },
                  ).map(
                    (properties) {
                      return BmCharacteristicData(
                        remoteId: device.remoteId,
                        serviceUuid: Guid.fromBytes(
                          service.uuid.value,
                        ),
                        characteristicUuid: Guid.fromBytes(
                          characteristic.uuid.value,
                        ),
                        primaryServiceUuid: null,
                        // Looked up when the value arrives: the services are usually discovered after this
                        // stream was built.
                        instanceId: _instanceIds.idOf(
                          device.remoteId.str,
                          serviceIndex: serviceIndex,
                          characteristicIndex: characteristicIndex,
                        ),
                        value: characteristic.value,
                        success: true,
                        errorCode: 0,
                        errorString: "",
                      );
                    },
                  ),
                );
              }
            }
          }

          return MergeStream(streams);
        },
      ),
    ]);
  }

  /// Emits the result of a characteristic write.
  @override
  Stream<BmCharacteristicData> get onCharacteristicWritten {
    return _onCharacteristicWrittenController.stream;
  }

  /// Emits whenever the connection state of a device changes.
  @override
  Stream<BmConnectionStateResponse> get onConnectionStateChanged {
    return _client.devicesChanged.switchMap(
      (devices) {
        return MergeStream(
          devices.map(
            (device) {
              return device.propertiesChanged.where(
                (properties) {
                  return properties.contains("Connected");
                },
              ).map(
                (properties) {
                  return BmConnectionStateResponse(
                    remoteId: device.remoteId,
                    connectionState:
                        device.connected ? BmConnectionStateEnum.connected : BmConnectionStateEnum.disconnected,
                    disconnectReasonCode: null,
                    disconnectReasonString: null,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  /// Emits the result of a descriptor read.
  @override
  Stream<BmDescriptorData> get onDescriptorRead {
    return _onDescriptorReadController.stream;
  }

  /// Emits the result of a descriptor write.
  @override
  Stream<BmDescriptorData> get onDescriptorWritten {
    return _onDescriptorWrittenController.stream;
  }

  /// Emits the services found by a service discovery.
  @override
  Stream<BmDiscoverServicesResult> get onDiscoveredServices {
    return _onDiscoveredServicesController.stream;
  }

  /// Emits whenever the MTU of a connection changes.
  @override
  Stream<BmMtuChangedResponse> get onMtuChanged {
    return const Stream.empty();
  }

  /// Emits whenever a device changes its name.
  @override
  Stream<BmNameChanged> get onNameChanged {
    return _client.devicesChanged.switchMap(
      (devices) {
        return MergeStream(
          devices.map(
            (device) {
              return device.propertiesChanged.where(
                (properties) {
                  return properties.contains("Name");
                },
              ).map(
                (properties) {
                  return BmNameChanged(
                    remoteId: device.remoteId,
                    name: device.name,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  /// Emits the result of an RSSI read.
  @override
  Stream<BmReadRssiResult> get onReadRssi {
    return _onReadRssiController.stream;
  }

  /// Emits the advertisements found while scanning.
  @override
  Stream<BmScanResponse> get onScanResponse {
    return _client.deviceAdded.map(
      (device) {
        return BmScanResponse(
          advertisements: [
            BmScanAdvertisement(
              remoteId: device.remoteId,
              platformName: device.name,
              advName: null,
              connectable: true,
              txPowerLevel: device.txPower,
              appearance: device.appearance,
              manufacturerData: device.manufacturerData.map(
                (id, value) {
                  return MapEntry(id.id, value);
                },
              ),
              serviceData: device.serviceData.map(
                (uuid, value) {
                  return MapEntry(Guid.fromBytes(uuid.value), value);
                },
              ),
              serviceUuids: device.uuids.map(
                (uuid) {
                  return Guid.fromBytes(uuid.value);
                },
              ).toList(),
              rssi: device.rssi,
            ),
          ],
          success: true,
          errorCode: 0,
          errorString: "",
        );
      },
    );
  }

  /// Emits when a device signals that its services changed.
  @override
  Stream<BmBluetoothDevice> get onServicesReset {
    return _client.devicesChanged.switchMap(
      (devices) {
        return MergeStream(
          devices.map(
            (device) {
              return device.propertiesChanged.where(
                (properties) {
                  return properties.contains("UUIDs");
                },
              ).map(
                (properties) {
                  return BmBluetoothDevice(
                    remoteId: device.remoteId,
                    platformName: device.name,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  @override
  Stream<BmTurnOnResponse> get onTurnOnResponse {
    return _onTurnOnResponseController.stream;
  }

  /// Connects to the device in [request].
  @override
  Future<bool> connect(
    BmConnectRequest request,
  ) async {
    await _initFlutterBlueMax();

    final device = _client.devices.singleWhere(
      (device) {
        return device.remoteId == request.remoteId;
      },
    );

    await device.connect();

    return true;
  }

  /// Pairs with the device in [request].
  @override
  Future<bool> createBond(
    BmCreateBondRequest request,
  ) async {
    await _initFlutterBlueMax();

    final device = _client.devices.singleWhere(
      (device) {
        return device.remoteId == request.remoteId;
      },
    );

    await device.pair();

    return true;
  }

  /// Disconnects from the device in [request].
  @override
  Future<bool> disconnect(
    BmDisconnectRequest request,
  ) async {
    await _initFlutterBlueMax();

    final device = _client.devices.singleWhere(
      (device) {
        return device.remoteId == request.remoteId;
      },
    );

    await device.disconnect();

    return true;
  }

  /// Discovers the services of the connected device.
  @override
  Future<bool> discoverServices(
    BmDiscoverServicesRequest request,
  ) async {
    try {
      await _initFlutterBlueMax();

      final device = _client.devices.singleWhere(
        (device) {
          return device.remoteId == request.remoteId;
        },
      );

      final services = device.gattServices;
      _instanceIds.assign(
        device.remoteId.str,
        [
          for (final service in services)
            (
              uuid: Guid.fromBytes(service.uuid.value).str128,
              characteristicUuids: [
                for (final characteristic in service.characteristics) Guid.fromBytes(characteristic.uuid.value).str128,
              ],
            ),
        ],
      );
      _onDiscoveredServicesController.add(
        BmDiscoverServicesResult(
          remoteId: device.remoteId,
          services: services.indexed.map(
            (indexedService) {
              final (serviceIndex, service) = indexedService;
              return BmBluetoothService(
                serviceUuid: Guid.fromBytes(
                  service.uuid.value,
                ),
                remoteId: device.remoteId,
                characteristics: service.characteristics.indexed.map(
                  (indexedCharacteristic) {
                    final (characteristicIndex, characteristic) = indexedCharacteristic;
                    final instanceId = _instanceIds.idOf(
                      device.remoteId.str,
                      serviceIndex: serviceIndex,
                      characteristicIndex: characteristicIndex,
                    );

                    return BmBluetoothCharacteristic(
                      remoteId: device.remoteId,
                      serviceUuid: Guid.fromBytes(
                        service.uuid.value,
                      ),
                      characteristicUuid: Guid.fromBytes(
                        characteristic.uuid.value,
                      ),
                      primaryServiceUuid: null,
                      instanceId: instanceId,
                      descriptors: characteristic.descriptors.map(
                        (descriptor) {
                          return BmBluetoothDescriptor(
                            remoteId: device.remoteId,
                            serviceUuid: Guid.fromBytes(
                              service.uuid.value,
                            ),
                            characteristicUuid: Guid.fromBytes(
                              characteristic.uuid.value,
                            ),
                            descriptorUuid: Guid.fromBytes(
                              descriptor.uuid.value,
                            ),
                            primaryServiceUuid: null,
                            instanceId: instanceId,
                          );
                        },
                      ).toList(),
                      properties: BmCharacteristicProperties(
                        broadcast: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.broadcast,
                        ),
                        read: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.read,
                        ),
                        writeWithoutResponse: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.writeWithoutResponse,
                        ),
                        write: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.write,
                        ),
                        notify: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.notify,
                        ),
                        indicate: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.indicate,
                        ),
                        authenticatedSignedWrites: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.authenticatedSignedWrites,
                        ),
                        extendedProperties: characteristic.flags.contains(
                          BlueZGattCharacteristicFlag.extendedProperties,
                        ),
                        notifyEncryptionRequired: false,
                        indicateEncryptionRequired: false,
                      ),
                    );
                  },
                ).toList(),
                primaryServiceUuid: null,
              );
            },
          ).toList(),
          success: true,
          errorCode: 0,
          errorString: "",
        ),
      );

      return true;
    } catch (e) {
      _onDiscoveredServicesController.add(
        BmDiscoverServicesResult(
          remoteId: request.remoteId,
          services: [],
          success: false,
          errorCode: 0,
          errorString: "",
        ),
      );

      return false;
    }
  }

  /// Returns the name of the Bluetooth adapter.
  @override
  Future<BmBluetoothAdapterName> getAdapterName(
    BmBluetoothAdapterNameRequest request,
  ) async {
    await _initFlutterBlueMax();

    return BmBluetoothAdapterName(
      adapterName: _client.adapters.firstOrNull?.name ?? "",
    );
  }

  /// Returns the current state of the Bluetooth adapter.
  @override
  Future<BmBluetoothAdapterState> getAdapterState(
    BmBluetoothAdapterStateRequest request,
  ) async {
    await _initFlutterBlueMax();

    return BmBluetoothAdapterState(
      adapterState: switch (_client.adapters.firstOrNull?.powered) {
        true => BmAdapterStateEnum.on,
        false => BmAdapterStateEnum.off,
        _ => BmAdapterStateEnum.unknown,
      },
    );
  }

  @override
  Future<BmBondStateResponse> getBondState(
    BmBondStateRequest request,
  ) async {
    await _initFlutterBlueMax();

    final device = _client.devices.singleWhere(
      (device) {
        return device.remoteId == request.remoteId;
      },
    );

    return BmBondStateResponse(
      remoteId: device.remoteId,
      bondState: device.paired ? BmBondStateEnum.bonded : BmBondStateEnum.none,
      prevState: null,
    );
  }

  @override
  Future<BmDevicesList> getBondedDevices(
    BmBondedDevicesRequest request,
  ) async {
    await _initFlutterBlueMax();

    return BmDevicesList(
      devices: _client.devices.where(
        (device) {
          return device.paired;
        },
      ).map(
        (device) {
          return BmBluetoothDevice(
            remoteId: device.remoteId,
            platformName: device.name,
          );
        },
      ).toList(),
    );
  }

  /// Returns the devices already connected to the system.
  @override
  Future<BmDevicesList> getSystemDevices(
    BmSystemDevicesRequest request,
  ) async {
    await _initFlutterBlueMax();

    return BmDevicesList(
      devices: _client.devices.map(
        (device) {
          return BmBluetoothDevice(
            remoteId: device.remoteId,
            platformName: device.name,
          );
        },
      ).toList(),
    );
  }

  /// Returns whether the platform supports Bluetooth Low Energy.
  @override
  Future<bool> isSupported(
    BmIsSupportedRequest request,
  ) async {
    await _initFlutterBlueMax();

    return _client.adapters.isNotEmpty;
  }

  /// Reads the value of a characteristic.
  @override
  Future<bool> readCharacteristic(
    BmReadCharacteristicRequest request,
  ) async {
    try {
      await _initFlutterBlueMax();

      final device = _client.devices.singleWhere(
        (device) {
          return device.remoteId == request.remoteId;
        },
      );

      final found = _characteristicOf(
        device,
        serviceUuid: request.serviceUuid,
        characteristicUuid: request.characteristicUuid,
        instanceId: request.instanceId,
      );
      final service = found.service;
      final characteristic = found.characteristic;

      final value = await characteristic.readValue();

      _onCharacteristicReadController.add(
        BmCharacteristicData(
          remoteId: device.remoteId,
          serviceUuid: Guid.fromBytes(
            service.uuid.value,
          ),
          characteristicUuid: Guid.fromBytes(
            characteristic.uuid.value,
          ),
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: value,
          success: true,
          errorCode: 0,
          errorString: "",
        ),
      );

      return true;
    } catch (e) {
      _onCharacteristicReadController.add(
        BmCharacteristicData(
          remoteId: request.remoteId,
          serviceUuid: request.serviceUuid,
          characteristicUuid: request.characteristicUuid,
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: [],
          success: false,
          errorCode: 0,
          errorString: e.toString(),
        ),
      );

      return false;
    }
  }

  /// Reads the value of a descriptor.
  @override
  Future<bool> readDescriptor(
    BmReadDescriptorRequest request,
  ) async {
    try {
      await _initFlutterBlueMax();

      final device = _client.devices.singleWhere(
        (device) {
          return device.remoteId == request.remoteId;
        },
      );

      final found = _characteristicOf(
        device,
        serviceUuid: request.serviceUuid,
        characteristicUuid: request.characteristicUuid,
        instanceId: request.instanceId,
      );
      final service = found.service;
      final characteristic = found.characteristic;

      final descriptor = characteristic.descriptors.singleWhere(
        (descriptor) {
          final uuid = Guid.fromBytes(
            descriptor.uuid.value,
          );

          return uuid == request.descriptorUuid;
        },
      );

      final value = await descriptor.readValue();

      _onDescriptorReadController.add(
        BmDescriptorData(
          remoteId: device.remoteId,
          serviceUuid: Guid.fromBytes(
            service.uuid.value,
          ),
          characteristicUuid: Guid.fromBytes(
            characteristic.uuid.value,
          ),
          descriptorUuid: Guid.fromBytes(
            descriptor.uuid.value,
          ),
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: value,
          success: true,
          errorCode: 0,
          errorString: "",
        ),
      );

      return true;
    } catch (e) {
      _onDescriptorReadController.add(
        BmDescriptorData(
          remoteId: request.remoteId,
          serviceUuid: request.serviceUuid,
          characteristicUuid: request.characteristicUuid,
          descriptorUuid: request.descriptorUuid,
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: [],
          success: false,
          errorCode: 0,
          errorString: e.toString(),
        ),
      );

      return false;
    }
  }

  /// Reads the signal strength of the connected device.
  @override
  Future<bool> readRssi(
    BmReadRssiRequest request,
  ) async {
    try {
      await _initFlutterBlueMax();

      final device = _client.devices.singleWhere(
        (device) {
          return device.remoteId == request.remoteId;
        },
      );

      _onReadRssiController.add(
        BmReadRssiResult(
          remoteId: device.remoteId,
          rssi: device.rssi,
          success: true,
          errorCode: 0,
          errorString: "",
        ),
      );

      return true;
    } catch (e) {
      _onReadRssiController.add(
        BmReadRssiResult(
          remoteId: request.remoteId,
          rssi: 0,
          success: false,
          errorCode: 0,
          errorString: e.toString(),
        ),
      );

      return false;
    }
  }

  /// Sets how verbose the platform implementation logs.
  @override
  Future<bool> setLogLevel(
    BmSetLogLevelRequest request,
  ) async {
    await _initFlutterBlueMax();

    _logLevel = request.logLevel;

    return true;
  }

  /// The characteristic of [device] that a request names, with its service.
  ///
  /// [instanceId] tells characteristics with the same UUID apart. A request without one, or a device whose services
  /// were not discovered yet, is matched by the UUIDs alone. Throws a [StateError] that says what to do when no
  /// characteristic matches, for example for an instance id of an earlier discovery that no longer fits, or when
  /// several do.
  ///
  /// What a request causes is reported with the instance id of the request, not with the one found here: a
  /// characteristic that an app built by hand has none, and it only gets a result that has none either.
  _FoundCharacteristic _characteristicOf(
    BlueZDevice device, {
    required Guid serviceUuid,
    required Guid characteristicUuid,
    required int? instanceId,
  }) {
    final matches = <_FoundCharacteristic>[];

    for (final (serviceIndex, service) in device.gattServices.indexed) {
      if (Guid.fromBytes(service.uuid.value) != serviceUuid) {
        continue;
      }

      for (final (characteristicIndex, characteristic) in service.characteristics.indexed) {
        if (Guid.fromBytes(characteristic.uuid.value) != characteristicUuid) {
          continue;
        }

        final id = _instanceIds.idOf(
          device.remoteId.str,
          serviceIndex: serviceIndex,
          characteristicIndex: characteristicIndex,
        );

        if (instanceId == null || id == null || id == instanceId) {
          matches.add((service: service, characteristic: characteristic));
        }
      }
    }

    if (matches.isEmpty) {
      throw StateError(
        "Characteristic $characteristicUuid of service $serviceUuid with instance id $instanceId was not found on "
        "${device.remoteId}. Discover the services again and use a characteristic of that discovery.",
      );
    }

    if (matches.length > 1) {
      throw StateError(
        "Characteristic $characteristicUuid of service $serviceUuid occurs ${matches.length} times on "
        "${device.remoteId}, and the request has no instance id that says which one is meant. Use a characteristic "
        "of the discovered services.",
      );
    }

    return matches.first;
  }

  /// Enables or disables notifications of a characteristic.
  @override
  Future<bool> setNotifyValue(
    BmSetNotifyValueRequest request,
  ) async {
    await _initFlutterBlueMax();

    final device = _client.devices.singleWhere(
      (device) {
        return device.remoteId == request.remoteId;
      },
    );

    final found = _characteristicOf(
      device,
      serviceUuid: request.serviceUuid,
      characteristicUuid: request.characteristicUuid,
      instanceId: request.instanceId,
    );
    final service = found.service;
    final characteristic = found.characteristic;

    if (request.enable) {
      await characteristic.startNotify();
    } else {
      await characteristic.stopNotify();
    }

    // BlueZ wrote the Client Characteristic Configuration Descriptor on its own and reports no write for it.
    // The caller waits for that write, so it is reported here once BlueZ is done.
    _onDescriptorWrittenController.add(
      BmDescriptorData(
        remoteId: device.remoteId,
        serviceUuid: Guid.fromBytes(
          service.uuid.value,
        ),
        characteristicUuid: Guid.fromBytes(
          characteristic.uuid.value,
        ),
        descriptorUuid: _cccdUuid,
        primaryServiceUuid: null,
        instanceId: request.instanceId,
        value: cccdValueAfterSubscription(
          enable: request.enable,
          canNotify: characteristic.flags.contains(
            BlueZGattCharacteristicFlag.notify,
          ),
        ),
        success: true,
        errorCode: 0,
        errorString: "",
      ),
    );

    return true;
  }

  /// Starts scanning for advertising devices.
  @override
  Future<bool> startScan(
    BmScanSettings request,
  ) async {
    await _initFlutterBlueMax();

    final adapter = _client.adapters.firstOrNull;

    if (adapter == null) {
      return false;
    }

    await adapter.setDiscoveryFilter(
      uuids: request.withServices.map(
        (uuid) {
          return uuid.str128;
        },
      ).toList(),
    );

    await adapter.startDiscovery();

    return true;
  }

  /// Stops a running scan.
  @override
  Future<bool> stopScan(
    BmStopScanRequest request,
  ) async {
    await _initFlutterBlueMax();

    final adapter = _client.adapters.firstOrNull;

    if (adapter == null) {
      return false;
    }

    await adapter.stopDiscovery();

    return true;
  }

  @override
  Future<bool> turnOff(
    BmTurnOffRequest request,
  ) async {
    await _initFlutterBlueMax();

    final adapter = _client.adapters.firstOrNull;

    if (adapter == null || adapter.powered == false) {
      return false;
    }

    await adapter.setPowered(false);

    return true;
  }

  /// Asks the platform to turn Bluetooth on.
  @override
  Future<bool> turnOn(
    BmTurnOnRequest request,
  ) async {
    await _initFlutterBlueMax();

    final adapter = _client.adapters.firstOrNull;

    if (adapter == null || adapter.powered == true) {
      return false;
    }

    await adapter.setPowered(true);

    _onTurnOnResponseController.add(
      BmTurnOnResponse(
        userAccepted: true,
      ),
    );

    return true;
  }

  /// Writes a value to a characteristic.
  @override
  Future<bool> writeCharacteristic(
    BmWriteCharacteristicRequest request,
  ) async {
    try {
      await _initFlutterBlueMax();

      final device = _client.devices.singleWhere(
        (device) {
          return device.remoteId == request.remoteId;
        },
      );

      final found = _characteristicOf(
        device,
        serviceUuid: request.serviceUuid,
        characteristicUuid: request.characteristicUuid,
        instanceId: request.instanceId,
      );
      final service = found.service;
      final characteristic = found.characteristic;

      await characteristic.writeValue(
        request.value,
        type: request.writeType == BmWriteType.withResponse
            ? BlueZGattCharacteristicWriteType.request
            : BlueZGattCharacteristicWriteType.command,
      );

      _onCharacteristicWrittenController.add(
        BmCharacteristicData(
          remoteId: device.remoteId,
          serviceUuid: Guid.fromBytes(
            service.uuid.value,
          ),
          characteristicUuid: Guid.fromBytes(
            characteristic.uuid.value,
          ),
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: request.value,
          success: true,
          errorCode: 0,
          errorString: "",
        ),
      );

      return true;
    } catch (e) {
      _onCharacteristicWrittenController.add(
        BmCharacteristicData(
          remoteId: request.remoteId,
          serviceUuid: request.serviceUuid,
          characteristicUuid: request.characteristicUuid,
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: request.value,
          success: false,
          errorCode: 0,
          errorString: e.toString(),
        ),
      );

      return false;
    }
  }

  /// Writes a value to a descriptor.
  @override
  Future<bool> writeDescriptor(
    BmWriteDescriptorRequest request,
  ) async {
    try {
      await _initFlutterBlueMax();

      final device = _client.devices.singleWhere(
        (device) {
          return device.remoteId == request.remoteId;
        },
      );

      final found = _characteristicOf(
        device,
        serviceUuid: request.serviceUuid,
        characteristicUuid: request.characteristicUuid,
        instanceId: request.instanceId,
      );
      final service = found.service;
      final characteristic = found.characteristic;

      final descriptor = characteristic.descriptors.singleWhere(
        (descriptor) {
          final uuid = Guid.fromBytes(
            descriptor.uuid.value,
          );

          return uuid == request.descriptorUuid;
        },
      );

      await descriptor.writeValue(request.value);

      _onDescriptorWrittenController.add(
        BmDescriptorData(
          remoteId: device.remoteId,
          serviceUuid: Guid.fromBytes(
            service.uuid.value,
          ),
          characteristicUuid: Guid.fromBytes(
            characteristic.uuid.value,
          ),
          descriptorUuid: Guid.fromBytes(
            descriptor.uuid.value,
          ),
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: request.value,
          success: true,
          errorCode: 0,
          errorString: "",
        ),
      );

      return true;
    } catch (e) {
      _onDescriptorWrittenController.add(
        BmDescriptorData(
          remoteId: request.remoteId,
          serviceUuid: request.serviceUuid,
          characteristicUuid: request.characteristicUuid,
          descriptorUuid: request.descriptorUuid,
          primaryServiceUuid: null,
          instanceId: request.instanceId,
          value: request.value,
          success: false,
          errorCode: 0,
          errorString: e.toString(),
        ),
      );

      return false;
    }
  }

  /// Registers this implementation as the [FlutterBlueMaxPlatform] instance.
  static void registerWith() {
    FlutterBlueMaxPlatform.instance = FlutterBlueMaxLinux();
  }

  Future<void> _initFlutterBlueMax() async {
    if (_initialized) {
      return;
    }

    _initialized = true;

    await _client.connect();

    _client.devicesChanged.switchMap(
      (devices) {
        if (_logLevel == LogLevel.verbose) {
          FlutterBlueMaxPlatform.log(
            "[FBM-Linux] devices changed ${devices.map((device) => device.remoteId).toList()}",
          );
        }

        return MergeStream(
          devices.map(
            (device) {
              return device.propertiesChanged.switchMap(
                (properties) {
                  if (_logLevel == LogLevel.verbose) {
                    FlutterBlueMaxPlatform.log(
                      "[FBM-Linux] device ${device.remoteId} properties changed $properties",
                    );
                  }

                  final streams = <Stream<void>>[];

                  for (final service in device.gattServices) {
                    for (final characteristic in service.characteristics) {
                      streams.add(
                        characteristic.propertiesChanged.map(
                          (properties) {
                            if (_logLevel == LogLevel.verbose) {
                              FlutterBlueMaxPlatform.log(
                                "[FBM-Linux] device ${device.remoteId} service ${service.uuid} characteristic ${characteristic.uuid} properties changed $properties",
                              );
                            }
                          },
                        ),
                      );
                    }
                  }

                  return MergeStream(streams);
                },
              );
            },
          ),
        );
      },
    ).listen(null);
  }
}

extension on BlueZClient {
  Stream<List<BlueZAdapter>> get adaptersChanged {
    return MergeStream([
      adapterAdded,
      adapterRemoved,
    ]).map(
      (adapter) {
        return adapters;
      },
    ).startWith(adapters);
  }

  Stream<List<BlueZDevice>> get devicesChanged {
    return MergeStream([
      deviceAdded,
      deviceRemoved,
    ]).map(
      (device) {
        return devices;
      },
    ).startWith(devices);
  }
}

extension on BlueZDevice {
  DeviceIdentifier get remoteId {
    return DeviceIdentifier(address);
  }
}

/// A characteristic a request names, see [FlutterBlueMaxLinux._characteristicOf].
typedef _FoundCharacteristic = ({BlueZGattService service, BlueZGattCharacteristic characteristic});

/// Does nothing. The plugin keeps the instance ids of a device itself and replaces them in every service discovery.
@Deprecated("The plugin no longer uses it. It will be removed in the next major version.")
void resetInstanceIds(DeviceIdentifier discoveredDevice) {}

/// Always empty. The plugin no longer keeps characteristics by their instance id.
@Deprecated("The plugin no longer uses it. It will be removed in the next major version.")
Map<int, BlueZGattCharacteristic> instanceIdToCharMap = {};

/// Always empty. The plugin no longer looks instance ids up by the characteristic object.
@Deprecated("The plugin no longer uses it. It will be removed in the next major version.")
Map<BlueZGattCharacteristic, int> charToInstanceIdMap = {};

/// Always empty. It never held an entry.
@Deprecated("The plugin no longer uses it. It will be removed in the next major version.")
Map<int, String> instanceIdToDeviceMap = {};
