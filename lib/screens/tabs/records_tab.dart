import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/health_record_model.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/record_service.dart';
import 'package:familycare/services/vault_pin_service.dart';
import 'package:familycare/screens/record_viewer_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'package:familycare/widgets/status_chip.dart';
import 'package:familycare/widgets/ai_prescription_scanner_modal.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/permission_service.dart';

class RecordsTab extends StatefulWidget {
  const RecordsTab({super.key});

  @override
  State<RecordsTab> createState() => _RecordsTabState();
}

class _RecordsTabState extends State<RecordsTab> {
  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All',
    'Prescriptions',
    'Lab Reports',
    'Discharge Summaries',
    'Vaccine Cards',
  ];

  String _getCategoryLabel(String cat) {
    switch (cat) {
      case 'All':
        return 'cat_all'.tr;
      case 'Prescriptions':
        return 'cat_prescriptions'.tr;
      case 'Lab Reports':
        return 'cat_lab'.tr;
      case 'Discharge Summaries':
        return 'cat_discharge'.tr;
      case 'Vaccine Cards':
        return 'cat_vaccine'.tr;
      default:
        return cat;
    }
  }

  void _showUploadModal() {
    final allowedMembers = FamilyService.currentMembers
        .where((m) => PermissionService.can(AppAction.uploadRecord, memberId: m.id))
        .toList();
    if (allowedMembers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('admin_only_notice'.tr),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final titleCtrl = TextEditingController();
    String category = 'Lab Reports';
    String memberTarget = allowedMembers.first.name;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCard : AppColors.lightCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Upload Medical Document', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text(
                  'Supports PDF, JPG, PNG up to 25MB stored privately on this device.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),

                // AI Prescription OCR Scanner Option
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primaryBlue.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.document_scanner_rounded, color: AppColors.primaryBlue, size: 28),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AI Prescription OCR Scanner',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              'Scan Rx bottle/slip with camera to auto-extract dosage',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          AiPrescriptionScannerModal.show(context);
                        },
                        child: const Text('Scan Now', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Document Title (e.g. Lipid Profile, MRI Scan)',
                    prefixIcon: Icon(Icons.description_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  items: ['Lab Reports', 'Prescriptions', 'Discharge Summaries', 'Vaccine Cards']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) => category = val ?? 'Lab Reports',
                  decoration: const InputDecoration(labelText: 'Document Category'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: memberTarget,
                  items: allowedMembers
                      .map((m) => DropdownMenuItem(value: m.name, child: Text(m.name)))
                      .toList(),
                  onChanged: (val) => memberTarget = val ?? memberTarget,
                  decoration: const InputDecoration(labelText: 'Family Member'),
                ),
                const SizedBox(height: 20),

                const SizedBox(height: 12),
                const Text('Select Upload Source (Supports all file formats):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),

                // Source Selector (Camera / Gallery / PDF / Any Document)
                Row(
                  children: [
                    Expanded(
                      child: _buildUploadSourceBtn(
                        ctx,
                        icon: Icons.camera_alt_rounded,
                        label: 'Camera',
                        source: 'Camera Capture',
                        titleCtrl: titleCtrl,
                        getCategory: () => category,
                        getMember: () => memberTarget,
                        pickFileAction: () async {
                          try {
                            final image = await ImagePicker().pickImage(source: ImageSource.camera);
                            return image?.path;
                          } catch (_) {
                            return null;
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildUploadSourceBtn(
                        ctx,
                        icon: Icons.photo_library_rounded,
                        label: 'Gallery',
                        source: 'Image Gallery',
                        titleCtrl: titleCtrl,
                        getCategory: () => category,
                        getMember: () => memberTarget,
                        pickFileAction: () async {
                          try {
                            final files = await FilePicker.pickFiles(type: FileType.image);
                            return files.isNotEmpty ? files.first.path : null;
                          } catch (_) {
                            return null;
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildUploadSourceBtn(
                        ctx,
                        icon: Icons.picture_as_pdf_rounded,
                        label: 'PDF Doc',
                        source: 'PDF Report',
                        titleCtrl: titleCtrl,
                        getCategory: () => category,
                        getMember: () => memberTarget,
                        pickFileAction: () async {
                          try {
                            final files = await FilePicker.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['pdf'],
                            );
                            return files.isNotEmpty ? files.first.path : null;
                          } catch (_) {
                            return null;
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildUploadSourceBtn(
                        ctx,
                        icon: Icons.file_present_rounded,
                        label: 'All Files',
                        source: 'All Document Types',
                        titleCtrl: titleCtrl,
                        getCategory: () => category,
                        getMember: () => memberTarget,
                        pickFileAction: () async {
                          try {
                            final files = await FilePicker.pickFiles(type: FileType.any);
                            return files.isNotEmpty ? files.first.path : null;
                          } catch (_) {
                            return null;
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildUploadSourceBtn(
    BuildContext ctx, {
    required IconData icon,
    required String label,
    required String source,
    required TextEditingController titleCtrl,
    required String Function() getCategory,
    required String Function() getMember,
    required Future<String?> Function() pickFileAction,
  }) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () async {
        final filePath = await pickFileAction();
        if (filePath == null) return;

        final file = File(filePath);
        if (!await file.exists()) return;

        final ext = filePath.contains('.') ? filePath.split('.').last.toUpperCase() : 'DOC';
        final length = await file.length();
        final fileSize = RecordService.formatBytes(length);
        final defaultTitle = filePath.split(Platform.pathSeparator).last;
        final title = titleCtrl.text.trim().isEmpty ? defaultTitle : titleCtrl.text.trim();

        if (ctx.mounted) {
          Navigator.pop(ctx);
        }

        if (mounted) {
          _showUploadConfirmationDialog(
            title: title,
            category: getCategory(),
            member: getMember(),
            source: source,
            fileType: ext,
            fileSize: fileSize,
            filePath: filePath,
          );
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: AppColors.primaryBlue),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildConfirmRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              style: TextStyle(fontSize: 12, fontWeight: isBold ? FontWeight.bold : FontWeight.w600),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  void _showUploadConfirmationDialog({
    required String title,
    required String category,
    required String member,
    required String source,
    required String fileType,
    required String fileSize,
    required String filePath,
  }) {
    DeviceUtils.hapticLight();
    showDialog(
      context: context,
      builder: (confirmCtx) {
        final isDark = Theme.of(confirmCtx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.shield_outlined, color: AppColors.primaryBlue),
              SizedBox(width: 8),
              Expanded(child: Text('Confirm Upload', overflow: TextOverflow.ellipsis)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Please verify file details before saving to private vault:',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                _buildConfirmRow('Document', title, isBold: true),
                _buildConfirmRow('Category', category),
                _buildConfirmRow('Patient', member),
                _buildConfirmRow('Type', '$source ($fileType)'),
                _buildConfirmRow('Size', fileSize),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryTeal.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.secondaryTeal.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock_rounded, size: 16, color: AppColors.secondaryTeal),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Stored privately on this device.',
                          style: TextStyle(fontSize: 12, color: AppColors.secondaryTeal, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(confirmCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(confirmCtx);
                DeviceUtils.hapticLight();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Saving document to Health Vault...')),
                );

                await RecordService.saveRealFileRecord(
                  title: title,
                  category: category,
                  memberName: member,
                  sourceFilePath: filePath,
                  customFileType: fileType,
                );

                if (mounted) {
                  DeviceUtils.hapticSuccess();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('"$title" safely saved in Vault!'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              },
              child: const Text('Confirm & Save'),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _ensureGatedAccess() async {
    if (HealthRecordGateService.isAuthenticated) {
      return true;
    }

    // 1. Try biometric / device credentials directly
    try {
      final auth = LocalAuthentication();
      final canCheck = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      if (canCheck) {
        final didAuth = await auth.authenticate(
          localizedReason: 'Scan fingerprint or face to view clinical record',
          options: const AuthenticationOptions(
            biometricOnly: false,
            stickyAuth: true,
          ),
        );
        if (didAuth) {
          HealthRecordGateService.markAuthenticated();
          DeviceUtils.hapticSuccess();
          return true;
        }
      }
    } catch (_) {
      // Biometrics failed or user chose fallback
    }

    if (!mounted) return false;

    // 2. Fallback to Vault PIN
    final hasPin = await PinSecurityService.isPinCreated();
    if (!hasPin) {
      return await _promptPinSetup();
    }

    if (PinSecurityService.isLockedOut()) {
      if (mounted) {
        DeviceUtils.hapticHeavy();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Vault locked. Please wait ${PinSecurityService.getRemainingLockSeconds()} seconds.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return false;
    }

    return await _promptPinUnlock();
  }

  Future<bool> _promptPinSetup() async {
    final pin1Ctrl = TextEditingController();
    final pin2Ctrl = TextEditingController();
    String? errorText;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.lock_reset_rounded, color: AppColors.primaryBlue),
                SizedBox(width: 8),
                Expanded(child: Text('Create Vault PIN', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Set a 4-digit caregiver PIN to protect clinical records on this device.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: pin1Ctrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      labelText: 'New 4-Digit PIN',
                      counterText: '',
                      prefixIcon: Icon(Icons.pin_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pin2Ctrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      labelText: 'Confirm 4-Digit PIN',
                      counterText: '',
                      prefixIcon: Icon(Icons.check_circle_outline),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(errorText!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final p1 = pin1Ctrl.text.trim();
                  final p2 = pin2Ctrl.text.trim();
                  if (p1.length != 4 || !RegExp(r'^\d{4}$').hasMatch(p1)) {
                    setDialogState(() => errorText = 'PIN must be exactly 4 digits');
                    return;
                  }
                  if (p1 != p2) {
                    setDialogState(() => errorText = 'PINs do not match');
                    return;
                  }

                  await PinSecurityService.setupPin(p1);
                  HealthRecordGateService.markAuthenticated();
                  DeviceUtils.hapticSuccess();
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Set PIN'),
              ),
            ],
          );
        },
      ),
    );
    return result ?? false;
  }

  Future<bool> _promptPinUnlock() async {
    final pinCtrl = TextEditingController();
    String? errorText;

    final result = await showDialog<bool>(
      context: context,
      builder: (bioCtx) => StatefulBuilder(
        builder: (bioCtx, setDialogState) {
          final isDark = Theme.of(bioCtx).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.fingerprint_rounded, color: AppColors.primaryBlue, size: 28),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Unlock Vault', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text('Caregiver & Family Security', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Authenticate with biometrics or your 4-digit PIN to access confidential records:',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: InkWell(
                      onTap: () async {
                        try {
                          final auth = LocalAuthentication();
                          final canCheck = await auth.canCheckBiometrics || await auth.isDeviceSupported();
                          if (canCheck) {
                            final didAuth = await auth.authenticate(
                              localizedReason: 'Scan fingerprint or face to view clinical record',
                              options: const AuthenticationOptions(
                                biometricOnly: false,
                                stickyAuth: true,
                              ),
                            );
                            if (didAuth) {
                              HealthRecordGateService.markAuthenticated();
                              DeviceUtils.hapticSuccess();
                              if (bioCtx.mounted) {
                                Navigator.pop(bioCtx, true);
                              }
                            }
                          } else {
                            setDialogState(() => errorText = 'Biometrics not available on this device');
                          }
                        } catch (e) {
                          setDialogState(() => errorText = 'Biometric authentication failed');
                        }
                      },
                      borderRadius: BorderRadius.circular(40),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primaryBlue, AppColors.secondaryTeal],
                          ),
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryBlue.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            )
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fingerprint_rounded, color: Colors.white, size: 22),
                            SizedBox(width: 8),
                            Text('Scan Fingerprint / Face ID', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text('OR PIN', style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: pinCtrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      labelText: '4-Digit Caregiver PIN',
                      hintText: '••••',
                      prefixIcon: Icon(Icons.pin_rounded),
                      counterText: '',
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(errorText!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(bioCtx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondaryTeal,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final pin = pinCtrl.text.trim();
                  if (pin.length != 4) {
                    setDialogState(() => errorText = 'Please enter a 4-digit PIN');
                    return;
                  }
                  final result = await PinSecurityService.verifyPin(pin);
                  if (result.isSuccess) {
                    HealthRecordGateService.markAuthenticated();
                    DeviceUtils.hapticSuccess();
                    if (bioCtx.mounted) Navigator.pop(bioCtx, true);
                  } else {
                    DeviceUtils.hapticHeavy();
                    setDialogState(() {
                      errorText = result.errorMessage ?? 'Incorrect PIN';
                    });
                  }
                },
                child: const Text('Unlock PIN'),
              ),
            ],
          );
        },
      ),
    );
    return result ?? false;
  }

  Future<void> _attachFileToExistingRecord(HealthRecordModel record) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (files.isEmpty || files.first.path == null) return;

      final sourcePath = files.first.path!;
      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) return;

      final bytes = await sourceFile.length();
      final fileSize = RecordService.formatBytes(bytes);
      final ext = sourcePath.contains('.') ? sourcePath.split('.').last.toUpperCase() : 'PDF';

      final appDocDir = await getApplicationDocumentsDirectory();
      final recordsDir = Directory('${appDocDir.path}/medical_records');
      if (!await recordsDir.exists()) {
        await recordsDir.create(recursive: true);
      }
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = sourceFile.uri.pathSegments.last;
      final destFile = File('${recordsDir.path}/rec_${timestamp}_$fileName');
      await sourceFile.copy(destFile.path);

      final updated = record.copyWith(
        localPath: destFile.path,
        fileSize: fileSize,
        fileType: ext,
      );
      await RecordService.updateRecord(updated);

      if (mounted) {
        DeviceUtils.hapticSuccess();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File attached successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to attach file: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  void _showEditRecordDialog(HealthRecordModel record) {
    final titleCtrl = TextEditingController(text: record.title);
    final notesCtrl = TextEditingController(text: record.doctorNotes);
    String category = record.category;
    String memberTarget = record.memberName;

    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.edit_document, color: AppColors.primaryBlue),
              SizedBox(width: 8),
              Expanded(child: Text('Edit Document Details', overflow: TextOverflow.ellipsis)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Document Title',
                    prefixIcon: Icon(Icons.description_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: ['Lab Reports', 'Prescriptions', 'Discharge Summaries', 'Vaccine Cards'].contains(category)
                      ? category
                      : 'Lab Reports',
                  items: ['Lab Reports', 'Prescriptions', 'Discharge Summaries', 'Vaccine Cards']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) => category = val ?? category,
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: FamilyService.currentMembers.any((m) => m.name == memberTarget)
                      ? memberTarget
                      : (FamilyService.currentMembers.isNotEmpty ? FamilyService.currentMembers.first.name : memberTarget),
                  items: FamilyService.currentMembers
                      .map((m) => DropdownMenuItem(value: m.name, child: Text(m.name)))
                      .toList(),
                  onChanged: (val) => memberTarget = val ?? memberTarget,
                  decoration: const InputDecoration(labelText: 'Family Member'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Clinical Findings / Notes',
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final newTitle = titleCtrl.text.trim();
                if (newTitle.isNotEmpty) {
                  final updated = record.copyWith(
                    title: newTitle,
                    category: category,
                    memberName: memberTarget,
                    doctorNotes: notesCtrl.text.trim(),
                  );
                  Navigator.pop(ctx);
                  await RecordService.updateRecord(updated);
                  if (mounted) {
                    DeviceUtils.hapticLight();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Updated "${updated.title}" successfully'),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  }
                }
              },
              child: const Text('Save Changes'),
            ),
          ],
        );
      },
    );
  }

  void _confirmDeleteRecord(HealthRecordModel record) {
    if (!PermissionService.can(AppAction.deleteRecord)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('admin_only_notice'.tr),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              SizedBox(width: 8),
              Text('Delete Document?'),
            ],
          ),
          content: Text(
            'Are you sure you want to permanently delete "${record.title}" from the Health Vault? This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await RecordService.deleteRecord(record.id);
                if (mounted) {
                  DeviceUtils.hapticHeavy();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Deleted "${record.title}" from Vault'),
                      backgroundColor: AppColors.danger,
                    ),
                  );
                }
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  void _showRecordDetailSheet(HealthRecordModel record) {
    final hasFile = record.localPath != null && record.localPath!.isNotEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
        final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
        final textPrimary = isDark ? Colors.white : AppColors.textDark;
        final textSecondary = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

        return Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(sheetCtx).padding.bottom + 20,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Category & Status Chips
              Row(
                children: [
                  StatusChip(label: record.category, color: AppColors.primaryBlue),
                  const SizedBox(width: 8),
                  if (!hasFile)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.info_outline_rounded, size: 13, color: Colors.amber),
                          SizedBox(width: 4),
                          Text('No file attached', style: TextStyle(fontSize: 11, color: Colors.amber, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryTeal.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        record.fileType,
                        style: const TextStyle(fontSize: 11, color: AppColors.secondaryTeal, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Title (allows up to 2 lines)
              Text(
                record.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Patient: ${record.memberName} • ${record.date} • ${record.fileSize}',
                style: TextStyle(fontSize: 12, color: textSecondary),
              ),
              const SizedBox(height: 14),

              // Doctor / Demo notes box
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Notes',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.doctorNotes.isNotEmpty ? record.doctorNotes : 'No additional clinical notes.',
                      style: TextStyle(fontSize: 13, height: 1.4, color: textPrimary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Primary Action: Open (if file attached) OR Attach File (if no file attached)
              if (hasFile)
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondaryTeal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 20),
                    label: const Text('Open Record', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      final ok = await _ensureGatedAccess();
                      if (ok && mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RecordViewerScreen(record: record),
                          ),
                        );
                      }
                    },
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.attach_file_rounded, size: 20),
                    label: const Text('Attach File', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await _attachFileToExistingRecord(record);
                    },
                  ),
                ),
              const SizedBox(height: 12),

              // Secondary actions: Share, Edit, Delete (admin only)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryBlue,
                        side: const BorderSide(color: AppColors.primaryBlue),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Share', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        DeviceUtils.shareSummary(
                          context,
                          'Health Record: ${record.title} for ${record.memberName}. Notes: ${record.doctorNotes}',
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.secondaryTeal,
                        side: const BorderSide(color: AppColors.secondaryTeal),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        _showEditRecordDialog(record);
                      },
                    ),
                  ),
                  if (PermissionService.can(AppAction.deleteRecord)) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Delete', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _confirmDeleteRecord(record);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      body: ValueListenableBuilder<List<HealthRecordModel>>(
        valueListenable: RecordService.recordsNotifier,
        builder: (context, _, _) {
          final records = RecordService.getByCategory(_selectedCategory);

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'health_records_vault'.tr,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textColor),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'encrypted_records'.tr,
                          style: TextStyle(fontSize: 12, color: subtextColor),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryBlue,
                      side: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      DeviceUtils.hapticLight();
                      AiPrescriptionScannerModal.show(context);
                    },
                    icon: const Icon(Icons.document_scanner_rounded, size: 15),
                    label: Text('scan'.tr, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondaryTeal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _showUploadModal,
                    icon: const Icon(Icons.cloud_upload_rounded, size: 15),
                    label: Text('upload'.tr, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Category Filter Chips (Horizontal Scroll)
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _categories.map((cat) {
                    final isSelected = _selectedCategory == cat;
                    return GestureDetector(
                      onTap: () {
                        DeviceUtils.hapticLight();
                        setState(() => _selectedCategory = cat);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primaryBlue
                              : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Center(
                          child: Text(
                            _getCategoryLabel(cat),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isSelected ? Colors.white : subtextColor,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),

              // Records List
              if (records.isEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isDark ? Colors.white10 : AppColors.lightBorder),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.folder_open_rounded, size: 40, color: AppColors.primaryBlue),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'empty_records_title'.tr,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Store prescriptions, lab results, discharge summaries, and vaccine cards securely.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: subtextColor),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondaryTeal,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        ),
                        onPressed: _showUploadModal,
                        icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                        label: Text('empty_records_btn'.tr),
                      ),
                    ],
                  ),
                )
              else
                ...records.map((rec) {
                  final isPdf = rec.fileType == 'PDF';
                  final isAudio = rec.fileType == 'Audio';
                  final isImg = rec.fileType.contains('IMG') || rec.fileType == 'JPG' || rec.fileType == 'PNG';

                  final badgeColor = isPdf
                      ? AppColors.danger
                      : (isAudio ? AppColors.secondaryTeal : AppColors.primaryBlue);

                  final badgeIcon = isPdf
                      ? Icons.picture_as_pdf_rounded
                      : (isAudio
                          ? Icons.audio_file_rounded
                          : (isImg ? Icons.image_rounded : Icons.description_rounded));

                  return GestureDetector(
                    onTap: () {
                      final memberId = FamilyService.currentMembers
                          .where((m) => m.name.toLowerCase() == rec.memberName.toLowerCase())
                          .firstOrNull
                          ?.id;
                      if (!PermissionService.can(AppAction.viewRecords, memberId: memberId)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('admin_only_notice'.tr),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }
                      _showRecordDetailSheet(rec);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF1E293B) : AppColors.lightBorder,
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          )
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(badgeIcon, color: badgeColor, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        rec.title,
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textColor),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (rec.localPath == null || rec.localPath!.isEmpty)
                                      Container(
                                        margin: const EdgeInsets.only(left: 6),
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text('No file', style: TextStyle(fontSize: 10, color: Colors.amber, fontWeight: FontWeight.bold)),
                                      )
                                    else if (isPdf) ...[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.fingerprint_rounded, size: 14, color: AppColors.secondaryTeal),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${rec.category} • ${rec.memberName}',
                                  style: TextStyle(fontSize: 12, color: subtextColor),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${rec.date} • ${rec.fileSize}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.secondaryTeal, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_red_eye_outlined, size: 20),
                            tooltip: 'View Document',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            onPressed: () => _showRecordDetailSheet(rec),
                          ),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert_rounded, size: 20),
                            tooltip: 'Document Actions',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            onSelected: (val) {
                              if (val == 'preview') {
                                _showRecordDetailSheet(rec);
                              } else if (val == 'edit') {
                                _showEditRecordDialog(rec);
                              } else if (val == 'share') {
                                DeviceUtils.shareSummary(
                                  context,
                                  'Sharing medical report ${rec.title} (${rec.fileSize}) for ${rec.memberName}.',
                                );
                              } else if (val == 'delete') {
                                _confirmDeleteRecord(rec);
                              }
                            },

                          itemBuilder: (ctx) => [
                            const PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined, size: 18, color: AppColors.primaryBlue),
                                  SizedBox(width: 8),
                                  Text('Edit Details'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'share',
                              child: Row(
                                children: [
                                  Icon(Icons.share_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text('Share Record'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.danger),
                                  SizedBox(width: 8),
                                  Text('Delete Document', style: TextStyle(color: AppColors.danger)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),

            ],
          );
        },
      ),
    );
  }
}
