import 'package:flutter_test/flutter_test.dart';
import 'package:familycare/services/drug_catalog_service.dart';

void main() {
  group('DrugCatalogService Fuzzy Matching & Autocomplete Tests', () {
    setUp(() {
      DrugCatalogService.setDrugNamesForTesting([
        'Acetaminophen',
        'Albuterol',
        'Amlodipine',
        'Amoxicillin',
        'Aspirin',
        'Atorvastatin',
        'Azithromycin',
        'Carvedilol',
        'Cetirizine',
        'Ciprofloxacin',
        'Clopidogrel',
        'Doxycycline',
        'Duloxetine',
        'Escitalopram',
        'Famotidine',
        'Furosemide',
        'Gabapentin',
        'Hydrochlorothiazide',
        'Ibuprofen',
        'Levothyroxine',
        'Lipitor',
        'Lisinopril',
        'Loratadine',
        'Losartan',
        'Metformin',
        'Metoprolol',
        'Montelukast',
        'Omeprazole',
        'Pantoprazole',
        'Paracetamol',
        'Prednisone',
        'Rosuvastatin',
        'Sertraline',
        'Simvastatin',
        'Spironolactone',
        'Tamsulosin',
        'Tramadol',
        'Trazodone',
        'Zolpidem',
      ]);
    });

    test('Exact matches return highest score 1.0', () {
      final matches = DrugCatalogService.search('Metformin');
      expect(matches, isNotEmpty);
      expect(matches.first.name, equals('Metformin'));
      expect(matches.first.score, equals(1.0));
    });

    test('Case-insensitivity and punctuation normalization', () {
      final matches = DrugCatalogService.search('  --aMoXiCiLliN!!  ');
      expect(matches, isNotEmpty);
      expect(matches.first.name, equals('Amoxicillin'));
      expect(matches.first.score, equals(1.0));
    });

    test('Prefix search returns correct matches', () {
      final matches = DrugCatalogService.search('Lisino');
      expect(matches, isNotEmpty);
      expect(matches.first.name, equals('Lisinopril'));
      expect(matches.first.score, greaterThan(0.85));
    });

    test('Misspelled drug names return intended catalog entry via Levenshtein & trigrams', () {
      // 1. Missing letter: "amoxcillin" -> "Amoxicillin"
      final amox = DrugCatalogService.search('amoxcillin');
      expect(amox, isNotEmpty);
      expect(amox.first.name, equals('Amoxicillin'));

      // 2. Extra letter / typo: "lipitorr" -> "Lipitor"
      final lip = DrugCatalogService.search('lipitorr');
      expect(lip, isNotEmpty);
      expect(lip.first.name, equals('Lipitor'));

      // 3. Typo in middle: "atorvastin" -> "Atorvastatin"
      final ator = DrugCatalogService.search('atorvastin');
      expect(ator, isNotEmpty);
      expect(ator.first.name, equals('Atorvastatin'));

      // 4. Phonetic typo: "paracetomol" -> "Paracetamol"
      final para = DrugCatalogService.search('paracetomol');
      expect(para, isNotEmpty);
      expect(para.first.name, equals('Paracetamol'));

      // 5. Short typo: "ibprofen" -> "Ibuprofen"
      final ibu = DrugCatalogService.search('ibprofen');
      expect(ibu, isNotEmpty);
      expect(ibu.first.name, equals('Ibuprofen'));
    });

    test('Empty or whitespace query returns empty list', () {
      expect(DrugCatalogService.search(''), isEmpty);
      expect(DrugCatalogService.search('   '), isEmpty);
      expect(DrugCatalogService.search('123!?'), isEmpty);
    });
  });
}
