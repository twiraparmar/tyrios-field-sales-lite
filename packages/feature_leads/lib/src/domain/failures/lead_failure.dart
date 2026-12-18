sealed class LeadFailure implements Exception {
  const LeadFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class LeadValidationFailure extends LeadFailure {
  const LeadValidationFailure(super.message);
}

final class LeadPermissionFailure extends LeadFailure {
  const LeadPermissionFailure(super.message);
}

final class LeadUnavailableFailure extends LeadFailure {
  const LeadUnavailableFailure(super.message);
}

final class LeadSessionFailure extends LeadFailure {
  const LeadSessionFailure(super.message);
}

final class LeadUnexpectedFailure extends LeadFailure {
  const LeadUnexpectedFailure(super.message);
}
