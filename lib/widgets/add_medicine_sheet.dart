import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/services/drug_catalog_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/medicine_safety_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/permission_service.dart';
import 'package:familycare/services/senior_mode_service.dart';
import 'package:familycare/widgets/ai_prescription_scanner_modal.dart';

/// Guided 6-step bottom sheet stepper for adding daily prescriptions.
class AddMedicineSheet extends StatefulWidget {
  final String? initialMemberName;
  final int initialStep;
  final String? initialMedicineName;
  final String? initialStrength;
  final String? initialForm;
  final int? initialStock;
  final String? initialExpiry;

  const AddMedicineSheet({
    super.key,
    this.initialMemberName,
    this.initialStep = 0,
    this.initialMedicineName,
    this.initialStrength,
    this.initialForm,
    this.initialStock,
    this.initialExpiry,
  });

  static Future<void> show(
    BuildContext context, {
    String? initialMemberName,
    int initialStep = 0,
    String? initialMedicineName,
    String? initialStrength,
    String? initialForm,
    int? initialStock,
    String? initialExpiry,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddMedicineSheet(
        initialMemberName: initialMemberName,
        initialStep: initialStep,
        initialMedicineName: initialMedicineName,
        initialStrength: initialStrength,
        initialForm: initialForm,
        initialStock: initialStock,
        initialExpiry: initialExpiry,
      ),
    );
  }

  @override
  State<AddMedicineSheet> createState() => _AddMedicineSheetState();
}

class _AddMedicineSheetState extends State<AddMedicineSheet> {
  int _currentStep = 0; // 0..5

  // Step 1: Who
  FamilyMemberModel? _selectedMember;

  // Step 2: Medicine
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _strengthController = TextEditingController();
  String _selectedForm = 'Tablet';
  List<DrugMatch> _autocompleteSuggestions = [];

  // Step 3: Schedule
  int _frequencyPerDay = 1; // 1 to 4
  List<TimeOfDay> _scheduledTimes = [const TimeOfDay(hour: 8, minute: 0)];
  List<int> _selectedDays = [1, 2, 3, 4, 5, 6, 7]; // 1=Mon .. 7=Sun

  // Step 4: Duration & Food
  String _durationType = 'ongoing'; // ongoing, for_days, until_date
  int _durationDays = 7;
  DateTime? _untilDate;
  String _mealTiming = 'after_food'; // before_food, after_food, with_food, any
  final TextEditingController _instructionsController = TextEditingController(); // default empty
  final TextEditingController _notesController = TextEditingController();

  // Step 5: Stock
  final TextEditingController _stockController = TextEditingController(text: '30');
  final TextEditingController _thresholdController = TextEditingController(text: '5');

  // Step 6: Review & Safety
  List<MedicineSafetyWarning> _safetyWarnings = [];
  bool _isSaving = false;

  final List<String> _formOptions = [
    'Tablet', 'Capsule', 'Syrup', 'Injection', 'Drops', 'Cream', 'Inhaler', 'Other',
  ];

  final List<Map<String, dynamic>> _dayLabels = [
    {'day': 1, 'label': 'Mon'},
    {'day': 2, 'label': 'Tue'},
    {'day': 3, 'label': 'Wed'},
    {'day': 4, 'label': 'Thu'},
    {'day': 5, 'label': 'Fri'},
    {'day': 6, 'label': 'Sat'},
    {'day': 7, 'label': 'Sun'},
  ];

  @override
  void initState() {
    super.initState();
    _currentStep = widget.initialStep.clamp(0, 5);

    _initMember();

    if (widget.initialMedicineName != null && widget.initialMedicineName!.isNotEmpty) {
      _nameController.text = widget.initialMedicineName!;
    }
    if (widget.initialStrength != null && widget.initialStrength!.isNotEmpty) {
      _strengthController.text = widget.initialStrength!;
    }
    if (widget.initialForm != null && widget.initialForm!.isNotEmpty) {
      if (_formOptions.contains(widget.initialForm)) {
        _selectedForm = widget.initialForm!;
      }
    }
    if (widget.initialStock != null && widget.initialStock! > 0) {
      _stockController.text = widget.initialStock.toString();
    }

    _nameController.addListener(_onNameChanged);
    _evaluateSafety();
  }

