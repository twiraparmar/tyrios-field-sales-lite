// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/domain.dart';
import '../view_models/lead_form/lead_form_state.dart';
import '../view_models/lead_form/lead_form_view_model.dart';

class LeadForm extends StatefulWidget {
  const LeadForm({super.key, required this.repository, this.existing});
  final LeadRepository repository;
  final Lead? existing;
  @override
  State<LeadForm> createState() => _LeadFormState();
}

class _LeadFormState extends State<LeadForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _company = TextEditingController(text: widget.existing?.company);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late LeadStatus _status = widget.existing?.status ?? LeadStatus.newLead;
  String? _owner;
  @override
  void dispose() {
    _name.dispose();
    _company.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => LeadFormViewModel(widget.repository, widget.existing),
    child: BlocConsumer<LeadFormViewModel, LeadFormState>(
      listener: (context, state) {
        if (state.saved) Navigator.pop(context, true);
        if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error!)));
        }
      },
      builder: (context, state) => Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null ? 'New lead' : 'Edit lead'),
        ),
        body: SafeArea(
          child: Form(
            key: _key,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (!context.read<LeadFormViewModel>().online)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Offline · Changes will sync when connected.',
                      ),
                    ),
                  ),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: LeadDraft.nameError,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _company,
                  decoration: const InputDecoration(labelText: 'Company'),
                  validator: LeadDraft.companyError,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(
                    labelText: 'Indian mobile number',
                    prefixText: '+91 ',
                  ),
                  keyboardType: TextInputType.phone,
                  validator: LeadDraft.phoneError,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<LeadStatus>(
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: context
                      .read<LeadFormViewModel>()
                      .statuses
                      .map(
                        (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                      )
                      .toList(),
                  onChanged: state.saving
                      ? null
                      : (value) => setState(() => _status = value!),
                ),
                if (context.read<LeadFormViewModel>().isManager &&
                    widget.existing == null) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue:
                        _owner ??
                        context.read<LeadFormViewModel>().initialOwner,
                    decoration: const InputDecoration(labelText: 'Assigned to'),
                    items: const [
                      DropdownMenuItem(
                        value: 'rep1',
                        child: Text('Sales rep 1'),
                      ),
                      DropdownMenuItem(
                        value: 'rep2',
                        child: Text('Sales rep 2'),
                      ),
                    ],
                    onChanged: state.saving
                        ? null
                        : (value) => setState(() => _owner = value!),
                  ),
                ],
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: state.saving
                      ? null
                      : () {
                          if (_key.currentState!.validate()) {
                            context.read<LeadFormViewModel>().save(
                              LeadDraft(
                                name: _name.text,
                                company: _company.text,
                                phone: _phone.text,
                                status: _status,
                                assignedTo:
                                    _owner ??
                                    context
                                        .read<LeadFormViewModel>()
                                        .initialOwner,
                              ),
                            );
                          }
                        },
                  icon: state.saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: const Text('Save lead'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
