import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/health_record_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/sync_queue_service.dart';

class RecordService {
  static String get _keyRecords {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_records_v1_$uid' : 'fc_records_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_records_seeded_v1_$uid'
        : 'fc_records_seeded_v1';
  }

  static final List<HealthRecordModel> _records = [];
  static final ValueNotifier<List<HealthRecordModel>> recordsNotifier =
      ValueNotifier<List<HealthRecordModel>>(List.unmodifiable(_records));

  static List<HealthRecordModel> get currentRecords =>
      List.unmodifiable(_records);

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      _records.clear();
      if (AppConfig.kSeedDemoData) {
        _records.addAll(MockDataStore.getInitialRecords());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyRecords);
      _records.clear();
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
        } catch (e) {
          debugPrint('RecordService: parse error in stored records: $e');
          if (AppConfig.kSeedDemoData) {
            _records.addAll(MockDataStore.getInitialRecords());
          }
        }
      } else if (AppConfig.kSeedDemoData) {
        _records.addAll(MockDataStore.getInitialRecords());
        await _persist();
      }
    }

    recordsNotifier.value = List.unmodifiable(_records);

    // Pull from Supabase if online
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      fetchRecords();
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_records.map((r) => r.toJson()).toList());
      await prefs.setString(_keyRecords, jsonStr);
    } catch (e) {
      debugPrint('RecordService: persist error: $e');
    }
  }

  /// Wipe all local records data
  static Future<void> clearData() async {
    _records.clear();
    recordsNotifier.value = List.unmodifiable(_records);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyRecords);
      await prefs.remove(_keySeeded);
    } catch (e) {
      debugPrint('RecordService: clearData error: $e');
    }
  }

  static Future<List<HealthRecordModel>> fetchRecords() async {
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.healthRecords)
            .select();

        if (rows.isNotEmpty) {
          // Keep local cached paths if already downloaded
          final Map<String, String?> existingLocalPaths = {
            for (final r in _records)
              if (r.localPath != null) r.id: r.localPath,
          };

          _records.clear();
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              final id = row['id']?.toString() ?? '';
              _records.add(
                SupabaseTables.healthRecordFromRow(
                  row,
                  cachedLocalPath: existingLocalPaths[id],
                ),
              );
            }
          }
          recordsNotifier.value = List.unmodifiable(_records);
          await _persist();
          return currentRecords;
        }
      } catch (e) {
        debugPrint('RecordService: fetchRecords error from Supabase: $e');
      }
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
        .where(
          (r) => r.memberName.toLowerCase().contains(memberName.toLowerCase()),
        )
        .toList();
  }

  static Future<bool> addRecord(HealthRecordModel record) async {
    try {
      final recordWithId = record.id.isEmpty
          ? record.copyWith(id: IdUtils.newUuid())
          : record;

      _records.insert(0, recordWithId);
      recordsNotifier.value = List.unmodifiable(_records);
      await _persist();

      final userId = AuthService.currentUser.id;
      if (userId.isNotEmpty) {
        final row = SupabaseTables.healthRecordToRow(
          recordWithId,
          userId,
          storagePath: recordWithId.storagePath,
        );

        if (SupabaseConfig.isConfigured) {
          try {
            await SupabaseConfig.client
                .from(SupabaseTables.healthRecords)
                .upsert(row, onConflict: 'id');
            return true;
          } catch (e) {
            debugPrint('RecordService: addRecord remote sync error: $e');
          }
        }

        await SyncQueueService.enqueue(
          table: SupabaseTables.healthRecords,
          action: 'upsert',
          payload: row,
          recordId: recordWithId.id,
        );
      }
      return true;
    } catch (e) {
      debugPrint('RecordService: addRecord error: $e');
      return false;
    }
  }

  static Future<bool> updateRecord(HealthRecordModel record) async {
    final index = _records.indexWhere((r) => r.id == record.id);
    if (index != -1) {
      _records[index] = record;
      recordsNotifier.value = List.unmodifiable(_records);
      await _persist();

      final userId = AuthService.currentUser.id;
      if (SupabaseConfig.isConfigured && userId.isNotEmpty) {
        final row = SupabaseTables.healthRecordToRow(
          record,
          userId,
          storagePath: record.storagePath,
        );
        SupabaseConfig.client
            .from(SupabaseTables.healthRecords)
            .upsert(row, onConflict: 'id')
            .catchError((e) {
              debugPrint('RecordService: updateRecord remote error: $e');
            });
      }
      return true;
    }
    return false;
  }

  static Future<bool> deleteRecord(String recordId) async {
    final index = _records.indexWhere((r) => r.id == recordId);
    if (index != -1) {
      final removed = _records.removeAt(index);
      recordsNotifier.value = List.unmodifiable(_records);
      await _persist();

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        try {
          await SupabaseConfig.client
              .from(SupabaseTables.healthRecords)
              .delete()
              .eq('id', recordId);

          // Delete from storage if storagePath exists
          if (removed.storagePath != null && removed.storagePath!.isNotEmpty) {
            await SupabaseConfig.client.storage
                .from(SupabaseTables.storageBucketHealthVault)
                .remove([removed.storagePath!]);
          }
        } catch (e) {
          debugPrint('RecordService: deleteRecord remote error: $e');
          await SyncQueueService.enqueue(
            table: SupabaseTables.healthRecords,
            action: 'delete',
            payload: {'id': recordId},
            recordId: recordId,
          );
        }
      }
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

  /// Save a real document into app private storage and securely upload to Supabase health_vault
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

    final recordId = IdUtils.newUuid();
    final originalName = originalFile.uri.pathSegments.isNotEmpty
        ? originalFile.uri.pathSegments.last
        : 'file';
    final destinationFile = File(
      '${recordsDir.path}/rec_${DateTime.now().millisecondsSinceEpoch}_$originalName',
    );
    await originalFile.copy(destinationFile.path);

    String? remoteStoragePath;
    final userId = AuthService.currentUser.id;

    // Upload to private Supabase health_vault storage bucket
    if (SupabaseConfig.isConfigured && userId.isNotEmpty) {
      try {
        remoteStoragePath = '$userId/${recordId}_$originalName';
        await SupabaseConfig.client.storage
            .from(SupabaseTables.storageBucketHealthVault)
            .upload(remoteStoragePath, destinationFile);
      } catch (e) {
        debugPrint('RecordService: storage upload note: $e');
      }
    }

    final record = HealthRecordModel(
      id: recordId,
      title: title,
      category: category,
      date: 'Today, Just Now',
      fileSize: fileSize,
      memberName: memberName,
      doctorNotes: 'Stored privately in FamilyCare Vault.',
      fileType: customFileType ?? ext,
      localPath: destinationFile.path,
      storagePath: remoteStoragePath,
    );

    await addRecord(record);
    return record;
  }

  /// Open real file with OpenFilex, downloading from health_vault storage bucket if needed
  static Future<void> openRecord(
    BuildContext context,
    HealthRecordModel record,
  ) async {
    String? effectivePath = record.localPath;

    // If file is not present locally, but remote storagePath exists, download from Supabase Storage
    if ((effectivePath == null || !await File(effectivePath).exists()) &&
        record.storagePath != null &&
        record.storagePath!.isNotEmpty &&
        SupabaseConfig.isConfigured) {
      try {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Downloading document from private vault...'),
              duration: Duration(seconds: 2),
            ),
          );
        }

        final appDocDir = await getApplicationDocumentsDirectory();
        final recordsDir = Directory('${appDocDir.path}/medical_records');
        if (!await recordsDir.exists()) {
          await recordsDir.create(recursive: true);
        }

        final fileName = record.storagePath!.split('/').last;
        final targetFile = File('${recordsDir.path}/$fileName');

        final Uint8List fileBytes = await SupabaseConfig.client.storage
            .from(SupabaseTables.storageBucketHealthVault)
            .download(record.storagePath!);

        await targetFile.writeAsBytes(fileBytes);
        effectivePath = targetFile.path;

        // Update local path in model
        final updatedRecord = record.copyWith(localPath: effectivePath);
        final idx = _records.indexWhere((r) => r.id == record.id);
        if (idx != -1) {
          _records[idx] = updatedRecord;
          recordsNotifier.value = List.unmodifiable(_records);
          _persist();
        }
      } catch (e) {
        debugPrint('RecordService: download from vault failed: $e');
      }
    }

    if (effectivePath == null || effectivePath.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'File not available on this device (demo or unlinked record).',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final file = File(effectivePath);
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
      final result = await OpenFilex.open(effectivePath);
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
    final record = HealthRecordModel(
      id: IdUtils.newUuid(),
      title: title,
      category: category,
      date: 'Today, Just Now',
      fileSize: fileSize,
      memberName: memberName,
      doctorNotes: 'Stored privately in FamilyCare Vault.',
      fileType: fileType,
    );

    await addRecord(record);
    return record;
  }
}
