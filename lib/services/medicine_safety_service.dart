import 'package:familycare/models/family_member_model.dart';

/// Represents a safety warning or dosage advisory for a specific family member.
class MedicineSafetyWarning {
  final String severity; // 'high' | 'info'
  final String title;
  final String message;

  const MedicineSafetyWarning({
    required this.severity,
    required this.title,
    required this.message,
  });

  bool get isHigh => severity.toLowerCase() == 'high';
  bool get isInfo => severity.toLowerCase() == 'info';
}

/// Static service that checks medications against a family member's known allergies
/// and age vulnerabilities.
class MedicineSafetyService {
  /// Informational disclaimer to always show in medical scanner contexts.
  static const String disclaimer =
      'Informational AI assistant only. Not certified medical advice. Always consult a licensed doctor or pharmacist before administering medication.';

  /// Mapping of allergy families/groups to related active pharmaceutical ingredients and brand names.
  static const Map<String, List<String>> _allergyGroups = {
    'penicillin': [
      'penicillin',
      'amoxicillin',
      'ampicillin',
      'amoxiclav',
      'co-amoxiclav',
      'augmentin',
      'cloxacillin',
      'piperacillin',
      'benzylpenicillin',
      'flucloxacillin',
      'penicillamine',
    ],
    'sulfa': [
      'sulfa',
      'sulfamethoxazole',
      'trimethoprim-sulfamethoxazole',
      'co-trimoxazole',
      'bactrim',
      'sulfasalazine',
      'sulfadiazine',
      'sulfisoxazole',
      'septra',
    ],
    'nsaid': [
      'nsaid',
      'aspirin',
      'ibuprofen',
      'diclofenac',
      'naproxen',
      'ketorolac',
      'celecoxib',
      'indomethacin',
      'meloxicam',
      'advil',
      'motrin',
      'aleve',
      'voltaren',
    ],
    'aspirin': [
      'aspirin',
      'acetylsalicylic',
      'ibuprofen',
      'diclofenac',
      'naproxen',
      'ketorolac',
    ],
    'cephalosporin': [
      'cephalosporin',
      'cefalexin',
      'cephalexin',
      'ceftriaxone',
      'cefuroxime',
      'cefixime',
      'cefdinir',
      'keflex',
    ],
    'macrolide': [
      'macrolide',
      'azithromycin',
      'clarithromycin',
      'erythromycin',
      'zithromax',
      'biaxin',
    ],
    'codeine': [
      'codeine',
      'opioid',
      'tramadol',
      'morphine',
      'oxycodone',
      'hydrocodone',
      'fentanyl',
    ],
    'opioid': [
      'opioid',
      'codeine',
      'tramadol',
      'morphine',
      'oxycodone',
      'hydrocodone',
      'fentanyl',
    ],
  };

  /// Checks for allergy conflicts and age-related dosage safety advisories for [member].
  static List<MedicineSafetyWarning> checkAllergies({
    required String medicineName,
    required FamilyMemberModel member,
  }) {
    final List<MedicineSafetyWarning> warnings = [];
    final cleanMed = medicineName.trim().toLowerCase();

    if (cleanMed.isNotEmpty && member.allergies.isNotEmpty) {
      for (final rawAllergy in member.allergies) {
        final cleanAllergy = rawAllergy.trim().toLowerCase();
        if (cleanAllergy.isEmpty || cleanAllergy == 'none') continue;

        // 1. Direct text match (e.g. allergy "Amoxicillin" appearing in "Amoxicillin 500mg")
        bool matched = false;
        if (cleanMed.contains(cleanAllergy) ||
            (cleanAllergy.length >= 4 && cleanAllergy.contains(cleanMed))) {
          matched = true;
        }

        // 2. Dictionary cross-reactive group match
        if (!matched) {
          matched = _matchesAllergyGroup(cleanAllergy, cleanMed);
        }

        if (matched) {
          warnings.add(
            MedicineSafetyWarning(
              severity: 'high',
              title: 'ALLERGY CONFLICT DETECTED: ${rawAllergy.toUpperCase()}',
              message:
                  '${member.name} has a recorded allergy to "$rawAllergy". "$medicineName" matches or contains ingredients from this drug class. Consult a physician before administering!',
            ),
          );
        }
      }
    }

    // 3. Pediatric & Geriatric Safety Advisories
    if (member.age > 0 && member.age < 12) {
      warnings.add(
        MedicineSafetyWarning(
          severity: 'info',
          title: 'Pediatric Dose Verification',
          message:
              '${member.name} is a pediatric patient (age ${member.age}). Dosages are typically calculated by body weight (mg/kg). Verify dosage with a pediatrician or pharmacist.',
        ),
      );
    } else if (member.age >= 65) {
      warnings.add(
        MedicineSafetyWarning(
          severity: 'info',
          title: 'Senior Citizen Care Note',
          message:
              '${member.name} is a senior citizen (age ${member.age}). Renal clearance, interactions with other medications, and sensitive thresholds may require adjusted dosing.',
        ),
      );
    }

    return warnings;
  }

  /// Checks whether an allergy keyword and a medicine string share an allergy class.
  static bool _matchesAllergyGroup(String allergy, String medicine) {
    for (final entry in _allergyGroups.entries) {
      final groupKey = entry.key;
      final drugs = entry.value;

      // Does the allergy match this group?
      final allergyMatchesGroup =
          allergy.contains(groupKey) || drugs.any((d) => allergy.contains(d));

      if (allergyMatchesGroup) {
        // Does the medicine contain any drugs from this group?
        for (final drug in drugs) {
          if (medicine.contains(drug)) {
            return true;
          }
        }
      }
    }
    return false;
  }
}
