import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';

/// Represents parsed metadata from an image of a medicine container or prescription.
class MedicineScanResult {
  final String rawText;
  final String medicineName;
  final String strength;
  final String? form;
  final String? expiry;
  final double confidence;
  final List<String> candidateNames;

  const MedicineScanResult({
    this.rawText = '',
    this.medicineName = '',
    this.strength = '',
    this.form,
    this.expiry,
    this.confidence = 0.0,
    this.candidateNames = const [],
  });

  factory MedicineScanResult.empty() => const MedicineScanResult();

  bool get isEmpty => medicineName.isEmpty && strength.isEmpty && rawText.isEmpty;
  bool get isNotEmpty => !isEmpty;
}

/// Static service that performs OCR and text parsing on medicine packaging and prescriptions.
class MedicineScanService {
  /// When true, attempts a remote AI backend extraction before falling back to on-device OCR.
  /// Kept OFF by default to keep recognition fast and completely offline.
  static const bool useBackendAi = false;

  /// Scans an image file of medicine packaging, bottle, or prescription slip.
  static Future<MedicineScanResult> scanImage(File image) async {
    if (useBackendAi) {
      final backendResult = await _tryBackendExtraction(image);
      if (backendResult != null && backendResult.isNotEmpty) {
        return backendResult;
      }
    }

    return _performOnDeviceOcr(image);
  }

  /// On-device OCR using Google ML Kit Text Recognition with Latin script.
  static Future<MedicineScanResult> _performOnDeviceOcr(File image) async {
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFile(image);
      final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);

      final rawText = recognizedText.text;
      if (rawText.trim().isEmpty) {
        return MedicineScanResult.empty();
      }

