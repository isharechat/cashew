import 'dart:async';

import 'package:drift/drift.dart' hide Column;
import 'package:material_ui/material_ui.dart';

import '../../core/storage/storage.dart';
import '../../core/sync/sync.dart';
import '../auth/cashew_app_controller.dart';

/// Foreground scheduling only. SyncEngine remains the sole push/pull path.
class AutomaticSync extends StatefulWidget {
  const AutomaticSync({
    super.key,
    required this.controller,
    required this.child,
  });
  final CashewAppController controller;
  final Widget child;

  @override
  State<AutomaticSync> createState() => _AutomaticSyncState();
}

class _AutomaticSyncState extends State<AutomaticSync> {
  late final AppLifecycleListener _lifecycle;
  Timer? _refresh;
  Timer? _debounce;
  StreamSubscription<List<OutboxMutation>>? _changes;
  (String, String)? _session;
  bool _foreground = false;
  bool _dirty = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    widget.controller.addListener(_update);
    _onLifecycle(
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
    );
  }

  @override
  void didUpdateWidget(AutomaticSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_update);
    _stop();
    widget.controller.addListener(_update);
    _update();
  }

  void _onLifecycle(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _update();
  }

  void _stop() {
    _generation++;
    _refresh?.cancel();
    _debounce?.cancel();
    _changes?.cancel();
    _changes = null;
    _session = null;
    _dirty = false;
  }

  void _update() {
    final ctrl = widget.controller;
    final session = ctrl.activeSession;
    if (!_foreground ||
        session == null ||
        !ctrl.isAuthenticated ||
        ctrl.isInitializing ||
        ctrl.isLoggingOut) {
      if (_session != null) _stop();
      return;
    }
    final key = (session.instanceId, session.userId);
    if (_session == key) {
      if (_dirty && !ctrl.isSyncing) _schedule();
      return;
    }
    _stop();
    _session = key;
    final generation = _generation;
    final db = ctrl.database;
    Map<String, String>? previous;
    _changes =
        (db.select(db.outboxMutations)..where(
              (m) =>
                  m.instanceId.equals(session.instanceId) &
                  m.userId.equals(session.userId) &
                  m.status.isIn(const ['pending', 'in_flight']),
            ))
            .watch()
            .listen((rows) {
              if (generation != _generation) return;
              // Ignore receipts and retry status changes. Coalesced edits keep the ID but change the payload.
              final before = previous;
              previous = {
                for (final row in rows) row.mutationId: row.payloadHash,
              };
              if (before != null &&
                  rows.any(
                    (m) =>
                        m.status == 'pending' &&
                        before[m.mutationId] != m.payloadHash,
                  )) {
                _dirty = true;
                _schedule();
              }
            });
    _refresh = Timer.periodic(const Duration(minutes: 1), (_) => _run());
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _run);
  }

  void _run() {
    final ctrl = widget.controller;
    if (_session == null ||
        ctrl.isSyncing ||
        ctrl.isLoggingOut ||
        ctrl.lastSyncResult?.phase == SyncPhase.authRequired) {
      return;
    }
    _dirty = false;
    _debounce?.cancel();
    unawaited(ctrl.syncNow());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    _lifecycle.dispose();
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
