// The SDK Material import remains compatible with Flutter 3.x.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:feature_leads/feature_leads.dart';

import '../features/auth/presentation/view_models/session_state.dart';
import '../features/auth/presentation/view_models/session_cubit.dart';
import '../features/auth/presentation/views/login_view.dart';

class FieldSalesApp extends StatelessWidget {
  const FieldSalesApp({super.key, required this.controller});
  final SessionCubit controller;
  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: controller,
    child: BlocBuilder<SessionCubit, SessionState>(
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
        home: BlocBuilder<SessionCubit, SessionState>(
          builder: (context, state) {
            final repo = state.repository;
            if (repo == null) return const LoginScreen();
            return BlocProvider(
              key: ObjectKey(repo),
              create: (_) => LeadListBloc(repo)..add(const LoadLeads()),
              child: _LeadHost(repository: repo),
            );
          },
        ),
      ),
    ),
  );
}

class _LeadHost extends StatelessWidget {
  const _LeadHost({required this.repository});
  final LeadSessionRepository repository;
  @override
  Widget build(BuildContext context) =>
      BlocListener<SessionCubit, SessionState>(
        listenWhen: (previous, current) => previous.online != current.online,
        listener: (context, state) =>
            context.read<LeadListBloc>().add(const LoadLeads(keepPages: true)),
        child: BlocBuilder<SessionCubit, SessionState>(
          builder: (context, state) => LeadListScreen(
            repository: repository,
            demoOffline: state.demoOffline,
            onLogout: context.read<SessionCubit>().logout,
            onToggleOffline: context.read<SessionCubit>().toggleOffline,
          ),
        ),
      );
}
