import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/features/appointments/data/models/appointment_model.dart';
import 'package:familycare/features/appointments/data/services/appointment_service.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/dashboard/data/services/activity_service.dart';
import 'package:familycare/features/family/data/models/family_member_model.dart';
import 'package:familycare/features/family/data/services/family_chat_service.dart';
import 'package:familycare/features/family/data/services/family_service.dart';
import 'package:familycare/features/medicines/data/models/medicine_model.dart';
import 'package:familycare/features/medicines/data/services/medicine_service.dart';
import 'package:familycare/features/notifications/data/services/notification_service.dart';
import 'package:familycare/features/records/data/models/health_record_model.dart';
import 'package:familycare/features/records/data/services/record_service.dart';
import 'package:familycare/features/support/data/services/support_ticket_service.dart';
import 'package:familycare/features/vitals/data/services/vitals_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<String> seenRequests = [];

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    ApiClient.baseUrl = 'http://localhost:8080';
    ApiClient.allowNetworkInTests = false;
    seenRequests.clear();
    await AuthService.clearSession();
    SyncQueueService.stopPeriodicSync();
  });

  tearDown(() async {
    SyncQueueService.stopPeriodicSync();
    ApiClient.testClient = null;
    await AuthService.clearSession();
  });

  test('All Flutter services sync cleanly against Spring Boot REST JSON contracts', () async {
    int meCalls = 0;

    http.Response jsonRes(Object body, [int status = 200]) => http.Response.bytes(
          utf8.encode(body is String ? body : jsonEncode(body)),
          status,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );

    ApiClient.testClient = MockClient((http.Request req) async {
      seenRequests.add('${req.method} ${req.url.path}');
      final path = req.url.path;

      if (path == ApiEndpoints.health && req.method == 'GET') {
        return jsonRes({'status': 'UP'});
      }
      if (path == ApiEndpoints.login && req.method == 'POST') {
        return jsonRes({
          'accessToken': 'jwt-access-1',
          'refreshToken': 'jwt-refresh-1',
          'tokenType': 'Bearer',
          'expiresIn': 3600,
          'userId': '4',
          'email': 'neetyampatel@gmail.com',
          'fullName': 'Neetyam Patel',
        });
      }
      if (path == ApiEndpoints.refresh && req.method == 'POST') {
        return jsonRes({'accessToken': 'jwt-access-2', 'refreshToken': 'jwt-refresh-2'});
      }
      if (path == ApiEndpoints.me && req.method == 'GET') {
        meCalls++;
        if (meCalls == 2) {
          return jsonRes({'message': 'Expired'}, 401);
        }
        expect(req.headers['Authorization'], meCalls >= 3 ? 'Bearer jwt-access-2' : 'Bearer jwt-access-1');
        return jsonRes({
          'id': 4,
          'fullName': 'Neetyam Patel',
          'email': 'neetyampatel@gmail.com',
          'householdRole': 'FAMILY_ADMIN',
          'phone': '9876543210',
        });
      }
      if (path == ApiEndpoints.familyMembers) {
        if (req.method == 'GET') {
          return jsonRes({
            'items': [
              {
                'id': 11,
                'fullName': 'Grandma Rose',
                'relationship': 'Grandparent',
                'age': 78,
                'bloodType': 'O+',
                'allergies': 'Penicillin',
                'chronicConditions': 'Hypertension',
              },
            ],
          });
        }
        if (req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['fullName'], 'Uncle Arjun');
          return jsonRes({
            'id': 12,
            'fullName': 'Uncle Arjun',
            'relationship': 'Sibling',
            'age': 45,
            'bloodType': 'A+',
            'allergies': '',
            'chronicConditions': 'Healthy',
          }, 201);
        }
      }
      if (path == ApiEndpoints.medicines) {
        if (req.method == 'GET') {
          return jsonRes({
            'items': [
              {
                'id': 21,
                'familyMemberId': 11,
                'memberName': 'Grandma Rose',
                'name': 'Metformin',
                'dosage': '500mg',
                'timeOfDay': '08:00 AM',
                'stockCount': 30,
                'takenToday': false,
                'active': true,
              },
            ],
          });
        }
        if (req.method == 'POST') {
          return jsonRes({
            'id': 22,
            'familyMemberId': 11,
            'memberName': 'Grandma Rose',
            'name': 'Amlodipine',
            'dosage': '5mg',
            'timeOfDay': '08:00 AM',
            'stockCount': 30,
            'takenToday': false,
            'active': true,
          }, 201);
        }
      }
      if (path == ApiEndpoints.medicineTake('21') && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final taken = body['taken'] == true;
        return jsonRes({'id': 21, 'stockCount': taken ? 29 : 30, 'takenToday': taken});
      }
      if (path == ApiEndpoints.appointments) {
        if (req.method == 'GET') {
          return jsonRes({
            'items': [
              {
                'id': 31,
                'familyMemberId': 11,
                'memberName': 'Grandma Rose',
                'doctorName': 'Dr. Priya Nair',
                'specialty': 'Cardiology',
                'dateTime': '2026-12-01T10:30:00',
                'notes': 'City Heart Clinic',
                'status': 'SCHEDULED',
              },
            ],
          });
        }
        if (req.method == 'POST') {
          return jsonRes({
            'id': 32,
            'familyMemberId': 11,
            'memberName': 'Grandma Rose',
            'doctorName': 'Dr. Kabir Verma',
            'specialty': 'Neurology',
            'dateTime': '2026-12-05T15:00:00',
            'notes': 'Apollo Hospital',
            'status': 'SCHEDULED',
          }, 201);
        }
      }
      if (path == ApiEndpoints.records) {
        if (req.method == 'GET') {
          return jsonRes({
            'items': [
              {
                'id': 41,
                'memberId': 11,
                'memberName': 'Grandma Rose',
                'title': 'Annual Lipid Panel',
                'type': 'LAB_REPORT',
                'recordDate': '2026-11-20',
                'notes': 'All lipids normal',
                'fileUrl': '/api/v1/records/41/file',
              },
            ],
          });
        }
        if (req.method == 'POST') {
          return jsonRes({
            'id': 42,
            'memberId': 11,
            'memberName': 'Grandma Rose',
            'title': 'ECG Report',
            'type': 'LAB_REPORT',
            'recordDate': '2026-11-26',
            'notes': 'Sinus rhythm',
          }, 201);
        }
      }
      if (path == ApiEndpoints.vitals && req.method == 'GET') {
        return jsonRes({
          'items': [
            {
              'id': 51,
              'memberId': 11,
              'memberName': 'Grandma Rose',
              'type': 'BP',
              'value1': 122.0,
              'value2': 78.0,
              'recordedAt': '2026-11-26T08:00:00',
            },
          ],
        });
      }
      if (path == ApiEndpoints.vitalsBatch && req.method == 'POST') {
        return jsonRes({
          'items': [
            {
              'id': 52,
              'memberId': 11,
              'memberName': 'Grandma Rose',
              'type': 'BP',
              'value1': 118.0,
              'value2': 76.0,
              'recordedAt': '2026-11-26T12:00:00',
            },
          ],
        }, 201);
      }
      if (path == ApiEndpoints.chatMessages) {
        if (req.method == 'GET') {
          return jsonRes({
            'messages': [
              {
                'id': 61,
                'senderName': 'Neetyam Patel',
                'senderRole': 'FAMILY_ADMIN',
                'body': 'Morning dose taken',
                'createdAt': '2026-11-26T08:15:00',
                'ownMessage': true,
              },
            ],
          });
        }
        if (req.method == 'POST') {
          return jsonRes({
            'id': 62,
            'senderName': 'Neetyam Patel',
            'senderRole': 'FAMILY_ADMIN',
            'body': 'Reminder set for evening',
            'createdAt': '2026-11-26T08:16:00',
            'ownMessage': true,
          }, 201);
        }
      }
      if (path == ApiEndpoints.supportTickets) {
        if (req.method == 'GET') {
          return jsonRes({
            'items': [
              {
                'id': 71,
                'subject': 'Refill delay',
                'category': 'MEDICINES',
                'priority': 'HIGH',
                'status': 'OPEN',
                'createdAt': '2026-11-26T09:00:00',
                'messages': [
                  {'body': 'Need refill confirmation'},
                ],
              },
            ],
          });
        }
        if (req.method == 'POST') {
          return jsonRes({
            'id': 72,
            'subject': 'App sync help',
            'category': 'OTHER',
            'priority': 'MEDIUM',
            'status': 'OPEN',
            'createdAt': '2026-11-26T09:05:00',
            'messages': [
              {'body': 'Need help syncing device'},
            ],
          }, 201);
        }
      }
      if (path == ApiEndpoints.notifications && req.method == 'GET') {
        return jsonRes({
          'items': [
            {'id': 81, 'title': 'Medication Due', 'read': false},
          ],
        });
      }
      if (path == ApiEndpoints.activities && req.method == 'GET') {
        return jsonRes({
          'items': [
            {
              'type': 'MEDICINE',
              'title': 'Took Metformin',
              'subtitle': '500mg • Grandma Rose',
              'timestamp': '2026-11-26T08:05:00',
            },
          ],
        });
      }
      if (path == ApiEndpoints.logout && req.method == 'POST') {
        return jsonRes({'ok': true});
      }

      return jsonRes({'message': 'Not found: $path'}, 404);
    });

    // 1. Auth login & transparent JWT refresh on /api/v1/me
    final loggedIn = await AuthService.login(
      email: 'neetyampatel@gmail.com',
      password: 'Password123',
    );
    expect(loggedIn, isTrue);
    expect(AuthService.currentUser.id, '4');
    expect(AuthService.currentUser.role, 'FAMILY_ADMIN');

    // Note: restoreSession hits /api/v1/me -> 401 -> /api/auth/refresh -> retries /api/v1/me -> 200
    final valid = await AuthService.validateSession();
    expect(valid, isTrue);
    expect(seenRequests, contains('POST /api/auth/refresh'));

    // 2. Family members
    await FamilyService.fetchMembers();
    expect(FamilyService.currentMembers.any((m) => m.id == '11' && m.name == 'Grandma Rose'), isTrue);
    final addedMem = await FamilyService.addMember(
      const FamilyMemberModel(
        id: 'local-tmp-mem',
        name: 'Uncle Arjun',
        relation: 'Sibling',
        age: 45,
        bloodType: 'A+',
        condition: 'Healthy',
        allergies: [],
        caregiver: 'Neetyam Patel',
        status: 'Active',
        metric: 'Normal',
        color: Colors.teal,
        icon: Icons.person_rounded,
      ),
    );
    expect(addedMem, isTrue);
    expect(FamilyService.currentMembers.any((m) => m.id == '12' && m.name == 'Uncle Arjun'), isTrue);

    // 3. Medicines & dose take/undo
    await MedicineService.fetchMedicines();
    expect(MedicineService.currentMedicines.any((m) => m.id == '21' && m.name == 'Metformin'), isTrue);
    await MedicineService.toggleMedicine('21');
    final takenMed = MedicineService.currentMedicines.firstWhere((m) => m.id == '21');
    expect(takenMed.isTaken, isTrue);
    expect(takenMed.remainingStock, 29);

    final addedMed = await MedicineService.addMedicine(
      MedicineModel(
        id: 'local-tmp-med',
        name: 'Amlodipine',
        dosage: '5mg',
        time: '8:00 AM',
        slot: 'Morning',
        forWhom: 'Grandma Rose',
        instructions: 'After breakfast',
        remainingStock: 30,
        totalStock: 30,
      ),
    );
    expect(addedMed, isTrue);
    expect(MedicineService.currentMedicines.any((m) => m.id == '22'), isTrue);

    // 4. Appointments
    await AppointmentService.fetchAppointments();
    expect(AppointmentService.currentAppointments.any((a) => a.id == '31'), isTrue);
    final addedApt = await AppointmentService.addAppointment(
      AppointmentModel(
        id: 'local-tmp-apt',
        doctorName: 'Dr. Kabir Verma',
        specialty: 'Neurology',
        dateTime: 'Dec 5, 2026 • 3:00 PM',
        clinicAddress: 'Apollo Hospital',
        status: 'Upcoming',
        memberTarget: 'Grandma Rose',
      ),
    );
    expect(addedApt, isTrue);
    expect(AppointmentService.currentAppointments.any((a) => a.id == '32'), isTrue);

    // 5. Health Records
    await RecordService.fetchRecords();
    expect(RecordService.currentRecords.any((r) => r.id == '41' && r.category == 'Lab Reports'), isTrue);
    final addedRec = await RecordService.addRecord(
      const HealthRecordModel(
        id: 'local-tmp-rec',
        title: 'ECG Report',
        category: 'Lab Reports',
        date: '2026-11-26',
        fileSize: '500 KB',
        memberName: 'Grandma Rose',
        doctorNotes: 'Sinus rhythm',
      ),
    );
    expect(addedRec, isTrue);
    expect(RecordService.currentRecords.any((r) => r.id == '42'), isTrue);

    // 6. Vitals
    await VitalsService.fetchVitals();
    expect(VitalsService.allVitals.any((v) => v.bloodPressureSys == 122), isTrue);
    await VitalsService.logVital(
      memberName: 'Grandma Rose',
      bloodPressureSys: 118,
      bloodPressureDia: 76,
      bloodGlucose: 0,
      heartRate: 0,
      spo2: 0,
      weight: 0,
    );
    expect(VitalsService.allVitals.any((v) => v.id == '52' && v.bloodPressureSys == 118), isTrue);

    // 7. Family Chat
    await FamilyChatService.fetchMessages();
    expect(FamilyChatService.messagesNotifier.value.any((m) => m.id == '61'), isTrue);
    await FamilyChatService.sendMessage('Reminder set for evening');
    expect(FamilyChatService.messagesNotifier.value.any((m) => m.id == '62'), isTrue);

    // 8. Support Tickets
    await SupportTicketService.syncWithBackend();
    expect(SupportTicketService.currentTickets.any((t) => t.id == '71'), isTrue);
    final ticketSent = await SupportTicketService.submitTicket(
      userName: 'Neetyam Patel',
      userEmail: 'neetyampatel@gmail.com',
      category: 'General Support',
      priority: 'MEDIUM',
      subject: 'App sync help',
      description: 'Need help syncing device',
    );
    expect(ticketSent, isTrue);
    expect(SupportTicketService.currentTickets.any((t) => t.id == '72'), isTrue);

    // 9. Notifications & Activities
    await NotificationService.fetchServerNotifications();
    expect(NotificationService.serverNotificationsNotifier.value.first['id'], 81);
    await ActivityService.fetchActivities();
    expect(ActivityService.allActivities.any((a) => a.title == 'Took Metformin'), isTrue);

    // 10. SyncQueue replay
    await SyncQueueService.enqueue(
      table: SyncTables.familyMembers,
      action: 'upsert',
      payload: {'fullName': 'Uncle Arjun', 'relationship': 'Sibling', 'age': 45, 'bloodType': 'A+'},
    );
    expect(SyncQueueService.pendingCount, 1);
    await SyncQueueService.processQueue();
    expect(SyncQueueService.pendingCount, 0);
  });
}
