// Role checks in the app are for user experience only; real enforcement must be done by the backend.

import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';

enum AppAction {
  manageMembers,
  manageRoles,
  viewMember,
  editMedicine,
  markDose,
  viewRecords,
  uploadRecord,
  deleteRecord,
  logVitals,
  editAppointments,
  receiveAlerts,
  changeBackend,
  exportData,
}

class PermissionService {
  /// Evaluates whether the currently authenticated user can perform the specified action,
  /// optionally scoped to a particular family member ID.
  static bool can(AppAction a, {String? memberId}) {
    return canUser(AuthService.currentUser, a, memberId: memberId);
  }

  /// Explicit check for a given user model
  static bool canUser(UserModel user, AppAction a, {String? memberId}) {
    switch (user.role) {
      case 'FAMILY_ADMIN':
        // Family admin has complete management capabilities across all actions and members
        return true;

      case 'CAREGIVER':
        // Caregivers cannot manage members, assign roles, delete medical records, or modify backend settings
        if (a == AppAction.manageMembers ||
            a == AppAction.manageRoles ||
            a == AppAction.deleteRecord ||
            a == AppAction.changeBackend) {
          return false;
        }

        // For member-scoped actions, only allow if the member is assigned to this caregiver
        if (memberId != null && memberId.isNotEmpty && memberId != 'All' && memberId != 'All Family') {
          return user.assignedMemberIds.contains(memberId);
        }

        // Permitted general actions for caregivers within their assignments
        return a == AppAction.viewMember ||
            a == AppAction.editMedicine ||
            a == AppAction.markDose ||
            a == AppAction.viewRecords ||
            a == AppAction.uploadRecord ||
            a == AppAction.logVitals ||
            a == AppAction.editAppointments ||
            a == AppAction.receiveAlerts ||
            a == AppAction.exportData;

      case 'FAMILY_MEMBER':
        // Family members cannot administer circles, roles, backend, or delete records
        if (a == AppAction.manageMembers ||
            a == AppAction.manageRoles ||
            a == AppAction.deleteRecord ||
            a == AppAction.changeBackend) {
          return false;
        }

        // Full access to their own profile
        final ownId = user.linkedMemberId;
        final isOwnProfile = (memberId == null || ownId == null || memberId == ownId);

        if (isOwnProfile) {
          return a == AppAction.viewMember ||
              a == AppAction.editMedicine ||
              a == AppAction.markDose ||
              a == AppAction.viewRecords ||
              a == AppAction.uploadRecord ||
              a == AppAction.logVitals ||
              a == AppAction.editAppointments ||
              a == AppAction.receiveAlerts ||
              a == AppAction.exportData;
        }

        // For other members, family members can only view summary, never edit medicines, open records, or log vitals
        if (a == AppAction.viewMember) {
          return true; // Can view summary
        }

        return false;

      default:
        // Default safe fallback: admin access for legacy/guest admin, otherwise restrict
        return user.role == 'FAMILY_ADMIN';
    }
  }

  /// Human-readable explanation why an action was blocked
  static String restrictionReason(AppAction a) {
    switch (a) {
      case AppAction.manageMembers:
      case AppAction.manageRoles:
        return 'Only the family admin can do this';
      case AppAction.deleteRecord:
        return 'Only the family admin can delete records';
      case AppAction.changeBackend:
        return 'Only the family admin can configure backend settings';
      case AppAction.editMedicine:
      case AppAction.uploadRecord:
      case AppAction.logVitals:
        return 'You do not have permission to modify this profile';
      default:
        return 'Only the family admin can do this';
    }
  }
}
