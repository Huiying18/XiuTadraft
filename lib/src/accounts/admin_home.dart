import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_colors.dart';
import 'account_widgets.dart';
import 'account_service.dart';
import 'admin_accounts.dart';
import 'profile_page.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.service,
    required this.profile,
    required this.onSignOut,
  });

  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _selected = 0;
  late Future<List<Map<String, dynamic>>> _reports = _loadReports();

  Future<List<Map<String, dynamic>>> _loadReports() async {
    final rows = await widget.service.client
        .from('facility_reports')
        .select(
          'id,report_code,description,status,created_at,facility_locations(name),facility_rooms(name),facility_categories(name)',
        )
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _refresh() => setState(() => _reports = _loadReports());

  void _select(int index) {
    setState(() => _selected = index);
    if (index == 0 || index == 1) _refresh();
  }

  Future<void> _openProfile() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _AdminProfilePage(
        service: widget.service,
        profile: widget.profile,
        onSignOut: widget.onSignOut,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: XiuTaColors.background,
    body: SafeArea(
      child: switch (_selected) {
        0 => _AdminDashboard(
          profile: widget.profile,
          reports: _reports,
          onRefresh: _refresh,
          onProfile: _openProfile,
          onReview: () => _select(1),
        ),
        1 => _AdminReports(
          client: widget.service.client,
          reports: _reports,
          onRefresh: _refresh,
          onProfile: _openProfile,
        ),
        2 => _AdminFacilityManagement(
          client: widget.service.client,
          onProfile: _openProfile,
        ),
        _ => AdminAccountsPage(
          service: widget.service,
          onProfile: _openProfile,
        ),
      },
    ),
    bottomNavigationBar: NavigationBarTheme(
      data: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 10,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? XiuTaColors.primaryStrong
                : XiuTaColors.secondaryInk,
          ),
        ),
      ),
      child: NavigationBar(
        height: 76,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        backgroundColor: Colors.white,
        indicatorColor: XiuTaColors.pinkPale,
        selectedIndex: _selected,
        onDestinationSelected: _select,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Reports',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Manage',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'User Management',
          ),
        ],
      ),
    ),
  );
}

class _AdminDashboard extends StatelessWidget {
  const _AdminDashboard({
    required this.profile,
    required this.reports,
    required this.onRefresh,
    required this.onProfile,
    required this.onReview,
  });

  final AccountProfile profile;
  final Future<List<Map<String, dynamic>>> reports;
  final VoidCallback onRefresh;
  final VoidCallback onProfile;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: reports,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Map<String, dynamic>>[];
      final pending = rows.where((r) => r['status'] == 'pending').length;
      final progress = rows.where((r) => r['status'] == 'in_progress').length;
      final complete = rows.where((r) => r['status'] == 'completed').length;
      final counts = <String, int>{};
      for (final row in rows) {
        final category =
            (row['facility_categories'] as Map?)?['name'] as String? ?? 'Other';
        counts[category] = (counts[category] ?? 0) + 1;
      }
      final topCategories = counts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
        children: [
          _AdminHeader(onProfile: onProfile),
          const SizedBox(height: 10),
          Text(
            'Hello, ${profile.name}!',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: XiuTaColors.ink,
            ),
          ),
          const Text(
            'Campus maintenance overview',
            style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk),
          ),
          const SizedBox(height: 14),
          if (snapshot.connectionState == ConnectionState.waiting)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: CircularProgressIndicator(),
              ),
            )
          else if (snapshot.hasError)
            _AdminError(
              message: 'Could not load report overview.',
              onRetry: onRefresh,
            )
          else ...[
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.55,
              children: [
                _MetricCard(
                  label: 'Total Reports',
                  value: rows.length,
                  icon: Icons.assignment_outlined,
                  color: XiuTaColors.primaryStrong,
                  bg: XiuTaColors.pinkCard,
                ),
                _MetricCard(
                  label: 'Pending',
                  value: pending,
                  icon: Icons.schedule,
                  color: XiuTaColors.pending,
                  bg: const Color(0xFFFFF4E4),
                ),
                _MetricCard(
                  label: 'In Progress',
                  value: progress,
                  icon: Icons.build_outlined,
                  color: XiuTaColors.inProgress,
                  bg: const Color(0xFFEAF3FC),
                ),
                _MetricCard(
                  label: 'Complete',
                  value: complete,
                  icon: Icons.check_circle_outline,
                  color: XiuTaColors.completed,
                  bg: const Color(0xFFECF8F0),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _AdminPanel(
              title: 'Pending Actions',
              trailing: TextButton(
                onPressed: onReview,
                child: const Text('Review'),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: XiuTaColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      pending == 0
                          ? 'No reports are waiting for review.'
                          : '$pending report${pending == 1 ? '' : 's'} waiting for review.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: XiuTaColors.secondaryInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _AdminPanel(
              title: 'Reports by Category',
              child: topCategories.isEmpty
                  ? const Text(
                      'Category totals will appear when reports are submitted.',
                      style: TextStyle(
                        fontSize: 12,
                        color: XiuTaColors.secondaryInk,
                      ),
                    )
                  : Column(
                      children: [
                        for (final item in topCategories.take(5))
                          _CategoryBar(
                            label: item.key,
                            value: item.value,
                            maximum: topCategories.first.value,
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Recent Reports',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: XiuTaColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            if (rows.isEmpty)
              const _AdminPanel(
                title: 'Nothing to review',
                child: Text('Reports from students and staff will show here.'),
              )
            else
              for (final row in rows.take(3))
                _AdminReportCard(report: row, compact: true),
          ],
        ],
      );
    },
  );
}

class _AdminHeader extends StatelessWidget {
  const _AdminHeader({required this.onProfile});
  final VoidCallback onProfile;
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
            onPressed: onProfile,
            tooltip: 'Admin profile',
            icon: const Icon(
              Icons.account_circle_outlined,
              color: XiuTaColors.primaryStrong,
            ),
          ),
        ),
      ],
    ),
  );
}

