import '../entities/lead.dart';
import '../entities/lead_draft.dart';
import '../entities/lead_page.dart';
import '../repositories/leads.dart';

class GetLeads {
  const GetLeads(this.repository);
  final LeadRepository repository;
  Future<LeadPage> call({required int page, required String query}) =>
      repository.list(page: page, query: query);
}

class SaveLead {
  const SaveLead(this.repository);
  final LeadRepository repository;
  Future<Lead> call(LeadDraft draft, {Lead? existing}) {
    draft.validate();
    return repository.save(draft, existing: existing);
  }
}

class SyncLeads {
  const SyncLeads(this.repository);
  final LeadRepository repository;
  Future<void> call() => repository.sync();
}
