class ApiEndpoints {
  // Auth
  static const String login = '/api/auth/login';
  static const String register = '/api/auth/register';
  static const String health = '/api/health';

  // Family Members & Invites
  static const String familyMembers = '/api/family-members';
  static const String addFamilyMember = '/api/family-members/add';
  static const String familyInvite = '/api/family/invite';
  static const String familyJoin = '/api/family/join';

  // Medicines
  static const String medicines = '/api/medicines';
  static const String addMedicine = '/api/medicines/add';
  static const String scanMedicine = '/api/medicines/scan';
  static String toggleMedicine(String id) =>
      '/api/medicines/$id/toggle-status-api';

  // Appointments
  static const String appointments = '/api/appointments';
  static const String addAppointment = '/api/appointments/add';

  // Records
  static const String records = '/api/records';
  static const String addRecord = '/api/records/add';

  // Support Desk & Emergency Integration
  static const String supportTickets = '/api/support/tickets';
  static const String emergencySos = '/api/emergency/sos';
  static const String activeSessions = '/api/admin/active-sessions';
  static const String vitals = '/api/vitals';
}
