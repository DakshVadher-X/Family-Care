import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/services/drug_catalog_service.dart';

/// Represents parsed metadata from an image of a medicine container or prescription.
class MedicineScanResult {
  final String rawText;
  final String medicineName;
  final String strength;
  final String? form;
  final String? expiry;
  final double confidence;
  final List<String> candidateNames;
  final double topMatchScore;

  const MedicineScanResult({
    this.rawText = '',
    this.medicineName = '',
    this.strength = '',
    this.form,
    this.expiry,
    this.confidence = 0.0,
    this.candidateNames = const [],
    this.topMatchScore = 0.0,
  });

  factory MedicineScanResult.empty() => const MedicineScanResult();

  bool get isEmpty => medicineName.isEmpty && strength.isEmpty && rawText.isEmpty;
  bool get isNotEmpty => !isEmpty;
  bool get isLowConfidence => topMatchScore < 0.65 || medicineName.isEmpty;
}

/// Static service that performs OCR and text parsing on medicine packaging and prescriptions.
class MedicineScanService {
  /// When true, attempts a remote AI backend extraction before falling back to on-device OCR.
  /// Kept OFF by default to keep recognition fast and completely offline.
  static const bool useBackendAi = false;

  /// Scans an image file of medicine packaging, bottle, or prescription slip.
  static Future<MedicineScanResult> scanImage(File image) async {
    return scanImages([image]);
  }

  /// Scans multiple images (e.g. front and back) and merges the recognized text.
  static Future<MedicineScanResult> scanImages(List<File> images) async {
    if (images.isEmpty) return MedicineScanResult.empty();

    if (useBackendAi && images.length == 1) {
      final backendResult = await _tryBackendExtraction(images.first);
      if (backendResult != null && backendResult.isNotEmpty) {
        return backendResult;
      }
    }

    return _performOnDeviceOcr(images);
  }

  /// On-device OCR using Google ML Kit Text Recognition with Latin script across one or more photos.
  static Future<MedicineScanResult> _performOnDeviceOcr(List<File> images) async {
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final StringBuffer combinedRaw = StringBuffer();
      final List<_LineCandidate> allLines = [];

      for (final image in images) {
        final inputImage = InputImage.fromFile(image);
        final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);

        if (recognizedText.text.trim().isNotEmpty) {
          if (combinedRaw.isNotEmpty) combinedRaw.writeln('\n---');
          combinedRaw.write(recognizedText.text);

          for (final block in recognizedText.blocks) {
            for (final line in block.lines) {
              final text = line.text.trim();
              if (text.isNotEmpty) {
                allLines.add(_LineCandidate(
                  text: text,
                  rect: line.boundingBox,
                ));
              }
            }
          }
        }
      }

      final rawText = combinedRaw.toString();
      if (rawText.trim().isEmpty) {
        return MedicineScanResult.empty();
      }

