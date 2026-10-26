import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/models/health_record_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/sync_queue_service.dart';

class RecordService {
  static String get _keyRecords => '${AuthService.storagePrefix}fc_records_v1';
  static String get _keySeeded => '${AuthService.storagePrefix}fc_seeded_v1';

  static final List<HealthRecordModel> _records = [];
  static final ValueNotifier<List<HealthRecordModel>> recordsNotifier =
      ValueNotifier<List<HealthRecordModel>>(List.unmodifiable(_records));

  /// Filtered records (Caregivers see only assigned members)
  static List<HealthRecordModel> get currentRecords {
    final user = AuthService.currentUser;
    if (user.role == 'CAREGIVER') {
      final assignedNames = FamilyService.currentMembers.map((m) => m.name.toLowerCase()).toList();
      return List.unmodifiable(
        _records.where((r) => assignedNames.any((n) => r.memberName.toLowerCase().contains(n))).toList(),
      );
    }
    return List.unmodifiable(_records);
  }

  /// Raw full records list
  static List<HealthRecordModel> get rawAllRecords => List.unmodifiable(_records);

  /// Clear in-memory cache on sign-out
  static void clearMemory() {
    _records.clear();
    recordsNotifier.value = List.unmodifiable(_records);
  }

  static void _updateNotifier() {
    recordsNotifier.value = currentRecords;
  }

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;
    final isGuest = AuthService.isGuest;

    _records.clear();
    if (!isSeeded) {
      if (isGuest && AppConfig.kSeedDemoData) {
        _records.addAll(MockDataStore.getInitialRecords());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyRecords);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                _records.add(HealthRecordModel.fromJson(item));
              }
            }
          }
        } catch (_) {
          if (isGuest && AppConfig.kSeedDemoData) {
            _records.addAll(MockDataStore.getInitialRecords());
          }
        }
      } else if (isGuest && AppConfig.kSeedDemoData) {
        _records.addAll(MockDataStore.getInitialRecords());
        await _persist();
      }
    }

    _updateNotifier();
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_records.map((r) => r.toJson()).toList());
      await prefs.setString(_keyRecords, jsonStr);
    } catch (_) {}
  }


  static Future<List<HealthRecordModel>> fetchRecords() async {
    final response = await ApiClient.request(ApiEndpoints.records);
    if (response != null && response is List) {
      _records.clear();
      for (final item in response) {
        if (item is Map<String, dynamic>) {
          _records.add(HealthRecordModel.fromJson(item));
        }
      }
      recordsNotifier.value = List.unmodifiable(_records);
      await _persist();
    }
    return currentRecords;
  }

  static List<HealthRecordModel> getByCategory(String category) {
    if (category == 'All' || category.isEmpty) return currentRecords;
    return _records
        .where((r) => r.category.toLowerCase() == category.toLowerCase())
        .toList();
  }

  static List<HealthRecordModel> getForMember(String memberName) {
    if (memberName == 'All' || memberName.isEmpty) return currentRecords;
    return _records
        .where((r) => r.memberName.toLowerCase().contains(memberName.toLowerCase()))
        .toList();
  }

  static Future<bool> addRecord(HealthRecordModel record) async {
    _records.insert(0, record);
    _updateNotifier();
    await _persist();

    // Backend sync; queue if offline
    final result = await ApiClient.requestDetailed(
      ApiEndpoints.addRecord,
      method: 'POST',
      body: record.toJson(),
    );
    if (result.isNetworkError || result.statusCode == 0) {
      await SyncQueueService.enqueue(
        endpoint: ApiEndpoints.addRecord,
        method: 'POST',
        body: record.toJson(),
      );
    }
    return true;
  }

  static Future<bool> updateRecord(HealthRecordModel record) async {
    final index = _records.indexWhere((r) => r.id == record.id);
    if (index != -1) {
      _records[index] = record;
      _updateNotifier();
      await _persist();

      // Backend sync
      await ApiClient.request(
        '${ApiEndpoints.records}/${record.id}',
        method: 'PUT',
        body: record.toJson(),
      );
      return true;
    }
    return false;
  }

  static Future<bool> deleteRecord(String recordId) async {
    final initialLength = _records.length;
    _records.removeWhere((r) => r.id == recordId);
    if (_records.length != initialLength) {
      _updateNotifier();
      await _persist();

      // Backend sync
      await ApiClient.request(
        '${ApiEndpoints.records}/$recordId',
        method: 'DELETE',
      );
      return true;
    }
    return false;
  }


  /// Format raw file byte length into human-readable representation
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Save a real document into app private storage
  static Future<HealthRecordModel> saveRealFileRecord({
    required String title,
    required String category,
    required String memberName,
    required String sourceFilePath,
    String? customFileType,
  }) async {
    final originalFile = File(sourceFilePath);
    final ext = sourceFilePath.contains('.')
        ? sourceFilePath.split('.').last.toUpperCase()
        : 'DOC';
    final bytes = await originalFile.length();
    final fileSize = formatBytes(bytes);

    final appDocDir = await getApplicationDocumentsDirectory();
    final recordsDir = Directory('${appDocDir.path}/medical_records');
    if (!await recordsDir.exists()) {
      await recordsDir.create(recursive: true);
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final originalName = originalFile.uri.pathSegments.isNotEmpty
        ? originalFile.uri.pathSegments.last
        : 'file';
    final destinationFile = File('${recordsDir.path}/rec_${timestamp}_$originalName');
    await originalFile.copy(destinationFile.path);

    final record = HealthRecordModel(
      id: 'rec-$timestamp',
      title: title,
      category: category,
      date: 'Today, Just Now',
      fileSize: fileSize,
      memberName: memberName,
      doctorNotes: 'Stored privately on this device.',
      fileType: customFileType ?? ext,
      localPath: destinationFile.path,
    );

    await addRecord(record);
    return record;
  }

  /// Open real file with OpenFilex
  static Future<void> openRecord(BuildContext context, HealthRecordModel record) async {
    if (record.localPath == null || record.localPath!.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File not available on this device (demo or unlinked record).'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final file = File(record.localPath!);
    if (!await file.exists()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File not found in local device storage.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    try {
      final result = await OpenFilex.open(record.localPath!);
      if (result.type != ResultType.done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file: ${result.message}'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to open file: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  /// Deprecated simulator wrapper - use [saveRealFileRecord]
  @Deprecated('Use saveRealFileRecord instead')
  static Future<HealthRecordModel> simulateUpload({
    required String title,
    required String category,
    required String memberName,
    required String fileType,
    String fileSize = '3.8 MB',
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));

    final record = HealthRecordModel(
      id: 'rec-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      category: category,
      date: 'Today, Just Now',
      fileSize: fileSize,
      memberName: memberName,
      doctorNotes: 'Stored privately on this device.',
      fileType: fileType,
    );

    await addRecord(record);
    return record;
  }
}