  void _initMember() {
    final allowedMembers = FamilyService.currentMembers.where(
      (m) => PermissionService.can(AppAction.editMedicine, memberId: m.id),
    ).toList();

    if (allowedMembers.isEmpty) return;

    if (widget.initialMemberName != null && widget.initialMemberName!.isNotEmpty) {
      final found = allowedMembers.firstWhere(
        (m) => m.name.toLowerCase() == widget.initialMemberName!.toLowerCase(),
        orElse: () => allowedMembers.first,
      );
      _selectedMember = found;
    } else {
      _selectedMember = allowedMembers.first;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _strengthController.dispose();
    _instructionsController.dispose();
    _notesController.dispose();
    _stockController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    final query = _nameController.text.trim();
    if (query.length >= 2) {
      setState(() {
        _autocompleteSuggestions = DrugCatalogService.search(query, limit: 5);
      });
    } else {
      setState(() {
        _autocompleteSuggestions = [];
      });
    }
    _evaluateSafety();
  }

  void _evaluateSafety() {
    if (_selectedMember == null) return;
    final name = _nameController.text.trim();
    final warnings = MedicineSafetyService.checkAllergies(
      medicineName: name,
      member: _selectedMember!,
    );
    setState(() {
      _safetyWarnings = warnings;
    });
  }

  static String slotFromTimeOfDay(TimeOfDay time) {
    final totalMinutes = time.hour * 60 + time.minute;
    if (totalMinutes >= 300 && totalMinutes < 720) {
      return 'Morning';
    } else if (totalMinutes >= 720 && totalMinutes < 1020) {
      return 'Afternoon';
    } else if (totalMinutes >= 1020 && totalMinutes < 1260) {
      return 'Evening';
    } else {
      return 'Night';
    }
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  void _setFrequency(int count) {
    DeviceUtils.hapticLight();
    setState(() {
      _frequencyPerDay = count;
      if (count == 1) {
        _scheduledTimes = [const TimeOfDay(hour: 8, minute: 0)];
      } else if (count == 2) {
        _scheduledTimes = [
          const TimeOfDay(hour: 8, minute: 0),
          const TimeOfDay(hour: 20, minute: 0),
        ];
      } else if (count == 3) {
        _scheduledTimes = [
          const TimeOfDay(hour: 8, minute: 0),
          const TimeOfDay(hour: 13, minute: 0),
          const TimeOfDay(hour: 20, minute: 0),
        ];
      } else if (count == 4) {
        _scheduledTimes = [
          const TimeOfDay(hour: 8, minute: 0),
          const TimeOfDay(hour: 13, minute: 0),
          const TimeOfDay(hour: 18, minute: 0),
          const TimeOfDay(hour: 21, minute: 30),
        ];
      }
    });
  }

  Future<void> _pickTimeForIndex(int idx) async {
    DeviceUtils.hapticLight();
    final current = _scheduledTimes[idx];
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
    );
    if (picked != null && mounted) {
      setState(() {
        _scheduledTimes[idx] = picked;
      });
    }
  }

  Future<void> _openScanner() async {
    DeviceUtils.hapticLight();
    // Open scanner modal
    AiPrescriptionScannerModal.show(
      context,
      initialMemberName: _selectedMember?.name,
    );
  }

  Future<void> _saveMedication() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('scan_field_name'.tr),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final hasHighAllergy = _safetyWarnings.any((w) => w.isHigh);
    if (hasHighAllergy) {
      DeviceUtils.hapticHeavy();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'scan_allergy_warning_dialog_title'.tr,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Text('scan_allergy_warning_dialog_msg'.tr),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('scan_save_anyway'.tr),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _isSaving = true);
    DeviceUtils.hapticMedium();

    final targetMember = _selectedMember?.name ?? 'Grandma Rose';
    final targetMemberId = _selectedMember?.id;
    final strength = _strengthController.text.trim();
    final dosage = strength.isNotEmpty ? '$strength $_selectedForm' : '1 dose';
    final instructions = _instructionsController.text.trim();
    final notes = _notesController.text.trim();
    final stock = int.tryParse(_stockController.text.trim()) ?? 30;
    final threshold = int.tryParse(_thresholdController.text.trim()) ?? 5;

    DateTime? endDate;
    final now = DateTime.now();
    if (_durationType == 'for_days') {
      endDate = now.add(Duration(days: _durationDays));
    } else if (_durationType == 'until_date') {
      endDate = _untilDate;
    }

    final groupId = 'grp-${DateTime.now().millisecondsSinceEpoch}';

    // Create one MedicineModel per scheduled time
    for (int i = 0; i < _scheduledTimes.length; i++) {
      final time = _scheduledTimes[i];
      final timeString = _formatTimeOfDay(time);
      final slot = slotFromTimeOfDay(time);

      final med = MedicineModel(
        id: 'med-${DateTime.now().millisecondsSinceEpoch}-$i',
        name: name,
        dosage: dosage,
        time: timeString,
        slot: slot,
        forWhom: targetMember,
        memberId: targetMemberId,
        instructions: instructions.isNotEmpty ? instructions : 'Take with water',
        remainingStock: stock,
        totalStock: stock,
        colorValue: _selectedMember != null ? _selectedMember!.color.toARGB32() : 0xFF2563EB,
        form: _selectedForm,
        mealTiming: _mealTiming,
        startDate: now,
        endDate: endDate,
        daysOfWeek: _selectedDays.length == 7 ? null : _selectedDays,
        lowStockThreshold: threshold,
        groupId: groupId,
        notes: notes.isNotEmpty ? notes : null,
      );

      await MedicineService.addMedicine(med);
    }

    DeviceUtils.hapticSuccess();

    if (!mounted) return;
    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$name (${'add_med_saved_success'.tr})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _nextStep() {
    DeviceUtils.hapticLight();
    if (_currentStep == 0 && _selectedMember == null) {
      return;
    }
    if (_currentStep == 1 && _nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('scan_field_name'.tr),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    if (_currentStep < 5) {
      setState(() => _currentStep++);
    } else {
      _saveMedication();
    }
  }

  void _prevStep() {
    DeviceUtils.hapticLight();
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final subtextColor = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return ValueListenableBuilder<bool>(
      valueListenable: SeniorModeService.seniorModeNotifier,
      builder: (context, isSenior, _) {
        return Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Drag Handle
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),

                  // Header Row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.secondaryTeal.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.medication_rounded,
                          color: AppColors.secondaryTeal,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'add_med_title'.tr,
                              style: TextStyle(
                                fontSize: isSenior ? 19 : 17,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _getStepSubtitle(),
                              style: TextStyle(fontSize: 12, color: subtextColor),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Progress Bar / Step Indicators
                  _buildStepIndicators(isDark),
                  const SizedBox(height: 18),

                  // Step Content
                  _buildStepContent(isDark, textColor, subtextColor, isSenior),
                  const SizedBox(height: 24),

                  // Navigation Buttons (Back & Next / Save)
                  Row(
                    children: [
                      if (_currentStep > 0)
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: isSenior ? 16 : 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _prevStep,
                            child: Text('add_med_prev'.tr),
                          ),
                        ),
                      if (_currentStep > 0) const SizedBox(width: 12),
                      Expanded(
                        flex: _currentStep == 0 ? 1 : 2,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _currentStep == 5
                                ? (_safetyWarnings.any((w) => w.isHigh) ? const Color(0xFFDC2626) : AppColors.secondaryTeal)
                                : AppColors.primaryBlue,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(vertical: isSenior ? 16 : 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: _isSaving ? null : _nextStep,
                          child: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text(
                                  _currentStep == 5
                                      ? (_safetyWarnings.any((w) => w.isHigh) ? 'scan_save_anyway'.tr : 'add_med_save'.tr)
                                      : 'add_med_next'.tr,
                                  style: TextStyle(fontSize: isSenior ? 16 : 14, fontWeight: FontWeight.bold),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _getStepSubtitle() {
    switch (_currentStep) {
      case 0:
        return 'Step 1 of 6: ${'add_med_step_who'.tr}';
      case 1:
        return 'Step 2 of 6: ${'add_med_step_medicine'.tr}';
      case 2:
        return 'Step 3 of 6: ${'add_med_step_schedule'.tr}';
      case 3:
        return 'Step 4 of 6: ${'add_med_step_duration'.tr}';
      case 4:
        return 'Step 5 of 6: ${'add_med_step_stock'.tr}';
      case 5:
        return 'Step 6 of 6: ${'add_med_step_review'.tr}';
      default:
        return '';
    }
  }

  Widget _buildStepIndicators(bool isDark) {
    return Row(
      children: List.generate(6, (idx) {
        final isActive = idx == _currentStep;
        final isCompleted = idx < _currentStep;

        Color barColor;
        if (isActive) {
          barColor = AppColors.secondaryTeal;
        } else if (isCompleted) {
          barColor = AppColors.primaryBlue;
        } else {
          barColor = isDark ? Colors.white12 : Colors.grey.shade200;
        }

        return Expanded(
          child: Container(
            height: 4,
            margin: EdgeInsets.only(right: idx < 5 ? 4 : 0),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildStepContent(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    switch (_currentStep) {
      case 0:
        return _buildStep1Who(isDark, textColor, subtextColor, isSenior);
      case 1:
        return _buildStep2Medicine(isDark, textColor, subtextColor, isSenior);
      case 2:
        return _buildStep3Schedule(isDark, textColor, subtextColor, isSenior);
      case 3:
        return _buildStep4DurationFood(isDark, textColor, subtextColor, isSenior);
      case 4:
        return _buildStep5Stock(isDark, textColor, subtextColor, isSenior);
      case 5:
        return _buildStep6Review(isDark, textColor, subtextColor, isSenior);
      default:
        return const SizedBox.shrink();
    }
  }

  // STEP 1: WHO
  Widget _buildStep1Who(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    final allowedMembers = FamilyService.currentMembers.where(
      (m) => PermissionService.can(AppAction.editMedicine, memberId: m.id),
    ).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'scan_step_who'.tr,
          style: TextStyle(fontSize: isSenior ? 16 : 14, fontWeight: FontWeight.bold, color: textColor),
        ),
        const SizedBox(height: 12),
        if (allowedMembers.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('caregiver_assigned_notice'.tr, style: const TextStyle(color: AppColors.danger)),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: allowedMembers.map((member) {
              final isSelected = _selectedMember?.id == member.id;
              return GestureDetector(
                onTap: () {
                  DeviceUtils.hapticLight();
                  setState(() {
                    _selectedMember = member;
                    _evaluateSafety();
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? member.color.withValues(alpha: 0.16)
                        : (isDark ? const Color(0xFF132238) : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected ? member.color : (isDark ? const Color(0xFF1E293B) : AppColors.lightBorder),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: member.color.withValues(alpha: 0.25),
                        child: Icon(member.icon, color: member.color, size: 16),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        member.name,
                        style: TextStyle(
                          fontSize: isSenior ? 15 : 13,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? member.color : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  // STEP 2: MEDICINE
  Widget _buildStep2Medicine(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Camera Scan Button
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            foregroundColor: AppColors.secondaryTeal,
            side: const BorderSide(color: AppColors.secondaryTeal),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _openScanner,
          icon: const Icon(Icons.document_scanner_rounded),
          label: Text('add_med_scan_btn'.tr, style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        const SizedBox(height: 14),

        // Drug Name Field
        TextField(
          controller: _nameController,
          style: TextStyle(fontSize: isSenior ? 16 : 14, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            labelText: 'scan_field_name'.tr,
            hintText: 'add_med_search_hint'.tr,
            prefixIcon: const Icon(Icons.medication_rounded),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),

        // Autocomplete Suggestions Chips
        if (_autocompleteSuggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: _autocompleteSuggestions.map((match) {
              return ActionChip(
                label: Text(match.name),
                labelStyle: const TextStyle(fontSize: 12, color: AppColors.primaryBlue),
                backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                onPressed: () {
                  DeviceUtils.hapticLight();
                  _nameController.text = match.name;
                  setState(() => _autocompleteSuggestions = []);
                  _evaluateSafety();
                },
              );
            }).toList(),
          ),
        ],

        const SizedBox(height: 14),

        // Strength Field
        TextField(
          controller: _strengthController,
          style: TextStyle(fontSize: isSenior ? 15 : 14),
          decoration: InputDecoration(
            labelText: 'add_med_strength'.tr,
            hintText: 'e.g. 500mg, 10mg, 250mg/5ml',
            prefixIcon: const Icon(Icons.fitness_center_rounded),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 14),

        // Form Chips
        Text(
          'add_med_form'.tr,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subtextColor),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _formOptions.map((form) {
            final isSelected = _selectedForm == form;
            return ChoiceChip(
              label: Text(form),
              selected: isSelected,
              selectedColor: AppColors.secondaryTeal.withValues(alpha: 0.2),
              labelStyle: TextStyle(
                color: isSelected ? AppColors.secondaryTeal : textColor,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              onSelected: (val) {
                if (val) {
                  DeviceUtils.hapticLight();
                  setState(() => _selectedForm = form);
                }
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  // STEP 3: SCHEDULE
  Widget _buildStep3Schedule(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Frequency per day
        Text(
          'add_med_frequency'.tr,
          style: TextStyle(fontSize: isSenior ? 15 : 13, fontWeight: FontWeight.bold, color: textColor),
        ),
        const SizedBox(height: 8),
        Row(
          children: [1, 2, 3, 4].map((n) {
            final isSelected = _frequencyPerDay == n;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isSelected ? AppColors.primaryBlue : (isDark ? const Color(0xFF1E293B) : Colors.grey.shade200),
                    foregroundColor: isSelected ? Colors.white : textColor,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _setFrequency(n),
                  child: Text('$n× / day', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 16),

        // Times & Auto-picked slots
        ...List.generate(_scheduledTimes.length, (idx) {
          final time = _scheduledTimes[idx];
          final slot = slotFromTimeOfDay(time);

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isDark ? Colors.white10 : AppColors.lightBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryTeal.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        slot,
                        style: const TextStyle(
                          color: AppColors.secondaryTeal,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Dose ${idx + 1}: ${_formatTimeOfDay(time)}',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: isSenior ? 15 : 13, color: textColor),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: () => _pickTimeForIndex(idx),
                  icon: const Icon(Icons.edit_calendar_rounded, size: 16),
                  label: const Text('Change', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          );
        }),

        const SizedBox(height: 12),

        // Days of Week Chips
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'add_med_days_of_week'.tr,
              style: TextStyle(fontSize: isSenior ? 15 : 13, fontWeight: FontWeight.bold, color: textColor),
            ),
            TextButton(
              onPressed: () {
                DeviceUtils.hapticLight();
                setState(() {
                  _selectedDays = [1, 2, 3, 4, 5, 6, 7];
                });
              },
              child: Text('add_med_every_day'.tr, style: const TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: _dayLabels.map((item) {
            final int dayNum = item['day'];
            final String label = item['label'];
            final isSelected = _selectedDays.contains(dayNum);

            return GestureDetector(
              onTap: () {
                DeviceUtils.hapticLight();
                setState(() {
                  if (isSelected) {
                    if (_selectedDays.length > 1) _selectedDays.remove(dayNum);
                  } else {
                    _selectedDays.add(dayNum);
                    _selectedDays.sort();
                  }
                });
              },
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.secondaryTeal : (isDark ? const Color(0xFF1E293B) : Colors.grey.shade200),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : textColor,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // STEP 4: DURATION & FOOD
  Widget _buildStep4DurationFood(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Duration Type selector
        Text('add_med_step_duration'.tr, style: TextStyle(fontSize: isSenior ? 15 : 13, fontWeight: FontWeight.bold, color: textColor)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text('add_med_ongoing'.tr),
              selected: _durationType == 'ongoing',
              selectedColor: AppColors.primaryBlue.withValues(alpha: 0.2),
              onSelected: (val) {
                if (val) setState(() => _durationType = 'ongoing');
              },
            ),
            ChoiceChip(
              label: Text('add_med_for_days'.tr),
              selected: _durationType == 'for_days',
              selectedColor: AppColors.primaryBlue.withValues(alpha: 0.2),
              onSelected: (val) {
                if (val) setState(() => _durationType = 'for_days');
              },
            ),
            ChoiceChip(
              label: Text('add_med_until_date'.tr),
              selected: _durationType == 'until_date',
              selectedColor: AppColors.primaryBlue.withValues(alpha: 0.2),
              onSelected: (val) async {
                if (val) {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now().add(const Duration(days: 7)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setState(() {
                      _durationType = 'until_date';
                      _untilDate = picked;
                    });
                  }
                }
              },
            ),
          ],
        ),

        if (_durationType == 'for_days') ...[
          const SizedBox(height: 10),
          Row(
            children: [7, 10, 14, 30].map((d) {
              final isSel = _durationDays == d;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text('$d days'),
                  selected: isSel,
                  onSelected: (val) {
                    if (val) setState(() => _durationDays = d);
                  },
                ),
              );
            }).toList(),
          ),
        ],

        if (_durationType == 'until_date' && _untilDate != null) ...[
          const SizedBox(height: 8),
          Text(
            'Ends on: ${DateFormat('yyyy-MM-dd').format(_untilDate!)}',
            style: const TextStyle(color: AppColors.secondaryTeal, fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ],

        const SizedBox(height: 16),

        // Meal Timing Chips
        Text('Meal Timing', style: TextStyle(fontSize: isSenior ? 15 : 13, fontWeight: FontWeight.bold, color: textColor)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            {'key': 'before_food', 'label': 'add_med_before_food'.tr},
            {'key': 'after_food', 'label': 'add_med_after_food'.tr},
            {'key': 'with_food', 'label': 'add_med_with_food'.tr},
            {'key': 'any', 'label': 'add_med_any_time'.tr},
          ].map((item) {
            final key = item['key']!;
            final label = item['label']!;
            final isSel = _mealTiming == key;

            return ChoiceChip(
              label: Text(label),
              selected: isSel,
              selectedColor: AppColors.secondaryTeal.withValues(alpha: 0.2),
              labelStyle: TextStyle(
                color: isSel ? AppColors.secondaryTeal : textColor,
                fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
              ),
              onSelected: (val) {
                if (val) setState(() => _mealTiming = key);
              },
            );
          }).toList(),
        ),

        const SizedBox(height: 16),

        // Instructions
        TextField(
          controller: _instructionsController,
          style: TextStyle(fontSize: isSenior ? 14 : 13),
          decoration: InputDecoration(
            labelText: 'add_med_instructions'.tr,
            hintText: 'e.g. Swallow whole with water',
            prefixIcon: const Icon(Icons.info_outline_rounded),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),

        const SizedBox(height: 12),

        // Notes
        TextField(
          controller: _notesController,
          style: TextStyle(fontSize: isSenior ? 14 : 13),
          decoration: InputDecoration(
            labelText: 'add_med_notes'.tr,
            prefixIcon: const Icon(Icons.note_alt_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ],
    );
  }

  // STEP 5: STOCK
  Widget _buildStep5Stock(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _stockController,
          keyboardType: TextInputType.number,
          style: TextStyle(fontSize: isSenior ? 16 : 14),
          decoration: InputDecoration(
            labelText: 'add_med_current_stock'.tr,
            prefixIcon: const Icon(Icons.inventory_2_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _thresholdController,
          keyboardType: TextInputType.number,
          style: TextStyle(fontSize: isSenior ? 16 : 14),
          decoration: InputDecoration(
            labelText: 'add_med_warn_threshold'.tr,
            hintText: 'Default: 5',
            prefixIcon: const Icon(Icons.warning_amber_rounded),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ],
    );
  }

  // STEP 6: REVIEW & SAVE
  Widget _buildStep6Review(bool isDark, Color textColor, Color subtextColor, bool isSenior) {
    final name = _nameController.text.trim();
    final strength = _strengthController.text.trim();
    final dosage = strength.isNotEmpty ? '$strength $_selectedForm' : '1 dose';
    final targetMember = _selectedMember?.name ?? 'Member';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Allergy warnings
        if (_safetyWarnings.isNotEmpty) ...[
          ..._safetyWarnings.map((warning) {
            final isHigh = warning.isHigh;
            final warnColor = isHigh ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: warnColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: warnColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(isHigh ? Icons.warning_rounded : Icons.info_outline_rounded, color: warnColor, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          warning.title,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: warnColor),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          warning.message,
                          style: TextStyle(fontSize: 12, color: textColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],

        // Summary Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: isDark ? Colors.white12 : AppColors.lightBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      name.isNotEmpty ? name : 'Medication Name',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      dosage,
                      style: const TextStyle(color: AppColors.primaryBlue, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('👤 Patient: $targetMember', style: TextStyle(fontSize: 13, color: textColor)),
              const SizedBox(height: 6),
              Text(
                '⏰ Times: ${_scheduledTimes.map((t) => '${_formatTimeOfDay(t)} (${slotFromTimeOfDay(t)})').join(', ')}',
                style: TextStyle(fontSize: 13, color: subtextColor),
              ),
              const SizedBox(height: 6),
              Text(
                '📅 Schedule: ${_selectedDays.length == 7 ? 'Every day' : '${_selectedDays.length} days/week'} • ${_durationType == 'ongoing' ? 'Ongoing' : 'Limited duration'}',
                style: TextStyle(fontSize: 13, color: subtextColor),
              ),
              const SizedBox(height: 6),
              Text(
                '🍽️ Food: ${_mealTiming.replaceAll('_', ' ')} • Stock: ${_stockController.text} pills',
                style: TextStyle(fontSize: 13, color: subtextColor),
              ),
              if (_instructionsController.text.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('📝 Instructions: ${_instructionsController.text}', style: TextStyle(fontSize: 13, color: subtextColor)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