      return _parseRecognizedText(rawText, allLines);
    } catch (_) {
      // Gracefully handle any OCR or file errors without crashing
      return MedicineScanResult.empty();
    } finally {
      await textRecognizer.close();
    }
  }

  /// Parses text blocks and lines into structured medicine fields.
  static MedicineScanResult _parseRecognizedText(String rawText, List<_LineCandidate> lineCandidates) {
    // 1. Extract Strength / Dosage
    final strength = extractStrength(rawText);

    // 2. Extract Dosage Form
    final form = extractForm(rawText);

    // 3. Extract Expiry Date
    final expiry = extractExpiry(rawText);

    // 4. Extract Medicine Name Candidates using DrugCatalog fuzzy ranking
    final candidateResult = _extractNameAndCandidates(lineCandidates, rawText: rawText);

    // 5. Calculate overall confidence heuristic
    double confidence = 0.0;
    if (candidateResult.name.isNotEmpty) confidence += 0.40;
    if (candidateResult.topScore >= 0.70) confidence += 0.20;
    if (strength.isNotEmpty) confidence += 0.20;
    if (form != null) confidence += 0.10;
    if (expiry != null) confidence += 0.10;
    confidence = confidence.clamp(0.0, 1.0);

    return MedicineScanResult(
      rawText: rawText,
      medicineName: candidateResult.name,
      strength: strength,
      form: form,
      expiry: expiry,
      confidence: confidence,
      candidateNames: candidateResult.candidates,
      topMatchScore: candidateResult.topScore,
    );
  }

  /// Regex pattern matching common pharmaceutical strengths:
  /// Examples: 500mg, 500 mg, 250mg/5ml, 20mcg, 1000 IU, 0.5g, 10ml, 5%
  static final RegExp _strengthRegex = RegExp(
    r'\b(\d+(?:\.\d+)?\s*(?:mg(?:\s*\/\s*\d*(?:\.\d+)?\s*m[lL])?|mcg|µg|g|m[lL]|IU|%))(?=\s|$|[^\w%])',
    caseSensitive: false,
  );

  /// Public strength extractor for testing and processing.
  static String extractStrength(String text) {
    final match = _strengthRegex.firstMatch(text);
    if (match != null) {
      return match.group(1)!.replaceAll(RegExp(r'\s+'), '');
    }
    return '';
  }

  /// Pharmaceutical dosage forms map.
  static const Map<String, String> _formKeywords = {
    'tablet': 'Tablet',
    'tablets': 'Tablet',
    'tab': 'Tablet',
    'tabs': 'Tablet',
    'capsule': 'Capsule',
    'capsules': 'Capsule',
    'cap': 'Capsule',
    'caps': 'Capsule',
    'syrup': 'Syrup',
    'suspension': 'Suspension',
    'injection': 'Injection',
    'inj': 'Injection',
    'drops': 'Drops',
    'cream': 'Cream',
    'ointment': 'Ointment',
    'solution': 'Solution',
    'inhaler': 'Inhaler',
    'gel': 'Gel',
    'lotion': 'Lotion',
  };

  /// Public form extractor.
  static String? extractForm(String text) {
    final lower = text.toLowerCase();
    for (final entry in _formKeywords.entries) {
      final reg = RegExp(r'\b' + RegExp.escape(entry.key) + r'\b', caseSensitive: false);
      if (reg.hasMatch(lower)) {
        return entry.value;
      }
    }
    return null;
  }

  /// Expiration date patterns (EXP, EXPIRY, USE BEFORE, etc.)
  static final RegExp _expiryWithPrefixRegex = RegExp(
    r'(?:exp(?:iry|\.|\s*date)?|use\s*before|best\s*before|val(?:\.|\s*date)?)\s*[:.\-]?\s*(\d{1,2}[\/\-](?:\d{4}|\d{2})|\d{1,2}[\/\-]\d{1,2}[\/\-](?:\d{4}|\d{2})|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[\s\/\-]*(?:\d{4}|\d{2}))',
    caseSensitive: false,
  );

  static final RegExp _standaloneExpiryRegex = RegExp(
    r'\b(0[1-9]|1[0-2])[\/\-](20\d{2}|\d{2})\b',
  );

  /// Public expiry date extractor.
  static String? extractExpiry(String text) {
    final prefixMatch = _expiryWithPrefixRegex.firstMatch(text);
    if (prefixMatch != null && prefixMatch.group(1) != null) {
      return prefixMatch.group(1)!.trim();
    }

    final standaloneMatch = _standaloneExpiryRegex.firstMatch(text);
    if (standaloneMatch != null) {
      return standaloneMatch.group(0)!.trim();
    }

    return null;
  }

  /// Checks if an expiry date string is already expired compared to current date.
  static bool isDateExpired(String expiryText) {
    try {
      final clean = expiryText.trim();
      final parts = clean.split(RegExp(r'[\/\-\.]'));
      if (parts.length == 2) {
        final month = int.tryParse(parts[0]);
        var year = int.tryParse(parts[1]);
        if (month != null && year != null) {
          if (year < 100) year += 2000;
          final now = DateTime.now();
          if (year < now.year) return true;
          if (year == now.year && month < now.month) return true;
        }
      } else if (parts.length == 3) {
        var year = int.tryParse(parts[2]);
        final month = int.tryParse(parts[1]);
        if (year != null && month != null) {
          if (year < 100) year += 2000;
          final now = DateTime.now();
          if (year < now.year) return true;
          if (year == now.year && month < now.month) return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// Words and phrases commonly found on medicine packaging that are NOT medicine names.
  static const Set<String> _blacklistWords = {
    'rx', 'rx only', 'prescription', 'ip', 'bp', 'usp', 'ph', 'eur',
    'tablet', 'tablets', 'capsule', 'capsules', 'syrup', 'suspension',
    'injection', 'drops', 'ointment', 'cream', 'mg', 'ml', 'g', 'mcg',
    'batch', 'batch no', 'b.no', 'b. no', 'lot', 'lot no',
    'mfg', 'mfg date', 'mfd', 'mfg.', 'mfd.', 'expiry', 'exp', 'exp date', 'exp.',
    'mrp', 'm.r.p', 'rs', 'inr', 'price', 'taxes', 'incl', 'each',
    'film coated', 'film-coated', 'uncoated', 'sugar coated', 'enteric coated',
    'store in', 'store below', 'keep out', 'reach of children',
    'dosage', 'as directed', 'by physician', 'physician', 'doctor',
    'manufactured', 'marketed', 'mkt', 'mfd by', 'mkt by', 'ltd', 'pvt', 'inc',
    'pharma', 'pharmaceuticals', 'laboratories', 'warning', 'caution',
    'schedule h', 'schedule h1', 'schedule g', 'schedule x', 'net contents', 'contents',
    'for oral use', 'shake well', 'composition', 'contains', 'generic',
    'protect from light', 'protect from moisture', 'temperature',
    'store in a cool place', 'store in a cool', 'cool place', 'dry place',
    'keep out of reach', 'store at', 'keep tightly closed',
  };

  /// Extracts name candidates by combining catalog matching with visual OCR prominence.
  static _CandidateResult _extractNameAndCandidates(
    List<_LineCandidate> lines, {
    required String rawText,
  }) {
    // 1. First, find best raw OCR line candidate based on height and position
    final rawLineCandidates = _extractRawOcrCandidates(lines);
    final bestRawLine = rawLineCandidates.isNotEmpty ? rawLineCandidates.first : '';

    // 2. Tokenize and bigram match against DrugCatalogService
    final Map<String, double> catalogScores = {};

    for (final line in lines) {
      // Strip noise words
      var cleaned = line.text;
      cleaned = cleaned.replaceAll(_strengthRegex, ' ');
      cleaned = cleaned.replaceAll(RegExp(r'[^a-zA-Z\s]'), ' ');

      final tokens = cleaned
          .split(RegExp(r'\s+'))
          .map((w) => w.trim())
          .where((w) => w.length >= 3 && !_isNoiseWord(w.toLowerCase()))
          .toList();

      // Check single tokens
      for (final token in tokens) {
        final matches = DrugCatalogService.search(token, limit: 3);
        for (final m in matches) {
          if (!catalogScores.containsKey(m.name) || catalogScores[m.name]! < m.score) {
            catalogScores[m.name] = m.score;
          }
        }
      }

      // Check bigrams
      for (int i = 0; i < tokens.length - 1; i++) {
        final bigram = '${tokens[i]} ${tokens[i + 1]}';
        final matches = DrugCatalogService.search(bigram, limit: 3);
        for (final m in matches) {
          if (!catalogScores.containsKey(m.name) || catalogScores[m.name]! < m.score) {
            catalogScores[m.name] = m.score;
          }
        }
      }
    }

    // Sort catalog matches
    final sortedCatalog = catalogScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final top3Catalog = sortedCatalog.take(3).map((e) => e.key).toList();
    final double topScore = sortedCatalog.isNotEmpty ? sortedCatalog.first.value : 0.0;

    // Build candidate list: top 3 catalog matches plus best raw OCR line
    final List<String> candidateNames = [];
    for (final cat in top3Catalog) {
      if (!candidateNames.contains(cat)) {
        candidateNames.add(cat);
      }
    }
    if (bestRawLine.isNotEmpty && !candidateNames.any((c) => c.toLowerCase() == bestRawLine.toLowerCase())) {
      candidateNames.add(bestRawLine);
    }

    // Determine default medicine name:
    // If top catalog match is strong (>= 0.70), use it; otherwise prefer best raw OCR line
    String pickedName;
    if (topScore >= 0.70 && top3Catalog.isNotEmpty) {
      pickedName = top3Catalog.first;
    } else if (bestRawLine.isNotEmpty) {
      pickedName = bestRawLine;
    } else if (top3Catalog.isNotEmpty) {
      pickedName = top3Catalog.first;
    } else {
      pickedName = '';
    }

    return _CandidateResult(
      name: pickedName,
      candidates: candidateNames,
      topScore: topScore,
    );
  }

  static bool _isNoiseWord(String w) {
    return _blacklistWords.contains(w);
  }

  static List<String> _extractRawOcrCandidates(List<_LineCandidate> lines) {
    final List<MapEntry<String, double>> scored = [];
    final seen = <String>{};

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      var candidate = line.text.replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), '').trim();
      if (candidate.length < 3 || candidate.length > 50) continue;

      final lower = candidate.toLowerCase();
      bool blacklisted = false;
      for (final b in _blacklistWords) {
        if (lower == b || lower.startsWith('$b ') || lower.startsWith('$b:') || lower.startsWith('$b-')) {
          blacklisted = true;
          break;
        }
      }
      if (blacklisted) continue;

      var cleaned = candidate.replaceAll(_strengthRegex, '');
      cleaned = cleaned.replaceAll(
        RegExp(r'\b(tablets?|capsules?|syrup|oral suspension|injection|drops?|cream|ointment|ip|bp|usp)\b', caseSensitive: false),
        '',
      );
      cleaned = cleaned.replaceAll(RegExp(r'[^a-zA-Z0-9\s\-]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

      if (cleaned.length < 3 || RegExp(r'^\d+$').hasMatch(cleaned)) continue;

      final norm = cleaned.toLowerCase();
      if (seen.contains(norm)) continue;
      seen.add(norm);

      double score = line.rect.height <= 0 ? 16.0 : line.rect.height;
      score += (lines.length - i) * 1.5;
      final alphaCount = cleaned.runes.where((r) => (r >= 65 && r <= 90) || (r >= 97 && r <= 122)).length;
      score *= (0.5 + 0.5 * (alphaCount / cleaned.length));

      scored.add(MapEntry(_capitalize(cleaned), score));
    }

    scored.sort((a, b) => b.value.compareTo(a.value));
    return scored.map((e) => e.key).toList();
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + (word.length > 1 ? word.substring(1) : '');
    }).join(' ');
  }

  /// Optional backend extraction hook.
  static Future<MedicineScanResult?> _tryBackendExtraction(File image) async {
    try {
      final bytes = await image.readAsBytes();
      final base64Image = base64Encode(bytes);

      final response = await ApiClient.request(
        ApiEndpoints.scanMedicine,
        method: 'POST',
        body: {'image': base64Image},
      );

      if (response != null && response is Map<String, dynamic>) {
        final medicineName = response['medicineName']?.toString() ?? '';
        final strength = response['strength']?.toString() ?? '';
        final form = response['form']?.toString();
        final expiry = response['expiry']?.toString();
        final rawText = response['rawText']?.toString() ?? '';
        final confidence = (response['confidence'] is num)
            ? (response['confidence'] as num).toDouble()
            : 0.85;

        final candidates = <String>[];
        if (response['candidateNames'] is List) {
          for (final item in response['candidateNames']) {
            if (item != null) candidates.add(item.toString());
          }
        }

        return MedicineScanResult(
          rawText: rawText,
          medicineName: medicineName,
          strength: strength,
          form: form,
          expiry: expiry,
          confidence: confidence,
          candidateNames: candidates,
        );
      }
    } catch (_) {}
    return null;
  }
}

class _LineCandidate {
  final String text;
  final Rect rect;

  _LineCandidate({required this.text, required this.rect});
}

class _CandidateResult {
  final String name;
  final List<String> candidates;
  final double topScore;

  _CandidateResult({required this.name, required this.candidates, required this.topScore});
}
