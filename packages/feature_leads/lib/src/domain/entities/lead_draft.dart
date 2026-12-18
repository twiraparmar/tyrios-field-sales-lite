import 'package:core_network/core_network.dart';

import 'lead.dart';

class LeadDraft {
  const LeadDraft({
    required this.name,
    required this.company,
    required this.phone,
    required this.status,
    required this.assignedTo,
  });
  final String name, company, phone, assignedTo;
  final LeadStatus status;
  static String? nameError(String? value) =>
      value == null || value.trim().isEmpty ? 'Enter a name' : null;
  static String? companyError(String? value) =>
      value == null || value.trim().isEmpty ? 'Enter a company' : null;
  static String? phoneError(String? value) =>
      !RegExp(r'^[6-9]\d{9}$').hasMatch(value?.trim() ?? '')
      ? 'Enter a valid 10-digit Indian mobile number'
      : null;
  void validate() {
    if (nameError(name) != null ||
        companyError(company) != null ||
        phoneError(phone) != null) {
      throw const ApiFailure(
        FailureKind.invalid,
        'Please check the lead details.',
      );
    }
  }
}
