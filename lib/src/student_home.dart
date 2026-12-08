import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'accounts/account_service.dart';
import 'accounts/account_widgets.dart';
import 'accounts/profile_page.dart';
import 'draft_editor.dart';
import 'drafts.dart';
import 'app_colors.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({
    super.key,
    required this.service,
    required this.profile,
    required this.onSignOut,
  });

  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell>
    with WidgetsBindingObserver {
  late AccountProfile _profile = widget.profile;
  late DraftStore _draftStore;
  late Future<List<Map<String, dynamic>>> _reports;
  late Future<List<Draft>> _drafts;
  int _selectedIndex = 0;
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _syncingReports = false;

  @override
  void initState() {
    super.initState();
    _draftStore = DraftStore(ownerId: widget.profile.id);
    _reports = _loadReports();
    _drafts = _draftStore.list();
    WidgetsBinding.instance.addObserver(this);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      results,
    ) {
      if (results.any((result) => result != ConnectivityResult.none)) {
        unawaited(_syncPendingReports());
      }
    });
    unawaited(_syncPendingReports());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncPendingReports());
    }
  }

  @override
  void didUpdateWidget(covariant StudentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) {
      _draftStore = DraftStore(ownerId: widget.profile.id);
      _drafts = _draftStore.list();
      _reports = _loadReports();
    }
    _profile = widget.profile;
  }

  Future<List<Map<String, dynamic>>> _loadReports() async {
    final store = _draftStore;
    try {
      final rows = await widget.service.client
          .from('facility_reports')
          .select(
            'id, client_request_id, report_code, description, photo_path, status, created_at, facility_locations(name), facility_rooms(name), facility_categories(name)',
          )
          .eq('reporter_id', _profile.id)
          .order('created_at', ascending: false);
      final reports = List<Map<String, dynamic>>.from(rows);
      try {
        await store.cacheJson('submitted_reports', reports);
      } catch (_) {
        // A live Supabase response remains usable if local storage is unavailable.
      }
      return _mergePendingReports(reports, store);
    } catch (_) {
      try {
        final cached = await store.readCachedJson('submitted_reports');
        final reports = cached is List
            ? cached
                  .whereType<Map>()
                  .map((row) => Map<String, dynamic>.from(row))
                  .toList()
            : <Map<String, dynamic>>[];
        return _mergePendingReports(reports, store);
      } catch (_) {
        return <Map<String, dynamic>>[];
      }
    }
  }

  Future<List<Map<String, dynamic>>> _mergePendingReports(
    List<Map<String, dynamic>> reports,
    DraftStore store,
  ) async {
    try {
      final pending = await store.queuedReports();
      final pendingIds = pending.map((report) => report.requestId).toSet();
      final merged = [
        ...pending.map((report) => report.toReportMap()),
        ...reports.where(
          (report) => !pendingIds.contains(report['client_request_id']),
        ),
      ];
      merged.sort((a, b) {
        final aDate = DateTime.tryParse(a['created_at'] as String? ?? '');
        final bDate = DateTime.tryParse(b['created_at'] as String? ?? '');
        return (bDate ?? DateTime(0)).compareTo(aDate ?? DateTime(0));
      });
      return merged;
    } catch (_) {
      return reports;
    }
  }

  Future<void> _syncPendingReports() async {
    if (_syncingReports) return;
    _syncingReports = true;
    var syncedAny = false;
    try {
      final connectivity = await _connectivity.checkConnectivity();
      if (!connectivity.any((result) => result != ConnectivityResult.none)) {
        return;
      }
      final pending = await _draftStore.queuedReports();
      for (final report in pending) {
        try {
          await widget.service.client.from('facility_reports').insert({
            'client_request_id': report.requestId,
            'location_id': report.locationId,
            'room_id': report.roomId,
            'category_id': report.categoryId,
            'description': report.description,
            'photo_path': null,
          });
          await _draftStore.removeQueuedReport(report.requestId);
          syncedAny = true;
        } on PostgrestException catch (error) {
          if (error.code == '23505') {
            await _draftStore.removeQueuedReport(report.requestId);
            syncedAny = true;
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }
      if (mounted && syncedAny) {
        setState(() => _reports = _loadReports());
      }
    } catch (_) {
      // Keep queued reports locally and retry on the next connectivity/resume event.
    } finally {
      _syncingReports = false;
    }
  }

  Future<List<Map<String, dynamic>>> _loadNotifications() async {
    final rows = await widget.service.client
        .from('notifications')
        .select('id, title, body, created_at, read_at')
        .eq('user_id', _profile.id)
        .order('created_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _reloadReports() {
    setState(() {
      _reports = _loadReports();
    });
    unawaited(_syncPendingReports());
  }

  void _reloadDrafts() {
    setState(() {
      _drafts = _draftStore.list();
    });
  }

  Future<void> _openDraftEditor([Draft? draft]) async {
    final result = await Navigator.of(context).push<DraftEditorResult>(
      MaterialPageRoute(
        builder: (editorContext) => DraftEditor(
          store: _draftStore,
          service: widget.service,
          draft: draft,
          bottomNavigationBar: _StudentNavigationBar(
            selectedIndex: draft == null ? 2 : 3,
            onSelected: (index) {
              Navigator.of(editorContext).pop();
              if (index == 2) {
                Future<void>.delayed(Duration.zero, () {
                  if (mounted) _openDraftEditor();
                });
              } else {
                _selectDestination(index);
              }
            },
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      setState(() {
        final wasSubmitted =
            result == DraftEditorResult.submitted ||
            result == DraftEditorResult.submittedOffline;
        _selectedIndex = wasSubmitted ? 1 : 3;
        _drafts = _draftStore.list();
        if (wasSubmitted) _reports = _loadReports();
      });
      if (result == DraftEditorResult.submittedOffline) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saved on this device. It will sync when online.'),
          ),
        );
        unawaited(_syncPendingReports());
      }
    }
  }

  Future<void> _deleteDraft(Draft draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this draft?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || draft.id == null) return;
    try {
      await _draftStore.delete(draft.id!);
      _reloadDrafts();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete the draft. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _showNotifications() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _NotificationsPage(
          service: widget.service,
          userId: _profile.id,
          notifications: _loadNotifications,
        ),
      ),
    );
  }

  Future<void> _editProfile() async {
    final updated = await Navigator.of(context).push<AccountProfile>(
      MaterialPageRoute(
        builder: (_) =>
            EditProfilePage(service: widget.service, profile: _profile),
      ),
    );
    if (!mounted) return;
    if (updated != null) {
      setState(() => _profile = updated);
      return;
    }
    try {
      final profile = await widget.service.currentProfile();
      if (mounted && profile != null) setState(() => _profile = profile);
    } catch (_) {
      // The profile page itself reports editing errors.
    }
  }

  Future<void> _selectDestination(int index) async {
    if (index == 2) {
      await _openDraftEditor();
      return;
    }
    setState(() => _selectedIndex = index);
    if (index == 1) _reloadReports();
    if (index == 3) _reloadDrafts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      body: SafeArea(child: _body()),
      bottomNavigationBar: _StudentNavigationBar(
        selectedIndex: _selectedIndex,
        onSelected: _selectDestination,
      ),
    );
  }

  Widget _body() => switch (_selectedIndex) {
    0 => _home(),
    1 => _history(),
    3 => _draftList(),
    4 => _profileTab(),
    _ => _home(),
  };

  Widget _home() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _reports,
    builder: (context, snapshot) {
      final reports = snapshot.data ?? const <Map<String, dynamic>>[];
      final total = reports.length;
      final inProgress = reports
          .where((r) => r['status'] == 'in_progress')
          .length;
      final complete = reports.where((r) => r['status'] == 'completed').length;

      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
        children: [
          _HomeHeader(onNotifications: _showNotifications),
          const SizedBox(height: 18),
          Text(
            'Hello, ${_profile.name}! ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: XiuTaColors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            "Let's keep our campus better together!",
            style: TextStyle(color: XiuTaColors.secondaryInk, fontSize: 14),
          ),
          const SizedBox(height: 18),
          const _WelcomeCard(),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'My Reports',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: XiuTaColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _selectDestination(1),
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  label: 'Total Reports',
                  value: total,
                  icon: Icons.assignment_outlined,
                  color: XiuTaColors.primaryStrong,
                  background: XiuTaColors.pinkCard,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryCard(
                  label: 'In Progress',
                  value: inProgress,
                  icon: Icons.build_outlined,
                  color: XiuTaColors.inProgress,
                  background: const Color(0xFFEAF3FC),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryCard(
                  label: 'Complete',
                  value: complete,
                  icon: Icons.verified_outlined,
                  color: XiuTaColors.completed,
                  background: const Color(0xFFECF8F0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (snapshot.connectionState == ConnectionState.waiting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            _NoReports(onAdd: _openDraftEditor)
          else if (reports.isEmpty)
            _NoReports(onAdd: _openDraftEditor)
          else
            for (final report in reports.take(2))
              _ReportTile(
                report: report,
                onTap: () => _showReportDetails(report),
              ),
        ],
      );
    },
  );

  Widget _history() => _ReportsPage(
    reports: _reports,
    onRetry: _reloadReports,
    onOpen: _showReportDetails,
  );

  Widget _draftList() => _DraftsPage(
    drafts: _drafts,
    onRefresh: _reloadDrafts,
    onAdd: _openDraftEditor,
    onEdit: _openDraftEditor,
    onDelete: _deleteDraft,
  );

  Widget _profileTab() => _ProfileTab(
    service: widget.service,
    profile: _profile,
    onEditProfile: _editProfile,
    onChangePassword: () => openChangePassword(context, widget.service),
    onSignOut: widget.onSignOut,
  );

  Future<void> _showReportDetails(Map<String, dynamic> report) async {
    if (report['is_offline_pending'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This report is waiting to sync.')),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (detailsContext) => _ReportDetailsPage(
          service: widget.service,
          report: report,
          bottomNavigationBar: _StudentNavigationBar(
            selectedIndex: 1,
            onSelected: (index) {
              Navigator.of(detailsContext).pop();
              if (index == 2) {
                Future<void>.delayed(Duration.zero, () {
                  if (mounted) _openDraftEditor();
                });
              } else {
                _selectDestination(index);
              }
            },
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    super.dispose();
  }
}

class _ReportDetailsPage extends StatefulWidget {
  const _ReportDetailsPage({
    required this.service,
    required this.report,
    this.bottomNavigationBar,
  });
  final AccountService service;
  final Map<String, dynamic> report;
  final Widget? bottomNavigationBar;

  @override
  State<_ReportDetailsPage> createState() => _ReportDetailsPageState();
}

class _ReportDetailsPageState extends State<_ReportDetailsPage> {
  late final Future<List<Map<String, dynamic>>> _history = _loadHistory();
  late final Future<String?> _photoUrl = _loadPhoto();

  Future<List<Map<String, dynamic>>> _loadHistory() async {
    final rows = await widget.service.client
        .from('report_status_history')
        .select('old_status,new_status,remark,created_at')
        .eq('report_id', widget.report['id'] as String)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<String?> _loadPhoto() async {
    final path = widget.report['photo_path'] as String?;
    if (path == null || path.isEmpty) return null;
    try {
      return await widget.service.client.storage
          .from('report-photos')
          .createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final location =
        (report['facility_locations'] as Map?)?['name'] as String? ?? '';
    final room = (report['facility_rooms'] as Map?)?['name'] as String? ?? '';
    final category =
        (report['facility_categories'] as Map?)?['name'] as String? ??
        'Facility issue';
    final created = DateTime.tryParse(
      report['created_at'] as String? ?? '',
    )?.toLocal();
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      bottomNavigationBar: widget.bottomNavigationBar,
      appBar: AppBar(
        backgroundColor: XiuTaColors.background,
        centerTitle: true,
        title: const XiuTaPageLogo(),
        actions: [const SizedBox(width: 48)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          const Text(
            'Report Details',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: XiuTaColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'View the full details and progress of your report.',
            style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk),
          ),
          const SizedBox(height: 12),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FutureBuilder<String?>(
                      future: _photoUrl,
                      builder: (_, snap) => Container(
                        width: 66,
                        height: 66,
                        decoration: BoxDecoration(
                          color: XiuTaColors.pinkPale,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: snap.data == null
                            ? const Icon(
                                Icons.home_repair_service_outlined,
                                color: XiuTaColors.primary,
                              )
                            : Image.network(snap.data!, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  report['report_code'] as String? ?? 'Report',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              _StatusPill(
                                status: report['status'] as String? ?? '',
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            category,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: XiuTaColors.ink,
                            ),
                          ),
                          Text(
                            [
                              location,
                              room,
                            ].where((value) => value.isNotEmpty).join(' · '),
                            style: const TextStyle(
                              fontSize: 11,
                              color: XiuTaColors.secondaryInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Description',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  report['description'] as String? ?? '',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Report Information',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                _infoLine('Report ID', report['report_code'] as String? ?? '—'),
                _infoLine(
                  'Submitted',
                  created == null
                      ? '—'
                      : MaterialLocalizations.of(
                          context,
                        ).formatFullDate(created),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Report Progress',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _history,
                  builder: (context, snapshot) {
                    final events =
                        snapshot.data ?? const <Map<String, dynamic>>[];
                    final steps = <Map<String, dynamic>>[
                      {
                        'new_status': 'pending',
                        'created_at': report['created_at'],
                        'remark':
                            'Your report was submitted and is pending review.',
                      },
                      ...events,
                    ];
                    return Column(
                      children: [
                        for (var index = 0; index < steps.length; index++)
                          _progressLine(
                            context,
                            steps[index],
                            index == steps.length - 1,
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailCard({required Widget child}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: child,
  );

  Widget _infoLine(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: XiuTaColors.secondaryInk,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: XiuTaColors.ink,
          ),
        ),
      ],
    ),
  );

  Widget _progressLine(
    BuildContext context,
    Map<String, dynamic> item,
    bool last,
  ) {
    final status = item['new_status'] as String? ?? 'pending';
    final at = DateTime.tryParse(
      item['created_at'] as String? ?? '',
    )?.toLocal();
    final color = status == 'completed'
        ? XiuTaColors.completed
        : status == 'rejected'
        ? XiuTaColors.rejected
        : status == 'in_progress'
        ? XiuTaColors.inProgress
        : XiuTaColors.pending;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Column(
            children: [
              Icon(Icons.check_circle, size: 16, color: color),
              if (!last)
                Container(width: 2, height: 30, color: XiuTaColors.border),
            ],
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _statusLabel(status),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                if (at != null)
                  Text(
                    MaterialLocalizations.of(context).formatShortDate(at),
                    style: const TextStyle(
                      fontSize: 10,
                      color: XiuTaColors.secondaryInk,
                    ),
                  ),
                if ((item['remark'] as String? ?? '').isNotEmpty)
                  Text(
                    item['remark'] as String,
                    style: const TextStyle(
                      fontSize: 10,
                      color: XiuTaColors.secondaryInk,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onNotifications});
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const Center(child: XiuTaPageLogo()),
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: 'Notifications',
            onPressed: onNotifications,
            icon: const Icon(Icons.notifications_rounded),
            color: XiuTaColors.pinkBright,
            iconSize: 25,
          ),
        ),
      ],
    ),
  );
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
    decoration: BoxDecoration(
      color: XiuTaColors.pinkCard,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fix It? Xiu Ta!',
          style: TextStyle(
            color: XiuTaColors.ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        SizedBox(height: 2),
        Text(
          'XiuTa!',
          style: TextStyle(
            color: XiuTaColors.primary,
            fontSize: 27,
            height: 1.05,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
          ),
        ),
        SizedBox(height: 5),
        Text(
          'A smarter campus,\nfor a better tomorrow.',
          style: TextStyle(
            color: XiuTaColors.secondaryInk,
            fontSize: 12,
            height: 1.3,
          ),
        ),
      ],
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
  });
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 65),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 9.5),
              ),
              const SizedBox(height: 2),
              Text(
                '$value',
                style: TextStyle(
                  color: color,
                  fontSize: 18,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report, required this.onTap});
  final Map<String, dynamic> report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final code = report['report_code'] as String? ?? 'Report';
    final description = (report['description'] as String? ?? '').trim();
    final status = report['status'] as String? ?? '';
    final date = DateTime.tryParse(report['created_at'] as String? ?? '');
    final location = report['facility_locations'] is Map
        ? (report['facility_locations']['name'] as String? ?? '')
        : '';
    final room = report['facility_rooms'] is Map
        ? (report['facility_rooms']['name'] as String? ?? '')
        : '';
    final category = report['facility_categories'] is Map
        ? (report['facility_categories']['name'] as String? ?? '')
        : '';
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: XiuTaColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: XiuTaColors.pinkPale,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.home_repair_service_outlined,
                  color: XiuTaColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _StatusPill(
                          status: report['is_offline_pending'] == true
                              ? 'offline'
                              : status,
                        ),
                        const Spacer(),
                        if (date != null)
                          Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatShortDate(date),
                            style: const TextStyle(
                              fontSize: 10,
                              color: XiuTaColors.secondaryInk,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      category.isNotEmpty
                          ? category
                          : (description.isEmpty ? code : description),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: XiuTaColors.ink,
                      ),
                    ),
                    Text(
                      [location, room]
                              .where((value) => value.isNotEmpty)
                              .join(' · ')
                              .isNotEmpty
                          ? [
                              location,
                              room,
                            ].where((value) => value.isNotEmpty).join(' · ')
                          : code,
                      style: const TextStyle(
                        fontSize: 11,
                        color: XiuTaColors.secondaryInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'completed' => XiuTaColors.completed,
      'in_progress' => XiuTaColors.inProgress,
      'rejected' => XiuTaColors.rejected,
      'offline' => XiuTaColors.primaryStrong,
      _ => XiuTaColors.pending,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'in_progress' => 'In Progress',
  'completed' => 'Complete',
  'rejected' => 'Rejected',
  'pending' => 'Pending',
  'offline' => 'Saved offline',
  _ => status.replaceAll('_', ' '),
};

class _NoReports extends StatelessWidget {
  const _NoReports({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: Row(
      children: [
        const Icon(Icons.assignment_outlined, color: XiuTaColors.primary),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'No reports yet. Start by reporting a facility issue.',
            style: TextStyle(color: XiuTaColors.secondaryInk, fontSize: 12),
          ),
        ),
        IconButton(
          tooltip: 'Create a report draft',
          onPressed: onAdd,
          icon: const Icon(Icons.add_circle, color: XiuTaColors.primary),
        ),
      ],
    ),
  );
}

class _ReportsPage extends StatefulWidget {
  const _ReportsPage({
    required this.reports,
    required this.onRetry,
    required this.onOpen,
  });
  final Future<List<Map<String, dynamic>>> reports;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  State<_ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<_ReportsPage> {
  final _search = TextEditingController();
  String _status = 'All Reports';
  static const _filters = ['All Reports', 'In Progress', 'Completed'];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.reports,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Map<String, dynamic>>[];
      final query = _search.text.trim().toLowerCase();
      final filtered = rows.where((row) {
        final status = row['status'] as String? ?? '';
        final statusMatches =
            _status == 'All Reports' ||
            (_status == 'In Progress' && status == 'in_progress') ||
            (_status == 'Completed' && status == 'completed');
        final searchable = [
          row['report_code'],
          row['description'],
          (row['facility_categories'] as Map?)?['name'],
          (row['facility_locations'] as Map?)?['name'],
          (row['facility_rooms'] as Map?)?['name'],
        ].whereType<Object>().join(' ').toLowerCase();
        return statusMatches && (query.isEmpty || searchable.contains(query));
      }).toList();
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: XiuTaPageLogo()),
                  const SizedBox(height: 4),
                  const Text(
                    'My Reports',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: XiuTaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Track and review all your submitted reports.',
                    style: TextStyle(
                      color: XiuTaColors.secondaryInk,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 7,
                    children: [
                      for (final filter in _filters)
                        ChoiceChip(
                          label: Text(filter),
                          selected: _status == filter,
                          onSelected: (_) => setState(() => _status = filter),
                          selectedColor: XiuTaColors.primary,
                          backgroundColor: Colors.white,
                          labelStyle: TextStyle(
                            fontSize: 11,
                            color: _status == filter
                                ? Colors.white
                                : XiuTaColors.ink,
                          ),
                          side: BorderSide(
                            color: _status == filter
                                ? XiuTaColors.primary
                                : XiuTaColors.border,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search reports...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        tooltip: 'Refresh reports',
                        onPressed: widget.onRetry,
                        icon: const Icon(Icons.filter_list),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('No reports yet.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: widget.onRetry,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Text(
                  rows.isEmpty
                      ? 'Your reports will appear here.'
                      : 'No reports match these filters.',
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              sliver: SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) => _ReportTile(
                  report: filtered[index],
                  onTap: () => widget.onOpen(filtered[index]),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _DraftsPage extends StatefulWidget {
  const _DraftsPage({
    required this.drafts,
    required this.onRefresh,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });
  final Future<List<Draft>> drafts;
  final VoidCallback onRefresh;
  final ValueChanged<Draft?> onAdd;
  final ValueChanged<Draft> onEdit;
  final ValueChanged<Draft> onDelete;

  @override
  State<_DraftsPage> createState() => _DraftsPageState();
}

class _DraftsPageState extends State<_DraftsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.drafts,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Draft>[];
      final query = _search.text.trim().toLowerCase();
      final filtered = rows
          .where(
            (draft) =>
                '${draft.description} ${draft.building} ${draft.room} ${draft.category}'
                    .toLowerCase()
                    .contains(query),
          )
          .toList();
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: XiuTaPageLogo()),
                  const SizedBox(height: 4),
                  const Text(
                    'Drafts',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: XiuTaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Your unsubmitted reports are saved here.',
                    style: TextStyle(
                      color: XiuTaColors.secondaryInk,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search drafts...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            SliverFillRemaining(
              child: Center(
                child: FilledButton(
                  onPressed: widget.onRefresh,
                  child: const Text('Retry'),
                ),
              ),
            )
          else if (filtered.isEmpty)
            const SliverFillRemaining(
              child: Center(child: Text('No saved drafts yet.')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              sliver: SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final draft = filtered[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 9),
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: XiuTaColors.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => widget.onEdit(draft),
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: XiuTaColors.pinkPale,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: const Icon(
                                Icons.image_outlined,
                                color: XiuTaColors.primary,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: XiuTaColors.pinkCard,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Text(
                                          'Draft',
                                          style: TextStyle(
                                            color: XiuTaColors.primaryStrong,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      const Text(
                                        'Not submitted',
                                        style: TextStyle(
                                          color: XiuTaColors.secondaryInk,
                                          fontSize: 9,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    draft.category.isEmpty
                                        ? (draft.description.trim().isEmpty
                                              ? 'Untitled report'
                                              : draft.description)
                                        : draft.category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                      color: XiuTaColors.ink,
                                    ),
                                  ),
                                  Text(
                                    [
                                      draft.building,
                                      draft.room,
                                    ].where((v) => v.isNotEmpty).join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: XiuTaColors.secondaryInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Draft actions',
                              onSelected: (value) => value == 'edit'
                                  ? widget.onEdit(draft)
                                  : widget.onDelete(draft),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit Draft'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Remove Draft'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({
    required this.service,
    required this.profile,
    required this.onEditProfile,
    required this.onChangePassword,
    required this.onSignOut,
  });
  final AccountService service;
  final AccountProfile profile;
  final VoidCallback onEditProfile;
  final VoidCallback onChangePassword;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
    children: [
      Center(child: const XiuTaPageLogo()),
      const SizedBox(height: 2),
      Text(
        'Profile',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: XiuTaColors.ink,
        ),
      ),
      const Text(
        'View and manage your account information.',
        style: TextStyle(fontSize: 11, color: XiuTaColors.secondaryInk),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: XiuTaColors.pinkPale,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: XiuTaColors.border),
        ),
        child: Row(
          children: [
            ProfilePhoto(service: service, path: profile.avatarPath, size: 46),
            const SizedBox(width: 11),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  profile.role[0].toUpperCase() + profile.role.substring(1),
                  style: const TextStyle(
                    fontSize: 11,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 9),
      Container(
        padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: XiuTaColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 5),
              child: Row(
                children: [
                  Icon(
                    Icons.person_outline,
                    color: XiuTaColors.primaryStrong,
                    size: 16,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Account Information',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ],
              ),
            ),
            _ProfileInfoRow(
              icon: Icons.badge_outlined,
              label: 'User ID',
              value: profile.institutionId,
            ),
            _ProfileInfoRow(
              icon: Icons.mail_outline,
              label: 'Email',
              value: profile.email,
            ),
            const _ProfileInfoRow(
              icon: Icons.location_on_outlined,
              label: 'Campus',
              value: 'Kuala Lumpur Campus',
            ),
            _ProfileInfoRow(
              icon: Icons.school_outlined,
              label: 'Faculty',
              value: profile.field('faculty'),
            ),
            if (profile.role == 'student')
              _ProfileInfoRow(
                icon: Icons.menu_book_outlined,
                label: 'Programme',
                value: profile.field('programme'),
              ),
            _ProfileInfoRow(
              icon: Icons.calendar_month_outlined,
              label: 'Date of Birth',
              value: displayBirthDate(profile.field('date_of_birth')),
            ),
            _ProfileInfoRow(
              icon: Icons.phone_outlined,
              label: 'Phone Number',
              value: profile.field('phone'),
            ),
            _ProfileInfoRow(
              icon: Icons.home_outlined,
              label: 'Address',
              value: profile.field('address'),
              last: true,
            ),
          ],
        ),
      ),
      const SizedBox(height: 9),
      SizedBox(
        height: 40,
        child: FilledButton.icon(
          onPressed: onEditProfile,
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Edit Profile'),
        ),
      ),
      const SizedBox(height: 5),
      SizedBox(
        height: 36,
        child: OutlinedButton.icon(
          onPressed: onChangePassword,
          icon: const Icon(Icons.lock_outline, size: 15),
          label: const Text('Change Login Password'),
          style: OutlinedButton.styleFrom(
            foregroundColor: XiuTaColors.primaryStrong,
            side: const BorderSide(color: XiuTaColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      const SizedBox(height: 5),
      SizedBox(
        height: 34,
        child: OutlinedButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout, size: 15),
          label: const Text('Logout'),
          style: OutlinedButton.styleFrom(
            foregroundColor: XiuTaColors.primaryStrong,
            side: const BorderSide(color: XiuTaColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    ],
  );
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    margin: EdgeInsets.only(bottom: last ? 0 : 4),
    decoration: BoxDecoration(
      color: XiuTaColors.background,
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: Row(
      children: [
        Icon(icon, color: XiuTaColors.secondaryInk, size: 15),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
              Text(
                value.isEmpty ? 'Not provided' : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: XiuTaColors.secondaryInk,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _NotificationsPage extends StatefulWidget {
  const _NotificationsPage({
    required this.service,
    required this.userId,
    required this.notifications,
  });
  final AccountService service;
  final String userId;
  final Future<List<Map<String, dynamic>>> Function() notifications;

  @override
  State<_NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<_NotificationsPage> {
  late Future<List<Map<String, dynamic>>> _items;

  @override
  void initState() {
    super.initState();
    _items = widget.notifications();
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (item['read_at'] != null) return;
    try {
      await widget.service.client
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', item['id'])
          .eq('user_id', widget.userId);
      if (mounted) {
        setState(() {
          _items = widget.notifications();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the notification.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: XiuTaColors.background,
    appBar: AppBar(title: const Text('Notifications')),
    body: FutureBuilder(
      future: _items,
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <Map<String, dynamic>>[];
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: FilledButton(
              onPressed: () {
                setState(() {
                  _items = widget.notifications();
                });
              },
              child: const Text('Retry'),
            ),
          );
        }
        if (items.isEmpty) {
          return const Center(child: Text('You are all caught up.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return Card(
              child: ListTile(
                leading: Icon(
                  item['read_at'] == null
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_none,
                  color: XiuTaColors.primary,
                ),
                title: Text(item['title'] as String? ?? 'Update'),
                subtitle: Text(item['body'] as String? ?? ''),
                onTap: () => _markRead(item),
              ),
            );
          },
        );
      },
    ),
  );
}

class _StudentNavigationBar extends StatelessWidget {
  const _StudentNavigationBar({
    required this.selectedIndex,
    required this.onSelected,
  });
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.history, Icons.history, 'History'),
    (Icons.add, Icons.add, 'Add Report'),
    (Icons.edit_note_outlined, Icons.edit_note_rounded, 'Draft'),
    (Icons.person_outline, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      height: 66,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: XiuTaColors.border)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < _items.length; index++)
            Expanded(
              child: _NavigationItem(
                index: index,
                selected: selectedIndex == index,
                icon: _items[index].$1,
                selectedIcon: _items[index].$2,
                label: _items[index].$3,
                onTap: () => onSelected(index),
              ),
            ),
        ],
      ),
    ),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.index,
    required this.selected,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.onTap,
  });
  final int index;
  final bool selected;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isAdd = index == 2;
    final color = selected ? XiuTaColors.primary : XiuTaColors.secondaryInk;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isAdd)
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: XiuTaColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: Colors.white, size: 27),
                )
              else
                Icon(selected ? selectedIcon : icon, size: 22, color: color),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: isAdd ? XiuTaColors.ink : color,
                  fontSize: 9.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
