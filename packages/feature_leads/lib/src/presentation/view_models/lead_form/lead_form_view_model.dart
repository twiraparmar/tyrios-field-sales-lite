import 'package:core_network/core_network.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/domain.dart';
import 'lead_form_state.dart';

class LeadFormViewModel extends Cubit<LeadFormState> {
  LeadFormViewModel(this.repository, this.existing)
    : super(const LeadFormState());
  final LeadRepository repository;
  final Lead? existing;
  late final SaveLead _saveLead = SaveLead(repository);
  bool get isManager => LeadPolicy(repository.identity).isManager;
  List<LeadStatus> get statuses =>
      LeadPolicy(repository.identity).availableStatuses(existing?.status);
  String get initialOwner =>
      LeadPolicy(repository.identity).assigneeFor(existing, "rep1");
  bool get online => repository.online;
  Future<void> save(LeadDraft draft) async {
    if (state.saving) return;
    emit(const LeadFormState(saving: true));
    try {
      await _saveLead(draft, existing: existing);
      if (!isClosed) emit(const LeadFormState(saved: true));
    } catch (e) {
      if (!isClosed) emit(LeadFormState(error: ApiFailure.from(e).message));
    }
  }
}
