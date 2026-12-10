import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/features/family/data/services/family_service.dart';
import 'package:familycare/features/vitals/data/services/ble_gatt_parsers.dart';
import 'package:familycare/features/vitals/data/services/vitals_service.dart';

/// Real-time telemetry container for a paired BLE band.
class BleTelemetryData {
  final int? heartRate;
  final int? spo2;
  final int? bloodPressureSys;
  final int? bloodPressureDia;
  final int? bloodGlucose;
  final double? weight;
  final int? batteryLevel;
  final DateTime lastUpdated;
  final String? deviceName;

  const BleTelemetryData({
    this.heartRate,
    this.spo2,
    this.bloodPressureSys,
    this.bloodPressureDia,
    this.bloodGlucose,
    this.weight,
    this.batteryLevel,
    required this.lastUpdated,
    this.deviceName,
  });

  BleTelemetryData copyWith({
    int? heartRate,
    int? spo2,
    int? bloodPressureSys,
    int? bloodPressureDia,
    int? bloodGlucose,
    double? weight,
    int? batteryLevel,
    DateTime? lastUpdated,
    String? deviceName,
  }) {
    return BleTelemetryData(
      heartRate: heartRate ?? this.heartRate,
      spo2: spo2 ?? this.spo2,
      bloodPressureSys: bloodPressureSys ?? this.bloodPressureSys,
      bloodPressureDia: bloodPressureDia ?? this.bloodPressureDia,
      bloodGlucose: bloodGlucose ?? this.bloodGlucose,
      weight: weight ?? this.weight,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      deviceName: deviceName ?? this.deviceName,
    );
  }
}

/// Static service managing Bluetooth Low Energy health band connectivity,
/// GATT discovery, telemetry subscriptions, auto-reconnect, and throttled persistence.
class BluetoothBandService {
  static bool _initialized = false;

  // Notifiers per memberId
  static final ValueNotifier<Map<String, String>> memberStatusNotifier =
      ValueNotifier<Map<String, String>>({});
  static final ValueNotifier<Map<String, String>> memberErrorNotifier =
      ValueNotifier<Map<String, String>>({});
  static final ValueNotifier<Map<String, BleTelemetryData>>
      memberTelemetryNotifier =
      ValueNotifier<Map<String, BleTelemetryData>>({});

  // Active BLE connections and subscriptions
  static final Map<String, BluetoothDevice> _connectedDevices = {};
  static final Map<String, List<StreamSubscription>> _memberSubscriptions = {};
  static final Map<String, BluetoothCharacteristic> _batteryChars = {};
  static final Map<String, String> _memberPairedDeviceId = {};
  static final Map<String, String> _deviceToMemberMap = {};

  // Reconnection management
  static final Map<String, int> _retryBackoffSeconds = {};
  static final Map<String, Timer?> _reconnectTimers = {};

  // Throttled persistence tracking
  static final Map<String, DateTime> _lastPersistTimes = {};
  static final Map<String, num> _lastPersistValues = {};

  // SharedPreferences keys
  static String _prefsDeviceKey(String memberId) => 'fc_band_device_$memberId';
  static String _prefsNameKey(String memberId) => 'fc_band_name_$memberId';

  // Adapter state stream
  static Stream<BluetoothAdapterState> get adapterStateStream =>
      FlutterBluePlus.adapterState;
  static BluetoothAdapterState get adapterStateNow =>
      FlutterBluePlus.adapterStateNow;

  /// Check if Bluetooth hardware is available on this device.
  static Future<bool> isBluetoothAvailable() async {
    try {
      return await FlutterBluePlus.isSupported;
    } catch (e) {
      debugPrint('BluetoothBandService.isBluetoothAvailable error: $e');
      return false;
    }
  }

  /// Request Bluetooth to be turned on (Android only).
  static Future<void> turnOnBluetooth() async {
    try {
      if (Platform.isAndroid) {
        await FlutterBluePlus.turnOn();
      }
    } catch (e) {
      debugPrint('BluetoothBandService.turnOnBluetooth error: $e');
    }
  }

