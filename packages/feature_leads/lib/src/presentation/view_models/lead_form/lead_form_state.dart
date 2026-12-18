class LeadFormState {
  const LeadFormState({this.saving = false, this.saved = false, this.error});
  final bool saving, saved;
  final String? error;
}
