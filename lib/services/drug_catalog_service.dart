import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';

/// Represents a matched drug with its similarity score.
class DrugMatch {
  final String name;
  final double score;

  const DrugMatch({required this.name, required this.score});

  @override
  String toString() => '$name ($score)';
}

/// Service providing drug name catalog autocomplete and fuzzy searching.
class DrugCatalogService {
  static const String defaultAsset = 'assets/data/drug_names.json';
  static List<String> _drugs = [];
  static bool _isLoaded = false;

  static List<String> get allDrugs => List.unmodifiable(_drugs);
  static bool get isLoaded => _isLoaded;

  /// Loads the drug catalog from assets. Safe to call multiple times.
  static Future<void> init({String assetPath = defaultAsset}) async {
    if (_isLoaded && _drugs.isNotEmpty && assetPath == defaultAsset) return;
    try {
      final jsonStr = await rootBundle.loadString(assetPath);
      final decoded = jsonDecode(jsonStr);
      if (decoded is Map && decoded['drugs'] is List) {
        _drugs = (decoded['drugs'] as List).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
        _isLoaded = true;
      }
    } catch (_) {
      // Fallback starter items if asset loading fails
      if (_drugs.isEmpty) {
        _drugs = [
          'Acetaminophen', 'Albuterol', 'Amlodipine', 'Amoxicillin', 'Aspirin',
          'Atorvastatin', 'Azithromycin', 'Carvedilol', 'Cetirizine', 'Ciprofloxacin',
          'Clopidogrel', 'Doxycycline', 'Duloxetine', 'Escitalopram', 'Famotidine',
          'Furosemide', 'Gabapentin', 'Hydrochlorothiazide', 'Ibuprofen', 'Levothyroxine',
          'Lisinopril', 'Loratadine', 'Losartan', 'Metformin', 'Metoprolol',
          'Montelukast', 'Omeprazole', 'Pantoprazole', 'Paracetamol', 'Prednisone',
          'Rosuvastatin', 'Sertraline', 'Simvastatin', 'Spironolactone', 'Tamsulosin',
          'Tramadol', 'Trazodone', 'Zolpidem',
        ];
        _isLoaded = true;
      }
    }
  }

  /// Manually populate for unit tests without Flutter asset bundle.
  static void setDrugNamesForTesting(List<String> names) {
    _drugs = List.from(names);
    _isLoaded = true;
  }

  /// Normalizes a string by lowercasing and stripping non-alphabetic characters.
  static String normalize(String s) {
    return s.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '').trim();
  }

  /// Calculates Levenshtein edit distance between two strings.
  static int levenshteinDistance(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    List<int> v0 = List<int>.generate(t.length + 1, (i) => i);
    List<int> v1 = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i < s.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        int cost = (s.codeUnitAt(i) == t.codeUnitAt(j)) ? 0 : 1;
        v1[j + 1] = [v1[j] + 1, v0[j + 1] + 1, v0[j] + cost].reduce((a, b) => a < b ? a : b);
      }
      for (int j = 0; j <= t.length; j++) {
        v0[j] = v1[j];
      }
    }
    return v1[t.length];
  }

  /// Calculates trigram (or bigram for short words) similarity between two strings (0.0 to 1.0).
  static double trigramSimilarity(String s, String t) {
    if (s == t) return 1.0;
    if (s.isEmpty || t.isEmpty) return 0.0;

    final n = (s.length < 4 || t.length < 4) ? 2 : 3;
    final gramsS = _getNGrams(s, n);
    final gramsT = _getNGrams(t, n);

    if (gramsS.isEmpty || gramsT.isEmpty) {
      return s.toLowerCase() == t.toLowerCase() ? 1.0 : 0.0;
    }

    int matches = 0;
    final copyT = Map<String, int>.from(gramsT);
    gramsS.forEach((gram, countS) {
      if (copyT.containsKey(gram)) {
        final countT = copyT[gram]!;
        matches += min(countS, countT);
      }
    });

    final totalGrams = gramsS.values.reduce((a, b) => a + b) + gramsT.values.reduce((a, b) => a + b);
    return (2.0 * matches) / totalGrams;
  }

  static Map<String, int> _getNGrams(String s, int n) {
    final map = <String, int>{};
    if (s.length < n) {
      map[s] = 1;
      return map;
    }
    for (int i = 0; i <= s.length - n; i++) {
      final gram = s.substring(i, i + n);
      map[gram] = (map[gram] ?? 0) + 1;
    }
    return map;
  }

  /// Searches for drug names matching [query] using normalized prefix and fuzzy matching.
  /// Returns top [limit] matches sorted by descending score.
  static List<DrugMatch> search(String query, {int limit = 5}) {
    final cleanQuery = normalize(query);
    if (cleanQuery.isEmpty) return const [];

    final List<DrugMatch> matches = [];

    for (final drug in _drugs) {
      final cleanDrug = normalize(drug);
      if (cleanDrug.isEmpty) continue;

      double score = 0.0;

      if (cleanDrug == cleanQuery) {
        score = 1.0;
      } else if (cleanDrug.startsWith(cleanQuery)) {
        // High score for prefix match, scaled by query proportion
        score = 0.85 + 0.15 * (cleanQuery.length / cleanDrug.length);
      } else if (cleanQuery.startsWith(cleanDrug)) {
        score = 0.80 + 0.15 * (cleanDrug.length / cleanQuery.length);
      } else if (cleanDrug.contains(cleanQuery)) {
        score = 0.70 + 0.15 * (cleanQuery.length / cleanDrug.length);
      } else {
        // Fuzzy calculation
        final maxLen = max(cleanQuery.length, cleanDrug.length);
        final dist = levenshteinDistance(cleanQuery, cleanDrug);
        final levSim = maxLen > 0 ? (1.0 - (dist / maxLen)).clamp(0.0, 1.0) : 0.0;
        final triSim = trigramSimilarity(cleanQuery, cleanDrug);

        // Combined fuzzy score
        score = 0.5 * levSim + 0.5 * triSim;

        // Penalty for extreme length differences
        final lenRatio = min(cleanQuery.length, cleanDrug.length) / maxLen;
        score *= (0.6 + 0.4 * lenRatio);
      }

      if (score >= 0.35) {
        matches.add(DrugMatch(name: drug, score: score));
      }
    }

    matches.sort((a, b) => b.score.compareTo(a.score));
    return matches.take(limit).toList();
  }
}
