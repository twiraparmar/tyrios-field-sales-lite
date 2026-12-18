import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:feature_leads/feature_leads.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/services/network_monitor.dart';
import '../../../../app/services/sync_coordinator.dart';
import 'session_state.dart';

class SessionCubit extends Cubit<SessionState> {
  SessionCubit(
    this.session,
    this.auth,
    this.createRepository,
    this.clearCache,
    this.network,
  ) : super(const SessionState()) {
    _syncCoordinator = SyncCoordinator(() => network.online);
    _sessionSub = session.changes.listen(_onSession);
    _networkSub = network.changes.listen((_) {
      if (isClosed) return;
      emit(
        SessionState(
          repository: state.repository,
          busy: state.busy,
          error: state.error,
          demoOffline: network.demoOffline,
          online: network.online,
        ),
      );
      _syncCoordinator.trigger();
    });
    final identity = session.identity;
    if (identity != null) _onSession(identity);
  }
  final Session session;
  final AuthRepository auth;
  final LeadSessionRepository Function(Identity identity, int generation)
  createRepository;
  final Future<void> Function() clearCache;
  static String? emailError(String? value) =>
      value == null || !value.contains('@') ? 'Enter your email address' : null;
  static String? passwordError(String? value) =>
      value == null || value.isEmpty ? 'Enter your password' : null;
  final NetworkMonitor network;
  late final StreamSubscription<Identity?> _sessionSub;
  late final StreamSubscription<bool> _networkSub;
  late final SyncCoordinator _syncCoordinator;
  bool _ending = false;
  Future<void> _onSession(Identity? identity) async {
    if (identity == null) {
      if (_ending) return;
      _ending = true;
      _syncCoordinator.detach();
      final old = state.repository;
      emit(const SessionState(busy: true));
      try {
        await old?.close();
        await clearCache();
        if (!isClosed) {
          emit(
            SessionState(
              demoOffline: network.demoOffline,
              online: network.online,
            ),
          );
        }
      } catch (_) {
        if (!isClosed) {
          emit(
            const SessionState(
              error: 'Could not clear local data. Restart and retry.',
              busy: true,
            ),
          );
        }
      } finally {
        _ending = false;
      }
      return;
    }
    final generation = session.generation;
    final repo = createRepository(identity, generation);
    emit(
      SessionState(
        repository: repo,
        demoOffline: network.demoOffline,
        online: network.online,
      ),
    );
    _syncCoordinator.attach(repo);
  }

  Future<void> login(String email, String password) async {
    if (state.busy) return;
    emit(const SessionState(busy: true));
    try {
      await auth.login(email, password);
    } catch (e) {
      if (!isClosed) {
        emit(
          SessionState(
            error: ApiFailure.from(e).message,
            demoOffline: network.demoOffline,
            online: network.online,
          ),
        );
      }
    }
  }

  Future<void> logout() async {
    try {
      await session.logout();
    } catch (_) {
      if (!isClosed) {
        emit(
          const SessionState(
            busy: true,
            error: 'Unable to clear secure session. Restart and retry.',
          ),
        );
      }
    }
  }

  void toggleOffline() => network.toggle();
  @override
  Future<void> close() async {
    _syncCoordinator.detach();
    await _sessionSub.cancel();
    await _networkSub.cancel();
    await state.repository?.close();
    await network.dispose();
    await session.dispose();
    await super.close();
  }
}