  /// Check if runtime permissions for BLE are granted.
  static Future<bool> hasPermissions() async {
    if (Platform.isAndroid) {
      final scan = await Permission.bluetoothScan.status;
      final connect = await Permission.bluetoothConnect.status;
      final location = await Permission.locationWhenInUse.status;
      return (scan.isGranted && connect.isGranted) || location.isGranted;
    } else if (Platform.isIOS) {
      final bt = await Permission.bluetooth.status;
      return bt.isGranted;
    }
    return true;
  }

  /// Check if permissions are permanently denied (requiring app settings).
  static Future<bool> isPermissionPermanentlyDenied() async {
    if (Platform.isAndroid) {
      final scan = await Permission.bluetoothScan.status;
      final connect = await Permission.bluetoothConnect.status;
      return scan.isPermanentlyDenied || connect.isPermanentlyDenied;
    } else if (Platform.isIOS) {
      final bt = await Permission.bluetooth.status;
      return bt.isPermanentlyDenied;
    }
    return false;
  }

  /// Request runtime permissions required for BLE scanning and connection.
  static Future<bool> requestPermissions() async {
    try {
      if (Platform.isAndroid) {
        final statuses = await [
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
          Permission.locationWhenInUse,
        ].request();

        final scanOk = statuses[Permission.bluetoothScan]?.isGranted ?? false;
        final connectOk =
            statuses[Permission.bluetoothConnect]?.isGranted ?? false;
        final locOk =
            statuses[Permission.locationWhenInUse]?.isGranted ?? false;

        return (scanOk && connectOk) || locOk;
      } else if (Platform.isIOS) {
        final status = await Permission.bluetooth.request();
        return status.isGranted;
      }
      return true;
    } catch (e) {
      debugPrint('BluetoothBandService.requestPermissions error: $e');
      return false;
    }
  }

  /// Initialize service, load persisted pairings, and setup adapter listeners.
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      for (final member in FamilyService.currentMembers) {
        final savedDeviceId = prefs.getString(_prefsDeviceKey(member.id));
        final savedName = prefs.getString(_prefsNameKey(member.id));
        if (savedDeviceId != null && savedDeviceId.isNotEmpty) {
          _memberPairedDeviceId[member.id] = savedDeviceId;
          _deviceToMemberMap[savedDeviceId] = member.id;
          _updateStatus(member.id, 'disconnected');
          if (savedName != null) {
            _updateTelemetry(
              member.id,
              BleTelemetryData(
                lastUpdated: DateTime.now().subtract(const Duration(hours: 1)),
                deviceName: savedName,
                batteryLevel: member.batteryLevel,
              ),
            );
          }
        }
      }

      // Listen to adapter state changes
      FlutterBluePlus.adapterState.listen((state) {
        debugPrint('BluetoothBandService: adapterState -> $state');
        if (state == BluetoothAdapterState.on) {
          _onBluetoothTurnedOn();
        } else if (state == BluetoothAdapterState.off) {
          for (final memberId in _memberPairedDeviceId.keys) {
            _updateStatus(memberId, 'bluetoothOff');
          }
        }
      });