class _AdminLogo extends StatelessWidget {
  const _AdminLogo();
  @override
  Widget build(BuildContext context) => const XiuTaPageLogo();
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.bg,
  });
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final Color bg;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: color),
              ),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 18,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AdminPanel extends StatelessWidget {
  const _AdminPanel({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: XiuTaColors.ink,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.label,
    required this.value,
    required this.maximum,
  });
  final String label;
  final int value;
  final int maximum;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        SizedBox(
          width: 105,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: value / maximum,
              minHeight: 7,
              color: XiuTaColors.primary,
              backgroundColor: XiuTaColors.pinkPale,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          '$value',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _AdminReports extends StatefulWidget {
  const _AdminReports({
    required this.client,
    required this.reports,
    required this.onRefresh,
    required this.onProfile,
  });
  final SupabaseClient client;
  final Future<List<Map<String, dynamic>>> reports;
  final VoidCallback onRefresh;
  final VoidCallback onProfile;
  @override
  State<_AdminReports> createState() => _AdminReportsState();
}

class _AdminReportsState extends State<_AdminReports> {
  final _search = TextEditingController();
  String _status = 'All Status';
  static const _statuses = [
    'All Status',
    'Pending',
    'In Progress',
    'Completed',
    'Rejected',
  ];
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _updateStatus(Map<String, dynamic> report) async {
    final current = report['status'] as String? ?? 'pending';
    final choices = switch (current) {
      'pending' => const [
        ('in_progress', 'In Progress'),
        ('rejected', 'Rejected'),
      ],
      'in_progress' => const [
        ('completed', 'Completed'),
        ('rejected', 'Rejected'),
      ],
      _ => const <(String, String)>[],
    };
    if (choices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This report is already closed.')),
      );
      return;
    }
    final remark = TextEditingController();
    String next = choices.first.$1;
    final selection = await showDialog<(String, String?)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Update report status'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: next,
                items: [
                  for (final item in choices)
                    DropdownMenuItem(value: item.$1, child: Text(item.$2)),
                ],
                onChanged: (value) => refresh(() => next = value ?? next),
                decoration: const InputDecoration(labelText: 'New status'),
              ),
              if (next == 'rejected')
                TextField(
                  controller: remark,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: 'Reason required',
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (next == 'rejected' && remark.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, (
                  next,
                  remark.text.trim().isEmpty ? null : remark.text.trim(),
                ));
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    remark.dispose();
    if (!mounted || selection == null) return;
    try {
      await widget.client.rpc(
        'admin_transition_report',
        params: {
          'target_id': report['id'],
          'next_status': selection.$1,
          'remark': selection.$2,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Report status updated.')));
      widget.onRefresh();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _friendlyAdminError(error, 'Could not update report status.'),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.reports,
    builder: (context, snapshot) {
      final all = snapshot.data ?? const <Map<String, dynamic>>[];
      final query = _search.text.trim().toLowerCase();
      final rows = all.where((row) {
        final status = row['status'] as String? ?? '';
        final matchesStatus =
            _status == 'All Status' || _adminStatusLabel(status) == _status;
        final searchable = [
          row['report_code'],
          row['description'],
          (row['facility_locations'] as Map?)?['name'],
          (row['facility_rooms'] as Map?)?['name'],
          (row['facility_categories'] as Map?)?['name'],
        ].whereType<Object>().join(' ').toLowerCase();
        return matchesStatus && (query.isEmpty || searchable.contains(query));
      }).toList();
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
              child: Column(
                children: [
                  SizedBox(
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Center(child: XiuTaPageLogo()),
                        Align(
                          alignment: Alignment.centerRight,
                          child: IconButton(
                            onPressed: widget.onProfile,
                            tooltip: 'Admin profile',
                            icon: const Icon(
                              Icons.account_circle_outlined,
                              color: XiuTaColors.primaryStrong,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Reports',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: XiuTaColors.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: widget.onRefresh,
                        tooltip: 'Refresh reports',
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search by report ID, title or location',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: [
                      for (final status in _statuses)
                        DropdownMenuItem(value: status, child: Text(status)),
                    ],
                    onChanged: (value) =>
                        setState(() => _status = value ?? _status),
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
                child: _AdminError(
                  message: 'Could not load reports.',
                  onRetry: widget.onRefresh,
                ),
              ),
            )
          else if (rows.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Text(
                  all.isEmpty
                      ? 'No reports have been submitted.'
                      : 'No reports match your search.',
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) => _AdminReportCard(
                  report: rows[index],
                  onUpdate: () => _updateStatus(rows[index]),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _AdminReportCard extends StatelessWidget {
  const _AdminReportCard({
    required this.report,
    this.onUpdate,
    this.compact = false,
  });
  final Map<String, dynamic> report;
  final VoidCallback? onUpdate;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final location =
        (report['facility_locations'] as Map?)?['name'] as String? ?? '';
    final room = (report['facility_rooms'] as Map?)?['name'] as String? ?? '';
    final category =
        (report['facility_categories'] as Map?)?['name'] as String? ??
        'Facility issue';
    final created = DateTime.tryParse(
      report['created_at'] as String? ?? '',
    )?.toLocal();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: XiuTaColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: XiuTaColors.pinkPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.home_repair_service_outlined,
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
                    Expanded(
                      child: Text(
                        report['report_code'] as String? ?? 'Report',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _AdminStatus(
                      status: report['status'] as String? ?? 'pending',
                    ),
                  ],
                ),
                Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: XiuTaColors.ink,
                  ),
                ),
                Text(
                  [location, room].where((v) => v.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
                if (!compact && created != null)
                  Text(
                    MaterialLocalizations.of(context).formatShortDate(created),
                    style: const TextStyle(
                      fontSize: 9,
                      color: XiuTaColors.secondaryInk,
                    ),
                  ),
              ],
            ),
          ),
          if (!compact) const SizedBox(width: 6),
          if (!compact)
            IconButton(
              onPressed: onUpdate,
              tooltip: 'Update status',
              icon: const Icon(
                Icons.edit_note,
                color: XiuTaColors.primaryStrong,
              ),
            ),
        ],
      ),
    );
  }
}

class _AdminStatus extends StatelessWidget {
  const _AdminStatus({required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'completed' => XiuTaColors.completed,
      'in_progress' => XiuTaColors.inProgress,
      'rejected' => XiuTaColors.rejected,
      _ => XiuTaColors.pending,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _adminStatusLabel(status),
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

String _adminStatusLabel(String value) => switch (value) {
  'pending' => 'Pending',
  'in_progress' => 'In Progress',
  'completed' => 'Completed',
  'rejected' => 'Rejected',
  _ => value,
};

class _AdminFacilityManagement extends StatefulWidget {
  const _AdminFacilityManagement({
    required this.client,
    required this.onProfile,
  });
  final SupabaseClient client;
  final VoidCallback onProfile;
  @override
  State<_AdminFacilityManagement> createState() =>
      _AdminFacilityManagementState();
}

class _AdminFacilityManagementState extends State<_AdminFacilityManagement> {
  String _tab = 'Facility Locations';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Future.wait([
        widget.client
            .from('facility_locations')
            .select('id,name,code,description,is_active')
            .order('name'),
        widget.client
            .from('facility_rooms')
            .select('id,name,code,location_id,is_active')
            .order('name'),
        widget.client
            .from('facility_categories')
            .select('id,name,description,is_active')
            .order('name'),
      ]);
      if (!mounted) return;
      setState(() {
        _locations = List<Map<String, dynamic>>.from(data[0]);
        _rooms = List<Map<String, dynamic>>.from(data[1]);
        _categories = List<Map<String, dynamic>>.from(data[2]);
        _loading = false;
      });
    } catch (error) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = _friendlyAdminError(
            error,
            'Could not load facility management.',
          );
        });
    }
  }

  Future<void> _editRecord({
    required String title,
    required String table,
    Map<String, dynamic>? existing,
    String? locationId,
  }) async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final code = TextEditingController(
      text: existing?['code'] as String? ?? '',
    );
    final createsLocation = table == 'facility_locations';
    final createsRoom = table == 'facility_rooms';
    final selection = await showDialog<(String, String?)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                decoration: InputDecoration(
                  labelText: createsLocation
                      ? 'Venue name'
                      : createsRoom
                      ? 'Area name'
                      : 'Category name',
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Enter a name.' : null,
              ),
              if (createsLocation || createsRoom)
                TextFormField(
                  controller: code,
                  decoration: const InputDecoration(labelText: 'Code'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a code.' : null,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialogContext, (
                name.text.trim(),
                code.text.trim(),
              ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    name.dispose();
    code.dispose();
    if (!mounted || selection == null) return;
    try {
      final values = <String, dynamic>{'name': selection.$1};
      if (createsLocation || createsRoom) values['code'] = selection.$2;
      if (createsRoom && existing == null) values['location_id'] = locationId;
      if (existing == null) {
        await widget.client.from(table).insert(values);
      } else {
        await widget.client.from(table).update(values).eq('id', existing['id']);
      }
      if (mounted) await _load();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _friendlyAdminError(error, 'Could not save this item.'),
            ),
          ),
        );
    }
  }

  Future<void> _toggle(String table, Map<String, dynamic> row) async {
    try {
      await widget.client
          .from(table)
          .update({'is_active': row['is_active'] != true})
          .eq('id', row['id']);
      await _load();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _friendlyAdminError(error, 'Could not update active status.'),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Center(child: XiuTaPageLogo()),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        onPressed: widget.onProfile,
                        tooltip: 'Admin profile',
                        icon: const Icon(
                          Icons.account_circle_outlined,
                          color: XiuTaColors.primaryStrong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Management',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: XiuTaColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _load,
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'Facility Locations',
                    label: Text('Facility Locations'),
                  ),
                  ButtonSegment(value: 'Categories', label: Text('Categories')),
                ],
                selected: {_tab},
                onSelectionChanged: (value) =>
                    setState(() => _tab = value.first),
              ),
            ],
          ),
        ),
      ),
      if (_loading)
        const SliverFillRemaining(
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null)
        SliverFillRemaining(
          child: Center(
            child: _AdminError(message: _error!, onRetry: _load),
          ),
        )
      else if (_tab == 'Facility Locations') ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _AdminPanel(
              title: 'Facility Locations',
              trailing: TextButton.icon(
                onPressed: () => _editRecord(
                  title: 'Add Venue',
                  table: 'facility_locations',
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
              child: const Text(
                'Manage campus blocks and rooms.',
                style: TextStyle(fontSize: 11, color: XiuTaColors.secondaryInk),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
          sliver: SliverList.builder(
            itemCount: _locations.length,
            itemBuilder: (context, index) {
              final location = _locations[index];
              final rooms = _rooms
                  .where((room) => room['location_id'] == location['id'])
                  .toList();
              return Card(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: XiuTaColors.border),
                ),
                child: ExpansionTile(
                  leading: const Icon(
                    Icons.place_outlined,
                    color: XiuTaColors.primary,
                  ),
                  title: Text(
                    location['name'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${rooms.length} ${rooms.length == 1 ? 'area' : 'areas'} · ${location['is_active'] == true ? 'Active' : 'Inactive'}',
                  ),
                  trailing: Switch(
                    value: location['is_active'] == true,
                    onChanged: (_) => _toggle('facility_locations', location),
                    activeThumbColor: XiuTaColors.primary,
                  ),
                  children: [
                    for (final room in rooms)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.meeting_room_outlined),
                        title: Text(room['name'] as String),
                        subtitle: Text(
                          '${room['code']} · ${room['is_active'] == true ? 'Active' : 'Inactive'}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: () => _editRecord(
                                title: 'Edit Area',
                                table: 'facility_rooms',
                                existing: room,
                              ),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            Switch(
                              value: room['is_active'] == true,
                              onChanged: (_) => _toggle('facility_rooms', room),
                              activeThumbColor: XiuTaColors.primary,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            child: OutlinedButton.icon(
              onPressed: _locations.isEmpty
                  ? null
                  : () async {
                      final location = await showDialog<Map<String, dynamic>>(
                        context: context,
                        builder: (context) => SimpleDialog(
                          title: const Text('Choose a venue'),
                          children: [
                            for (final item in _locations)
                              SimpleDialogOption(
                                onPressed: () => Navigator.pop(context, item),
                                child: Text(item['name'] as String),
                              ),
                          ],
                        ),
                      );
                      if (location != null && mounted)
                        _editRecord(
                          title: 'Add Area',
                          table: 'facility_rooms',
                          locationId: location['id'] as String,
                        );
                    },
              icon: const Icon(Icons.add),
              label: const Text('Add Area'),
            ),
          ),
        ),
      ] else ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _AdminPanel(
              title: 'Categories',
              trailing: TextButton.icon(
                onPressed: () => _editRecord(
                  title: 'Add Category',
                  table: 'facility_categories',
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
              child: const Text(
                'Manage report issue categories.',
                style: TextStyle(fontSize: 11, color: XiuTaColors.secondaryInk),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
          sliver: SliverList.builder(
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final item = _categories[index];
              return Card(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                  side: const BorderSide(color: XiuTaColors.border),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.category_outlined,
                    color: XiuTaColors.primary,
                  ),
                  title: Text(item['name'] as String),
                  subtitle: Text(
                    item['is_active'] == true ? 'Active' : 'Inactive',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _editRecord(
                          title: 'Edit Category',
                          table: 'facility_categories',
                          existing: item,
                        ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      Switch(
                        value: item['is_active'] == true,
                        onChanged: (_) => _toggle('facility_categories', item),
                        activeThumbColor: XiuTaColors.primary,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ],
  );
}

class _AdminProfilePage extends StatelessWidget {
  const _AdminProfilePage({
    required this.service,
    required this.profile,
    required this.onSignOut,
  });
  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: XiuTaColors.background,
    appBar: AppBar(
      backgroundColor: XiuTaColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      title: const _AdminLogo(),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        const Text(
          'Admin Profile',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w800,
            color: XiuTaColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Your administrator account details.',
          style: TextStyle(color: XiuTaColors.secondaryInk),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [XiuTaColors.pinkPale, Colors.white],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: XiuTaColors.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: XiuTaColors.primary,
                child: Text(
                  profile.name.trim().isEmpty
                      ? 'A'
                      : profile.name.trim()[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name.isEmpty ? 'Administrator' : profile.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: XiuTaColors.ink,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'ADMINISTRATOR',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: .5,
                          fontWeight: FontWeight.w800,
                          color: XiuTaColors.primaryStrong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _AdminPanel(
          title: 'Account information',
          child: Column(
            children: [
              _AdminProfileRow(
                icon: Icons.badge_outlined,
                label: 'Admin ID',
                value: profile.institutionId,
              ),
              const Divider(height: 20),
              _AdminProfileRow(
                icon: Icons.email_outlined,
                label: 'Email',
                value: profile.email,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: XiuTaColors.border),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            leading: const CircleAvatar(
              backgroundColor: XiuTaColors.pinkPale,
              child: Icon(Icons.lock_outline, color: XiuTaColors.primaryStrong),
            ),
            title: const Text(
              'Change password',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: XiuTaColors.ink,
              ),
            ),
            subtitle: const Text('Update your account password'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openChangePassword(context, service),
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: XiuTaColors.primaryStrong,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: XiuTaColors.border),
          ),
        ),
      ],
    ),
  );
}

class _AdminProfileRow extends StatelessWidget {
  const _AdminProfileRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20, color: XiuTaColors.primaryStrong),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: XiuTaColors.secondaryInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value.isEmpty ? 'Not provided' : value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: XiuTaColors.ink,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(message, textAlign: TextAlign.center),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );
}

String _friendlyAdminError(Object error, String fallback) {
  if (error is PostgrestException) return error.message;
  return fallback;
}
