import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/domain.dart';
import 'lead_form_view.dart';
import '../view_models/lead_list/lead_list_bloc.dart';
import '../view_models/lead_list/lead_list_event.dart';
import '../view_models/lead_list/lead_list_state.dart';

class LeadListScreen extends StatefulWidget {
  const LeadListScreen({
    super.key,
    required this.repository,
    required this.onLogout,
    required this.onToggleOffline,
    required this.demoOffline,
  });
  final LeadRepository repository;
  final VoidCallback onLogout, onToggleOffline;
  final bool demoOffline;
  @override
  State<LeadListScreen> createState() => _LeadListScreenState();
}

class _LeadListScreenState extends State<LeadListScreen> {
  Timer? _debounce;
  final _search = TextEditingController();
  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(BuildContext context, [Lead? lead]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LeadForm(repository: widget.repository, existing: lead),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Lead saved locally.')));
    }
  }

  Future<void> _refresh(BuildContext context) async {
    final bloc = context.read<LeadListBloc>();
    final done = bloc.stream.firstWhere((s) => !s.loading);
    bloc.add(const LoadLeads());
    await done;
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<LeadListBloc, LeadListState>(
    listener: (context, state) {
      if (!state.loading && state.notice != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.notice!)));
      }
    },
    builder: (context, state) => Scaffold(
      appBar: AppBar(
        title: const Text('Field Sales'),
        actions: [
          IconButton(
            tooltip: widget.demoOffline ? 'Reconnect demo' : 'Simulate offline',
            onPressed: widget.onToggleOffline,
            icon: Icon(widget.demoOffline ? Icons.wifi_off : Icons.wifi),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () async {
              if (widget.repository.pending == 0 &&
                  widget.repository.failedIds.isEmpty) {
                widget.onLogout();
                return;
              }
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text("Discard local changes?"),
                  content: const Text(
                    "Unsynced or rejected edits will be removed when you sign out.",
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text("Cancel"),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text("Sign out"),
                    ),
                  ],
                ),
              );
              if (confirmed == true && context.mounted) widget.onLogout();
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: const Text('New lead'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Leads',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${widget.repository.identity.isManager ? 'Sales manager · All leads' : 'Sales rep · My leads'}  •  ${state.pending} pending sync',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _search,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search by name',
                    ),
                    onChanged: (value) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 350), () {
                        if (mounted) {
                          context.read<LeadListBloc>().add(
                            LoadLeads(query: value.trim()),
                          );
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
            if (state.offline || state.fromCache)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                padding: const EdgeInsets.all(12),
                color: Theme.of(context).colorScheme.tertiaryContainer,
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.offline
                            ? 'Offline · Showing saved leads'
                            : 'Server unavailable · Showing saved leads',
                      ),
                    ),
                  ],
                ),
              ),
            if (state.loading && state.items.isNotEmpty)
              const LinearProgressIndicator(),
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        state.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          context.read<LeadListBloc>().add(const LoadLeads()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: state.loading && state.items.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: () => _refresh(context),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (notification is ScrollEndNotification &&
                              notification.metrics.extentAfter < 200 &&
                              state.hasMore &&
                              !state.loading &&
                              state.error == null &&
                              state.items.isNotEmpty) {
                            context.read<LeadListBloc>().add(
                              const LoadLeads(more: true),
                            );
                          }
                          return false;
                        },
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          itemCount: state.items.isEmpty
                              ? 1
                              : state.items.length + (state.hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (state.items.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 72),
                                child: Center(
                                  child: Text(
                                    state.error == null
                                        ? 'No leads found'
                                        : 'Unable to load leads',
                                  ),
                                ),
                              );
                            }
                            if (index == state.items.length) {
                              return Center(
                                child: TextButton(
                                  onPressed: state.loading
                                      ? null
                                      : () => context.read<LeadListBloc>().add(
                                          const LoadLeads(more: true),
                                        ),
                                  child: const Text('Load more'),
                                ),
                              );
                            }
                            final lead = state.items[index];
                            return Card(
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                leading: CircleAvatar(
                                  child: Text(
                                    lead.name.isEmpty
                                        ? '?'
                                        : lead.name[0].toUpperCase(),
                                  ),
                                ),
                                title: Text(
                                  lead.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${lead.company}\n+91 ${lead.phone}${state.failedIds.contains(lead.id)
                                      ? '\nSync failed · Edit to retry'
                                      : state.pendingIds.contains(lead.id)
                                      ? '\nPending sync'
                                      : ''}',
                                ),
                                isThreeLine: true,
                                trailing: Chip(
                                  label: Text(lead.status.label),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onTap: () => _open(context, lead),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}