      // Attempt background auto-reconnect for paired members
      if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on) {
        _attemptAutoReconnectAll();
      }
    } catch (e) {
      debugPrint('BluetoothBandService.init error: $e');
    }
  }

  /// Called when the app resumes from background.
  static Future<void> onAppResume() async {
    debugPrint('BluetoothBandService: onAppResume triggered');
    if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on) {
      _attemptAutoReconnectAll();
    }
  }

  /// Starts a BLE scan for nearby devices.
  /// Stops automatically after [timeout] (default 12 seconds).
  static Stream<List<ScanResult>> scan({
    Duration timeout = const Duration(seconds: 12),
  }) {
    // Stop any existing scan first
    FlutterBluePlus.stopScan().catchError((_) {});

    FlutterBluePlus.startScan(
      timeout: timeout,
      androidUsesFineLocation: false,
    ).catchError((e) {
      debugPrint('BluetoothBandService.scan error: $e');
    });

    return FlutterBluePlus.scanResults.map((results) {
      // Filter out devices with no name
      final named = results.where((r) {
        final name = r.device.platformName.isNotEmpty
            ? r.device.platformName
            : r.advertisementData.advName;
        return name.trim().isNotEmpty;
      }).toList();

      // Sort by RSSI descending (strongest signal first)
      named.sort((a, b) => b.rssi.compareTo(a.rssi));
      return named;
    });
  }

  /// Stop any active BLE scan.
  static Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (e) {
      debugPrint('BluetoothBandService.stopScan error: $e');
    }
  }

  /// Helper to check if an advertised device exposes supported health services.
  static bool isDeviceCompatible(ScanResult result) {
    for (final uuid in result.advertisementData.serviceUuids) {
      if (BleGattUuids.isSupportedHealthService(uuid.str)) {
        return true;
      }
    }
    return false;
  }

  /// Connects to a chosen [BluetoothDevice] for [memberId].
  /// Discovers GATT health services, reads device info, and subscribes to telemetry.
  static Future<bool> connect(BluetoothDevice device, String memberId) async {
    debugPrint(
      'BluetoothBandService: connecting to ${device.remoteId} for member $memberId',
    );

    // Prevent pairing the same device to two family members
    final existingMemberId = _deviceToMemberMap[device.remoteId.str];
    if (existingMemberId != null && existingMemberId != memberId) {
      final existingMember = FamilyService.getMemberById(existingMemberId);
      final memberName = existingMember?.name ?? 'another family member';
      _setError(
        memberId,
        'This device is already paired to $memberName. Please unpair it first.',
      );
      _updateStatus(memberId, 'error');
      return false;
    }

    _updateStatus(memberId, 'connecting');
    _setError(memberId, '');

    try {
      // Stop scan before connecting for reliability
      await stopScan();

      // Connect with 15s timeout
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
        autoConnect: false,
      );

      // Discover GATT services
      final services = await device.discoverServices();

      // Verify that at least one supported health service is present
      bool hasHealthService = false;
      for (final s in services) {
        if (BleGattUuids.isSupportedHealthService(s.serviceUuid.str)) {
          hasHealthService = true;
          break;
        }
      }

      if (!hasHealthService) {
        debugPrint(
          'BluetoothBandService: device has no standard health services. Disconnecting.',
        );
        await device.disconnect().catchError((_) {});
        _setError(
          memberId,
          "This device doesn't share data over standard Bluetooth. Try enabling its health sync, or log vitals manually.",
        );
        _updateStatus(memberId, 'error');
        return false;
      }

      // Read Device Information (Model / Manufacturer)
      String deviceModelName = device.platformName.isNotEmpty
          ? device.platformName
          : 'Health Tracker';

      for (final s in services) {
        if (_matchUuid(s.serviceUuid, BleGattUuids.deviceInformationService)) {
          for (final c in s.characteristics) {
            if (_matchUuid(c.characteristicUuid, BleGattUuids.modelNumberString) &&
                c.properties.read) {
              try {
                final bytes = await c.read().timeout(const Duration(seconds: 3));
                final str = String.fromCharCodes(bytes).trim();
                if (str.isNotEmpty) deviceModelName = str;
              } catch (_) {}
            }
          }
        }
      }

      // Store device in active maps
      _connectedDevices[memberId] = device;
      _memberPairedDeviceId[memberId] = device.remoteId.str;
      _deviceToMemberMap[device.remoteId.str] = memberId;
      _retryBackoffSeconds[memberId] = 1;

      // Persist pairing in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsDeviceKey(memberId), device.remoteId.str);
      await prefs.setString(_prefsNameKey(memberId), deviceModelName);

      // Subscribe to characteristics
      _subscribeToCharacteristics(device, memberId, services, deviceModelName);

      // Monitor connection state
      _listenToConnectionState(device, memberId);

      // Update FamilyMember in FamilyService
      FamilyService.toggleTrackerBand(
        memberId,
        true,
        model: deviceModelName,
      );

      _updateStatus(memberId, 'connected');
      debugPrint(
        'BluetoothBandService: successfully connected & subscribed for $memberId',
      );
      return true;
    } catch (e) {
      debugPrint('BluetoothBandService: connection error for $memberId: $e');
      await device.disconnect().catchError((_) {});
      _setError(
        memberId,
        'Connection failed or timed out. Make sure the band is nearby and powered on.',
      );
      _updateStatus(memberId, 'error');
      return false;
    }
  }

  /// Disconnect and unpair the tracker band for [memberId].
  static Future<void> disconnect(String memberId) async {
    debugPrint('BluetoothBandService: disconnect requested for $memberId');

    // Cancel reconnect timer
    _reconnectTimers[memberId]?.cancel();
    _reconnectTimers.remove(memberId);
    _retryBackoffSeconds.remove(memberId);

    // Cancel characteristic subscriptions
    final subs = _memberSubscriptions.remove(memberId);
    if (subs != null) {
      for (final sub in subs) {
        await sub.cancel().catchError((_) {});
      }
    }

    // Disconnect device
    final device = _connectedDevices.remove(memberId);
    if (device != null) {
      await device.disconnect().catchError((_) {});
    }

    _batteryChars.remove(memberId);

    // Remove from paired maps and SharedPreferences
    final pairedId = _memberPairedDeviceId.remove(memberId);
    if (pairedId != null) {
      _deviceToMemberMap.remove(pairedId);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsDeviceKey(memberId));
      await prefs.remove(_prefsNameKey(memberId));
    } catch (e) {
      debugPrint('BluetoothBandService.disconnect prefs error: $e');
    }

    _updateStatus(memberId, 'disconnected');
    _setError(memberId, '');
  }

  /// Trigger an immediate on-demand telemetry read or reconnect.
  static Future<bool> triggerOnDemandRead(String memberId) async {
    final device = _connectedDevices[memberId];
    if (device == null || !device.isConnected) {
      // Try a fast reconnect attempt if paired
      final pairedId = _memberPairedDeviceId[memberId];
      if (pairedId != null) {
        final reconnected = await _reconnectMember(memberId, pairedId);
        if (!reconnected) return false;
      } else {
        return false;
      }
    }

    // Read battery if characteristic is available
    final batteryChar = _batteryChars[memberId];
    if (batteryChar != null && batteryChar.properties.read) {
      try {
        final bytes = await batteryChar.read().timeout(const Duration(seconds: 3));
        _handleBattery(memberId, bytes);
      } catch (e) {
        debugPrint('BluetoothBandService.triggerOnDemandRead battery read error: $e');
      }
    }

    // Check if we have received telemetry
    final current = memberTelemetryNotifier.value[memberId];
    if (current != null) {
      // Force persist current telemetry to VitalsService
      await _persistTelemetry(memberId, current, force: true);

      // Update member lastSyncTime
      final member = FamilyService.getMemberById(memberId);
      if (member != null) {
        final updated = member.copyWith(
          lastSyncTime: 'Just now',
          batteryLevel: current.batteryLevel ?? member.batteryLevel,
        );
        FamilyService.updateMember(updated);
      }
      return true;
    }

    return false;
  }

  /// Returns true if the member currently has an active connected BLE device.
  static bool isMemberConnected(String memberId) {
    final dev = _connectedDevices[memberId];
    return dev != null && dev.isConnected;
  }

  /// Get status for a given memberId (defaults to 'disconnected').
  static String getStatus(String memberId) {
    return memberStatusNotifier.value[memberId] ?? 'disconnected';
  }

  /// Get last error string for a given memberId.
  static String? getLastError(String memberId) {
    return memberErrorNotifier.value[memberId];
  }

  /// Get live telemetry for a given memberId.
  static BleTelemetryData? getTelemetry(String memberId) {
    return memberTelemetryNotifier.value[memberId];
  }

  // ==========================================================================
  // Internal Telemetry Handling & Subscriptions
  // ==========================================================================

  static void _subscribeToCharacteristics(
    BluetoothDevice device,
    String memberId,
    List<BluetoothService> services,
    String modelName,
  ) {
    final subs = <StreamSubscription>[];

    // Initial telemetry entry
    _updateTelemetry(
      memberId,
      BleTelemetryData(
        lastUpdated: DateTime.now(),
        deviceName: modelName,
      ),
    );

    for (final s in services) {
      // Heart Rate Service (0x180D)
      if (_matchUuid(s.serviceUuid, BleGattUuids.heartRateService)) {
        for (final c in s.characteristics) {
          if (_matchUuid(c.characteristicUuid, BleGattUuids.heartRateMeasurement)) {
            if (c.properties.notify) {
              c.setNotifyValue(true).catchError((_) => false);
              final sub = c.lastValueStream.listen((data) {
                _handleHeartRate(memberId, data);
              });
              subs.add(sub);
            }
          }
        }
      }

      // Battery Service (0x180F)
      if (_matchUuid(s.serviceUuid, BleGattUuids.batteryService)) {
        for (final c in s.characteristics) {
          if (_matchUuid(c.characteristicUuid, BleGattUuids.batteryLevel)) {
            _batteryChars[memberId] = c;
            // Read initial battery level
            if (c.properties.read) {
              c.read().then((data) => _handleBattery(memberId, data)).catchError((_) => <int>[]);
            }
            if (c.properties.notify) {
              c.setNotifyValue(true).catchError((_) => false);
              final sub = c.lastValueStream.listen((data) {
                _handleBattery(memberId, data);
              });
              subs.add(sub);
            }
          }
        }
      }

      // Pulse Oximeter Service (0x1822)
      if (_matchUuid(s.serviceUuid, BleGattUuids.pulseOximeterService)) {
        for (final c in s.characteristics) {
          if (_matchUuid(c.characteristicUuid, BleGattUuids.pulseOximeterContinuous) ||
              _matchUuid(c.characteristicUuid, BleGattUuids.pulseOximeterSpotCheck)) {
            if (c.properties.notify) {
              c.setNotifyValue(true).catchError((_) => false);
              final sub = c.lastValueStream.listen((data) {
                _handlePulseOximeter(memberId, data);
              });
              subs.add(sub);
            }
          }
        }
      }

      // Blood Pressure Service (0x1810)
      if (_matchUuid(s.serviceUuid, BleGattUuids.bloodPressureService)) {
        for (final c in s.characteristics) {
          if (_matchUuid(c.characteristicUuid, BleGattUuids.bloodPressureMeasurement)) {
            if (c.properties.indicate || c.properties.notify) {
              c.setNotifyValue(true).catchError((_) => false);
              final sub = c.lastValueStream.listen((data) {
                _handleBloodPressure(memberId, data);
              });
              subs.add(sub);
            }
          }
        }
      }

      // Glucose Service (0x1808)
      if (_matchUuid(s.serviceUuid, BleGattUuids.glucoseService)) {
        for (final c in s.characteristics) {
          if (_matchUuid(c.characteristicUuid, BleGattUuids.glucoseMeasurement)) {
            if (c.properties.notify || c.properties.indicate) {
              c.setNotifyValue(true).catchError((_) => false);
              final sub = c.lastValueStream.listen((data) {
                _handleGlucose(memberId, data);
              });
              subs.add(sub);
            }
          }
        }
      }

      // Weight Scale Service (0x181D)
      if (_matchUuid(s.serviceUuid, BleGattUuids.weightScaleService)) {
        for (final c in s.characteristics) {
          if (_matchUuid(c.characteristicUuid, BleGattUuids.weightMeasurement)) {
            if (c.properties.indicate || c.properties.notify) {
              c.setNotifyValue(true).catchError((_) => false);
              final sub = c.lastValueStream.listen((data) {
                _handleWeight(memberId, data);
              });
              subs.add(sub);
            }
          }
        }
      }
    }

    _memberSubscriptions[memberId] = subs;
  }

  static void _handleHeartRate(String memberId, List<int> bytes) {
    final parsed = parseHeartRate(bytes);
    if (parsed == null) return;

    if (!BleVitalsValidator.isValidHeartRate(parsed.heartRate)) {
      return;
    }

    final cur = _getOrCreateTelemetry(memberId);
    final updated = cur.copyWith(
      heartRate: parsed.heartRate,
      lastUpdated: DateTime.now(),
    );
    _updateTelemetry(memberId, updated);

    // Immediate UI update in FamilyService
    final member = FamilyService.getMemberById(memberId);
    if (member != null) {
      final updatedMember = member.copyWith(
        lastSyncTime: 'Just now',
      );
      FamilyService.updateMember(updatedMember);
    }

    // Check throttle & persist
    _checkAndPersistHeartRate(memberId, parsed.heartRate, updated);
  }

  static void _handleBattery(String memberId, List<int> bytes) {
    final level = parseBatteryLevel(bytes);
    if (level == null) return;

    final cur = _getOrCreateTelemetry(memberId);
    final updated = cur.copyWith(
      batteryLevel: level,
      lastUpdated: DateTime.now(),
    );
    _updateTelemetry(memberId, updated);

    // Update member battery level in FamilyService
    final member = FamilyService.getMemberById(memberId);
    if (member != null && member.batteryLevel != level) {
      final updatedMember = member.copyWith(
        batteryLevel: level,
        lastSyncTime: 'Just now',
      );
      FamilyService.updateMember(updatedMember);
    }
  }

  static void _handlePulseOximeter(String memberId, List<int> bytes) {
    final parsed = parsePulseOximeterContinuous(bytes) ??
        parsePulseOximeterSpotCheck(bytes);
    if (parsed == null) return;

    if (!BleVitalsValidator.isValidSpO2(parsed.spo2)) {
      return;
    }

    final cur = _getOrCreateTelemetry(memberId);
    final updated = cur.copyWith(
      spo2: parsed.spo2,
      lastUpdated: DateTime.now(),
    );
    _updateTelemetry(memberId, updated);

    _persistTelemetryThrottled(memberId, 'spo2', updated);
  }

  static void _handleBloodPressure(String memberId, List<int> bytes) {
    final parsed = parseBloodPressure(bytes);
    if (parsed == null) return;

    if (!BleVitalsValidator.isValidBloodPressure(
      parsed.systolic,
      parsed.diastolic,
    )) {
      return;
    }

    final cur = _getOrCreateTelemetry(memberId);
    final updated = cur.copyWith(
      bloodPressureSys: parsed.systolic,
      bloodPressureDia: parsed.diastolic,
      lastUpdated: DateTime.now(),
    );
    _updateTelemetry(memberId, updated);

    _persistTelemetryThrottled(memberId, 'bp', updated);
  }

  static void _handleGlucose(String memberId, List<int> bytes) {
    final parsed = parseGlucose(bytes);
    if (parsed == null) return;

    if (!BleVitalsValidator.isValidGlucose(parsed.glucoseMgDl)) {
      return;
    }

    final cur = _getOrCreateTelemetry(memberId);
    final updated = cur.copyWith(
      bloodGlucose: parsed.glucoseMgDl,
      lastUpdated: DateTime.now(),
    );
    _updateTelemetry(memberId, updated);

    _persistTelemetryThrottled(memberId, 'glucose', updated);
  }

  static void _handleWeight(String memberId, List<int> bytes) {
    final parsed = parseWeight(bytes);
    if (parsed == null) return;

    if (!BleVitalsValidator.isValidWeight(parsed.weightKg)) {
      return;
    }

    final cur = _getOrCreateTelemetry(memberId);
    final updated = cur.copyWith(
      weight: parsed.weightKg,
      lastUpdated: DateTime.now(),
    );
    _updateTelemetry(memberId, updated);

    _persistTelemetryThrottled(memberId, 'weight', updated);
  }

  // ==========================================================================
  // Persistence Throttling
  // ==========================================================================

  static void _checkAndPersistHeartRate(
    String memberId,
    int heartRate,
    BleTelemetryData data,
  ) {
    final key = '$memberId:hr';
    final now = DateTime.now();
    final lastTime = _lastPersistTimes[key];
    final lastVal = _lastPersistValues[key];

    bool shouldPersist = false;

    if (lastTime == null) {
      shouldPersist = true;
    } else {
      final elapsed = now.difference(lastTime);
      final diff = lastVal != null ? (heartRate - lastVal).abs() : 0;
      // Persist at most once per 5 min OR if HR jumped > 15 bpm
      if (elapsed >= const Duration(minutes: 5) || diff > 15) {
        shouldPersist = true;
      }
    }

    if (shouldPersist) {
      _lastPersistTimes[key] = now;
      _lastPersistValues[key] = heartRate;
      _persistTelemetry(memberId, data);
    }
  }

  static void _persistTelemetryThrottled(
    String memberId,
    String metric,
    BleTelemetryData data,
  ) {
    final key = '$memberId:$metric';
    final now = DateTime.now();
    final lastTime = _lastPersistTimes[key];

    if (lastTime == null || now.difference(lastTime) >= const Duration(minutes: 5)) {
      _lastPersistTimes[key] = now;
      _persistTelemetry(memberId, data);
    }
  }

  static Future<void> _persistTelemetry(
    String memberId,
    BleTelemetryData data, {
    bool force = false,
  }) async {
    final member = FamilyService.getMemberById(memberId);
    if (member == null) return;

    final latest = VitalsService.getLatestForMember(member.name);

    await VitalsService.logVital(
      memberName: member.name,
      bloodPressureSys: data.bloodPressureSys ?? latest?.bloodPressureSys ?? 120,
      bloodPressureDia: data.bloodPressureDia ?? latest?.bloodPressureDia ?? 80,
      bloodGlucose: data.bloodGlucose ?? latest?.bloodGlucose ?? 95,
      heartRate: data.heartRate ?? latest?.heartRate ?? 72,
      spo2: data.spo2 ?? latest?.spo2 ?? 98,
      weight: data.weight ?? latest?.weight ?? 65.0,
      notes: 'Auto-recorded via ${data.deviceName ?? "BLE Band"}',
      source: 'band',
    );
  }

  // ==========================================================================
  // Connection Monitoring & Auto-Reconnect
  // ==========================================================================

  static void _listenToConnectionState(
    BluetoothDevice device,
    String memberId,
  ) {
    device.connectionState.listen((state) {
      debugPrint(
        'BluetoothBandService: connectionState for $memberId (${device.remoteId}) -> $state',
      );
      if (state == BluetoothConnectionState.disconnected) {
        _connectedDevices.remove(memberId);
        _batteryChars.remove(memberId);

        // If member is still paired, schedule auto-reconnect with exponential backoff
        if (_memberPairedDeviceId.containsKey(memberId)) {
          _updateStatus(memberId, 'disconnected');
          _scheduleReconnect(memberId);
        }
      } else if (state == BluetoothConnectionState.connected) {
        _retryBackoffSeconds[memberId] = 1;
        _updateStatus(memberId, 'connected');
      }
    });
  }

  static void _scheduleReconnect(String memberId) {
    // If an existing reconnect is queued, don't duplicate
    if (_reconnectTimers[memberId]?.isActive ?? false) return;

    final currentBackoff = _retryBackoffSeconds[memberId] ?? 1;
    // Exponential backoff: 1s, 2s, 4s, 8s, 16s, max 30s
    final nextBackoff = (currentBackoff * 2).clamp(1, 30);
    _retryBackoffSeconds[memberId] = nextBackoff;

    debugPrint(
      'BluetoothBandService: scheduling reconnect for $memberId in ${currentBackoff}s',
    );

    _reconnectTimers[memberId] = Timer(Duration(seconds: currentBackoff), () async {
      final pairedId = _memberPairedDeviceId[memberId];
      if (pairedId != null && !_connectedDevices.containsKey(memberId)) {
        await _reconnectMember(memberId, pairedId);
      }
    });
  }

  static Future<bool> _reconnectMember(String memberId, String deviceId) async {
    try {
      debugPrint(
        'BluetoothBandService: background reconnecting $memberId to $deviceId',
      );
      _updateStatus(memberId, 'connecting');

      final device = BluetoothDevice.fromId(deviceId);
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 10),
        autoConnect: false,
      );

      final services = await device.discoverServices();
      final prefs = await SharedPreferences.getInstance();
      final modelName = prefs.getString(_prefsNameKey(memberId)) ??
          (device.platformName.isNotEmpty
              ? device.platformName
              : 'Health Tracker');

      _connectedDevices[memberId] = device;
      _subscribeToCharacteristics(device, memberId, services, modelName);
      _listenToConnectionState(device, memberId);

      _updateStatus(memberId, 'connected');
      _retryBackoffSeconds[memberId] = 1;
      return true;
    } catch (e) {
      debugPrint('BluetoothBandService: reconnect failed for $memberId: $e');
      _updateStatus(memberId, 'disconnected');
      return false;
    }
  }

  static void _attemptAutoReconnectAll() {
    for (final entry in _memberPairedDeviceId.entries) {
      final memberId = entry.key;
      final deviceId = entry.value;
      if (!_connectedDevices.containsKey(memberId)) {
        _reconnectMember(memberId, deviceId);
      }
    }
  }

  static void _onBluetoothTurnedOn() {
    for (final memberId in _memberPairedDeviceId.keys) {
      if (!_connectedDevices.containsKey(memberId)) {
        _updateStatus(memberId, 'disconnected');
      }
    }
    _attemptAutoReconnectAll();
  }

  // ==========================================================================
  // Helper State Notifiers
  // ==========================================================================

  static void _updateStatus(String memberId, String status) {
    final next = Map<String, String>.from(memberStatusNotifier.value);
    next[memberId] = status;
    memberStatusNotifier.value = next;
  }

  static void _setError(String memberId, String error) {
    final next = Map<String, String>.from(memberErrorNotifier.value);
    if (error.isEmpty) {
      next.remove(memberId);
    } else {
      next[memberId] = error;
    }
    memberErrorNotifier.value = next;
  }

  static void _updateTelemetry(String memberId, BleTelemetryData data) {
    final next =
        Map<String, BleTelemetryData>.from(memberTelemetryNotifier.value);
    next[memberId] = data;
    memberTelemetryNotifier.value = next;
  }

  static BleTelemetryData _getOrCreateTelemetry(String memberId) {
    return memberTelemetryNotifier.value[memberId] ??
        BleTelemetryData(lastUpdated: DateTime.now());
  }

  static bool _matchUuid(Guid guid, String shortUuid) {
    final clean = guid.str.toLowerCase().replaceAll('-', '');
    final target = shortUuid.toLowerCase().replaceAll('-', '');
    return clean == target ||
        clean == '0000$target' '00001000800000805f9b34fb' ||
        clean.startsWith('0000$target') ||
        clean == target.padLeft(8, '0');
  }
}
