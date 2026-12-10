import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/family/data/services/family_service.dart';
import 'package:familycare/features/records/data/models/health_record_model.dart';
import 'package:familycare/services/sync_queue_service.dart';

class RecordService {
  static String get _keyRecords {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_health_records_$uid' : 'fc_health_records_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_records_seeded_$uid' : 'fc_records_seeded_v1';
  }

  static final List<HealthRecordModel> _records = [];
  static final ValueNotifier<List<HealthRecordModel>> recordsNotifier =
      ValueNotifier<List<HealthRecordModel>>([]);

  static List<HealthRecordModel> get currentRecords => List.unmodifiable(_records);

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyRecords);

      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        _records
          ..clear()
          ..addAll(decoded.map((e) => HealthRecordModel.fromJson(Map<String, dynamic>.from(e as Map))));
      } else {
        _records.clear();
        await prefs.setBool(_keySeeded, true);
      }

      recordsNotifier.value = List.from(_records);

      if (ApiClient.baseUrl.isNotEmpty && AuthService.currentUser.id.isNotEmpty) {
        unawaited(fetchRecords());
      }
    } catch (e) {
      debugPrint('RecordService init error: $e');
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyRecords,
        jsonEncode(_records.map((r) => r.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('RecordService persist error: $e');
    }
  }

  static void resetMemory() {
    _records.clear();
    recordsNotifier.value = [];
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) {
      await prefs.remove(_keyRecords);
      await prefs.remove(_keySeeded);
    }
    resetMemory();
  }

  static String _mapCategoryFromBackend(String? type) {
    switch ((type ?? '').trim().toUpperCase()) {
      case 'PRESCRIPTION':
        return 'Prescriptions';
      case 'LAB_REPORT':
        return 'Lab Reports';
      case 'DISCHARGE':
        return 'Discharge Summaries';
      case 'VACCINATION':
        return 'Vaccine Cards';
      case 'INSURANCE':
        return 'Insurance';
      default:
        return 'Other';
    }
  }

  static String _mapCategoryToBackend(String category) {
    switch (category.trim().toLowerCase()) {
      case 'prescriptions':
      case 'prescription':
        return 'PRESCRIPTION';
      case 'lab reports':
      case 'lab_report':
        return 'LAB_REPORT';
      case 'discharge summaries':
      case 'discharge':
        return 'DISCHARGE';
      case 'vaccine cards':
      case 'vaccination':
        return 'VACCINATION';
      case 'insurance':
        return 'INSURANCE';
      default:
        return 'OTHER';
    }
  }

  static String _inferFileType(String? fileName) {
    if (fileName == null || !fileName.contains('.')) return 'PDF';
    final ext = fileName.split('.').last.toUpperCase();
    return ext.isEmpty ? 'PDF' : ext;
  }

  static String _normalizeRecordDate(String? rawDate) {
    if (rawDate != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDate.trim())) {
      return rawDate.trim();
    }
    final parsed = rawDate != null ? DateTime.tryParse(rawDate) : null;
    final dt = parsed ?? DateTime.now();
    return '${dt.year.toString().padLeft(4, '0')}-'
        '${dt.month.toString().padLeft(2, '0')}-'
        '${dt.day.toString().padLeft(2, '0')}';
  }

  static HealthRecordModel _fromApiDto(Map<String, dynamic> dto, {HealthRecordModel? existing}) {
    final id = dto['id']?.toString() ?? '';
    final hasFile = dto['hasFile'] == true;
    final fileName = dto['fileName']?.toString();
    return HealthRecordModel(
      id: id,
      title: dto['title']?.toString() ?? existing?.title ?? 'Record',
      category: _mapCategoryFromBackend(dto['type']?.toString()),
      date: dto['recordDate']?.toString() ?? DateTime.now().toIso8601String().substring(0, 10),
      fileSize: dto['fileSizeFormatted']?.toString() ?? existing?.fileSize ?? '--',
      memberName: dto['memberName']?.toString() ?? 'Self / Family',
      doctorNotes: dto['notes']?.toString() ?? dto['facility']?.toString() ?? '',
      fileType: existing?.fileType ?? _inferFileType(fileName),
      localPath: existing?.localPath,
      storagePath: hasFile ? ApiEndpoints.recordFile(id) : existing?.storagePath,
    );
  }

  static Map<String, dynamic> _toApiPayload(HealthRecordModel record) {
    final member = FamilyService.getMemberByName(record.memberName);
    return {
      if (member != null && IdUtils.isServerId(member.id)) 'familyMemberId': member.id,
      'title': record.title.trim(),
      'type': _mapCategoryToBackend(record.category),
      'recordDate': _normalizeRecordDate(record.date),
      'notes': record.doctorNotes.trim(),
    };
  }

  static Future<List<HealthRecordModel>> fetchRecords() async {
    try {
      final userId = AuthService.currentUser.id;
      final token = await AuthService.getSessionToken();
      if (ApiClient.baseUrl.isNotEmpty && userId.isNotEmpty && token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(ApiEndpoints.records, token: token);
        if (res.isSuccess && res.data is Map && res.data['items'] is List) {
          final existingById = {for (final r in _records) r.id: r};
          final serverItems = (res.data['items'] as List).map((raw) {
            final map = Map<String, dynamic>.from(raw as Map);
            final id = map['id']?.toString() ?? '';
            return _fromApiDto(map, existing: existingById[id]);
          }).toList();

          final serverIds = serverItems.map((r) => r.id).toSet();
          final pendingLocalIds = SyncQueueService.pendingRecordIdsForTable(SyncTables.healthRecords);
          for (final local in _records) {
            if (!serverIds.contains(local.id) && pendingLocalIds.contains(local.id)) {
              serverItems.add(local);
            }
          }

          _records
            ..clear()
            ..addAll(serverItems);
          await _persist();
          recordsNotifier.value = List.from(_records);
        }
      }
    } catch (e) {
      debugPrint('RecordService: fetchRecords error (keeping local cache): $e');
    }
    return List.from(_records);
  }

  static List<HealthRecordModel> getByCategory(String category) {
    if (category == 'All') return List.from(_records);
    final clean = category.trim().toLowerCase();
    return _records.where((r) => r.category.trim().toLowerCase() == clean).toList();
  }

  static List<HealthRecordModel> getForMember(String memberName) {
    if (memberName == 'All Family') return List.from(_records);
    final clean = memberName.trim().toLowerCase();
    return _records.where((r) => r.memberName.trim().toLowerCase() == clean).toList();
  }

  static Future<bool> addRecord(HealthRecordModel record) async {
    final normalizedId = IdUtils.ensureId(record.id);
    final recWithId = record.copyWith(id: normalizedId);
    final payload = _toApiPayload(recWithId);

    _records.insert(0, recWithId);
    recordsNotifier.value = List.from(_records);
    await _persist();

    final token = await AuthService.getSessionToken();
    if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty) {
      final hasLocalFile = recWithId.localPath != null && await File(recWithId.localPath!).exists();
      final res = hasLocalFile
          ? await ApiClient.uploadMultipart(
              ApiEndpoints.records,
              fields: payload.map((k, v) => MapEntry(k, v.toString())),
              filePath: recWithId.localPath,
              token: token,
            )
          : await ApiClient.requestDetailed(
              ApiEndpoints.records,
              method: 'POST',
              body: payload,
              token: token,
            );

      if (res.isSuccess && res.data is Map) {
        final serverRec = _fromApiDto(
          Map<String, dynamic>.from(res.data as Map),
          existing: recWithId,
        );
        final idx = _records.indexWhere((r) => r.id == normalizedId);
        if (idx != -1) {
          _records[idx] = serverRec;
        } else {
          _records.insert(0, serverRec);
        }
        recordsNotifier.value = List.from(_records);
        await _persist();
        SyncQueueService.lastOperationQueuedOffline = false;
        return true;
      }
      if (!res.isNetworkError) {
        _records.removeWhere((r) => r.id == normalizedId);
        recordsNotifier.value = List.from(_records);
        await _persist();
        return false;
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.healthRecords,
      action: 'upsert',
      recordId: normalizedId,
      payload: {
        ...payload,
        if (recWithId.localPath != null) 'localPath': recWithId.localPath,
      },
    );
    return true;
  }

  static Future<bool> updateRecord(HealthRecordModel record) async {
    final idx = _records.indexWhere((r) => r.id == record.id);
    if (idx == -1) return false;
    final payload = _toApiPayload(record);

    _records[idx] = record;
    recordsNotifier.value = List.from(_records);
    await _persist();

    final token = await AuthService.getSessionToken();
    if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty && IdUtils.isServerId(record.id)) {
      final res = await ApiClient.requestDetailed(
        ApiEndpoints.recordById(record.id),
        method: 'PUT',
        body: payload,
        token: token,
      );
      if (res.isSuccess && res.data is Map) {
        _records[idx] = _fromApiDto(
          Map<String, dynamic>.from(res.data as Map),
          existing: record,
        );
        recordsNotifier.value = List.from(_records);
        await _persist();
        SyncQueueService.lastOperationQueuedOffline = false;
        return true;
      }
      if (!res.isNetworkError) return false;
    }

    await SyncQueueService.enqueue(
      table: SyncTables.healthRecords,
      action: 'upsert',
      recordId: record.id,
      payload: payload,
    );
    return true;
  }

  static Future<bool> deleteRecord(String recordId) async {
    final idx = _records.indexWhere((r) => r.id == recordId);
    if (idx == -1) return false;
    final removed = _records.removeAt(idx);
    recordsNotifier.value = List.from(_records);
    await _persist();

    if (removed.localPath != null) {
      try {
        final f = File(removed.localPath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }

    final token = await AuthService.getSessionToken();
    if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty && IdUtils.isServerId(recordId)) {
      final res = await ApiClient.requestDetailed(
        ApiEndpoints.recordById(recordId),
        method: 'DELETE',
        token: token,
      );
      if (res.isNetworkError) {
        await SyncQueueService.enqueue(
          table: SyncTables.healthRecords,
          action: 'delete',
          recordId: recordId,
          payload: {'id': recordId},
        );
      } else {
        SyncQueueService.lastOperationQueuedOffline = false;
      }
    } else if (IdUtils.isServerId(recordId)) {
      await SyncQueueService.enqueue(
        table: SyncTables.healthRecords,
        action: 'delete',
        recordId: recordId,
        payload: {'id': recordId},
      );
    }
    return true;
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    var size = bytes.toDouble();
    var idx = 0;
    while (size >= 1024 && idx < suffixes.length - 1) {
      size /= 1024;
      idx++;
    }
    return '${size.toStringAsFixed(idx == 0 ? 0 : 1)} ${suffixes[idx]}';
  }

  static Future<HealthRecordModel> saveRealFileRecord({
    required String title,
    required String category,
    required String memberName,
    required String sourceFilePath,
    String? customFileType,
  }) async {
    final originalFile = File(sourceFilePath);
    final exists = await originalFile.exists();
    final sizeBytes = exists ? await originalFile.length() : 0;
    final ext = sourceFilePath.contains('.') ? sourceFilePath.split('.').last.toUpperCase() : 'PDF';
    final docsDir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory('${docsDir.path}/health_vault');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }

    final recordId = IdUtils.newUuid();
    final targetPath = '${vaultDir.path}/${recordId}_${sourceFilePath.split(Platform.pathSeparator).last}';
    if (exists) {
      await originalFile.copy(targetPath);
    }

    final now = DateTime.now();
    final record = HealthRecordModel(
      id: recordId,
      title: title,
      category: category,
      date: '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}',
      fileSize: formatBytes(sizeBytes),
      memberName: memberName,
      doctorNotes: '',
      fileType: customFileType ?? ext,
      localPath: exists ? targetPath : null,
    );

    final savedOk = await addRecord(record);
    if (!savedOk) return record;
    return _records.firstWhere(
      (r) =>
          r.id == record.id ||
          (record.localPath != null && r.localPath == record.localPath) ||
          (r.title == record.title && r.memberName == record.memberName),
      orElse: () => _records.isNotEmpty && _records.first.title == record.title
          ? _records.first
          : record,
    );
  }

  static Future<void> openRecord(BuildContext context, HealthRecordModel record) async {
    final messenger = ScaffoldMessenger.of(context);
    var filePath = record.localPath;

    if ((filePath == null || !await File(filePath).exists()) && IdUtils.isServerId(record.id)) {
      final bytes = await ApiClient.downloadBytes(ApiEndpoints.recordFile(record.id));
      if (bytes != null && bytes.isNotEmpty) {
        final docsDir = await getApplicationDocumentsDirectory();
        final vaultDir = Directory('${docsDir.path}/health_vault');
        if (!await vaultDir.exists()) {
          await vaultDir.create(recursive: true);
        }
        final ext = record.fileType.toLowerCase();
        filePath = '${vaultDir.path}/record_${record.id}.$ext';
        await File(filePath).writeAsBytes(bytes);

        final idx = _records.indexWhere((r) => r.id == record.id);
        if (idx != -1) {
          _records[idx] = _records[idx].copyWith(localPath: filePath);
          recordsNotifier.value = List.from(_records);
          await _persist();
        }
      }
    }

    if (filePath != null && await File(filePath).exists()) {
      await OpenFilex.open(filePath);
      return;
    }

    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text('No attached file available for "${record.title}".')),
    );
  }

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
      date: DateTime.now().toIso8601String().substring(0, 10),
      fileSize: fileSize,
      memberName: memberName,
      doctorNotes: '',
      fileType: fileType,
    );
    await addRecord(record);
    return record;
  }
}