      return _parseRecognizedText(recognizedText);
    } catch (_) {
      // Gracefully handle any OCR or file errors without crashing
      return MedicineScanResult.empty();
    } finally {
      await textRecognizer.close();
    }
  }

  /// Parses text blocks and lines into structured medicine fields.
  static MedicineScanResult _parseRecognizedText(RecognizedText recognizedText) {
    final rawText = recognizedText.text;

    // Collect all lines with bounding box info
    final List<_LineCandidate> lineCandidates = [];

    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        final text = line.text.trim();
        if (text.isNotEmpty) {
          lineCandidates.add(_LineCandidate(
            text: text,
            rect: line.boundingBox,
          ));
        }
      }
    }

    // 1. Extract Strength / Dosage
    final strength = _extractStrength(rawText);

    // 2. Extract Dosage Form
    final form = _extractForm(rawText);

    // 3. Extract Expiry Date
    final expiry = _extractExpiry(rawText);

    // 4. Extract Medicine Name Candidates
    final candidates = _extractNameCandidates(lineCandidates, strength: strength, form: form);
    final medicineName = candidates.isNotEmpty ? candidates.first : '';
    final alternativeCandidates = candidates.length > 1
        ? candidates.sublist(1).take(4).toList()
        : <String>[];

    // 5. Calculate simple confidence heuristic (0.0 to 1.0)
    double confidence = 0.0;
    if (medicineName.isNotEmpty) confidence += 0.45;
    if (strength.isNotEmpty) confidence += 0.25;
    if (form != null) confidence += 0.15;
    if (expiry != null) confidence += 0.15;
    confidence = confidence.clamp(0.0, 1.0);

    return MedicineScanResult(
      rawText: rawText,
      medicineName: medicineName,
      strength: strength,
      form: form,
      expiry: expiry,
      confidence: confidence,
      candidateNames: alternativeCandidates,
    );
  }

  /// Regex pattern matching common pharmaceutical strengths:
  /// Examples: 500mg, 500 mg, 250mg/5ml, 20mcg, 1000 IU, 0.5g, 10ml, 5%
  static final RegExp _strengthRegex = RegExp(
    r'\b(\d+(?:\.\d+)?\s*(?:mg(?:\s*\/\s*\d*(?:\.\d+)?\s*m[lL])?|mcg|µg|g|m[lL]|IU|%))\b',
    caseSensitive: false,
  );

  static String _extractStrength(String text) {
    final match = _strengthRegex.firstMatch(text);
    if (match != null) {
      return match.group(1)!.replaceAll(RegExp(r'\s+'), '');
    }
    return '';
  }

  /// Pharmaceutical dosage forms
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

  static String? _extractForm(String text) {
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

  static String? _extractExpiry(String text) {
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
    'schedule h', 'schedule g', 'schedule x', 'net contents', 'contents',
    'for oral use', 'shake well', 'composition', 'contains', 'generic',
    'protect from light', 'protect from moisture', 'temperature',
  };

  /// Extracts candidate names and ranks them based on text height and visual prominence.
  static List<String> _extractNameCandidates(
    List<_LineCandidate> lines, {
    required String strength,
    required String? form,
  }) {
    final List<MapEntry<String, double>> scoredCandidates = [];
    final seen = <String>{};

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      var candidate = line.text;

      // Clean leading and trailing punctuation and whitespace
      candidate = candidate.replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), '').trim();

      if (candidate.length < 3 || candidate.length > 50) continue;

      final lower = candidate.toLowerCase();

      // Check against blacklist
      bool isBlacklisted = false;
      for (final black in _blacklistWords) {
        if (lower == black ||
            lower.startsWith('$black ') ||
            lower.startsWith('$black:') ||
            lower.startsWith('$black-')) {
          isBlacklisted = true;
          break;
        }
      }
      if (isBlacklisted) continue;

      // Clean out strength / form suffix from line to get the root brand/medicine name
      // e.g. "Amoxicillin 500mg Tablets" -> "Amoxicillin"
      var cleanedName = candidate;
      cleanedName = cleanedName.replaceAll(_strengthRegex, '');
      cleanedName = cleanedName.replaceAll(
        RegExp(r'\b(tablets?|capsules?|syrup|oral suspension|injection|drops?|cream|ointment|ip|bp|usp)\b', caseSensitive: false),
        '',
      );
      cleanedName = cleanedName.replaceAll(RegExp(r'[^a-zA-Z0-9\s\-]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

      if (cleanedName.length < 3) continue;
      if (RegExp(r'^\d+$').hasMatch(cleanedName)) continue; // Pure numbers

      final normalizedKey = cleanedName.toLowerCase();
      if (seen.contains(normalizedKey)) continue;
      seen.add(normalizedKey);

      // Scoring heuristic:
      // - Larger bounding box height gets higher score (more prominent packaging title)
      // - Earlier position in OCR stream gets modest bonus
      // - Purely alphabetic gets bonus
      double score = line.rect.height;
      if (score <= 0) score = 16.0;

      // Position penalty (first lines are often headers/brand names)
      score += (lines.length - i) * 1.5;

      // Alphabetic bonus
      final alphaCount = cleanedName.runes.where((r) => (r >= 65 && r <= 90) || (r >= 97 && r <= 122)).length;
      final alphaRatio = alphaCount / cleanedName.length;
      score *= (0.5 + 0.5 * alphaRatio);

      // Prefer capitalized/title-case names
      scoredCandidates.add(MapEntry(_capitalize(cleanedName), score));
    }

    scoredCandidates.sort((a, b) => b.value.compareTo(a.value));

    return scoredCandidates.map((e) => e.key).toList();
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + (word.length > 1 ? word.substring(1) : '');
    }).join(' ');
  }

  /// Optional backend extraction hook.
  /// If [useBackendAi] is enabled, sends base64 image data to backend for extraction.
  /// Silently returns null on any error so caller falls back to on-device OCR.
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
    } catch (_) {
      // Backend unavailable or timed out; fallback to local OCR
    }
    return null;
  }
}

class _LineCandidate {
  final String text;
  final Rect rect;

  _LineCandidate({required this.text, required this.rect});
}
