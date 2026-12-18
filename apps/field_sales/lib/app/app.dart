// The SDK Material import remains compatible with Flutter 3.x.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:feature_leads/feature_leads.dart';

import '../features/auth/presentation/view_models/session_state.dart';
import '../features/auth/presentation/view_models/session_view_model.dart';
import '../features/auth/presentation/views/login_view.dart';

class FieldSalesApp extends StatelessWidget {
  const FieldSalesApp({super.key, required this.controller});
  final SessionViewModel controller;
  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: controller,
    child: BlocBuilder<SessionViewModel, SessionState>(
      builder: (context, appState) => MaterialApp(
        key: ObjectKey(appState.repository),
        debugShowCheckedModeBanner: false,
        title: 'TYRIOS Field Sales',
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF12665C)),
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
          ),
          appBarTheme: const AppBarTheme(centerTitle: false),
        ),
        home: BlocBuilder<SessionViewModel, SessionState>(
          builder: (context, state) {
            final repo = state.repository;
            if (repo == null) return const LoginScreen();
            return BlocProvider(
              key: ObjectKey(repo),
              create: (_) => LeadListViewModel(repo)..add(const LoadLeads()),
              child: _LeadHost(repository: repo),
            );
          },
        ),
      ),
    ),
  );
}

class _LeadHost extends StatefulWidget {
  const _LeadHost({required this.repository});
  final LeadSessionRepository repository;
  @override
  State<_LeadHost> createState() => _LeadHostState();
}

class _LeadHostState extends State<_LeadHost> {
  bool? _offline;
  @override
  Widget build(BuildContext context) {
    final app = context.watch<SessionViewModel>();
    final online = widget.repository.online;
    if (_offline != !online) {
      _offline = !online;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<LeadListViewModel>().add(const LoadLeads());
      });
    }
    return LeadListScreen(
      repository: widget.repository,
      demoOffline: app.state.demoOffline,
      onLogout: app.logout,
      onToggleOffline: app.toggleOffline,
    );
  }
}
