import 'package:flutter/material.dart';

import 'accounts/account_service.dart';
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

class _StudentShellState extends State<StudentShell> {
  late AccountProfile _profile = widget.profile;
  late DraftStore _draftStore;
  late Future<List<Map<String, dynamic>>> _reports;
  late Future<List<Draft>> _drafts;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _draftStore = DraftStore(ownerId: widget.profile.id);
    _reports = _loadReports();
    _drafts = _draftStore.list();
  }

  @override
  void didUpdateWidget(covariant StudentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) {
      _draftStore = DraftStore(ownerId: widget.profile.id);
      _drafts = _draftStore.list();
    }
    _profile = widget.profile;
  }

  Future<List<Map<String, dynamic>>> _loadReports() async {
    final rows = await widget.service.client
        .from('facility_reports')
        .select('id, report_code, description, status, created_at')
        .eq('reporter_id', _profile.id)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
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
  }

  void _reloadDrafts() {
    setState(() {
      _drafts = _draftStore.list();
    });
  }

  Future<void> _openDraftEditor([Draft? draft]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DraftEditor(store: _draftStore, draft: draft),
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      setState(() {
        _selectedIndex = 3;
        _drafts = _draftStore.list();
      });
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

  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ProfilePage(service: widget.service, profile: _profile),
      ),
    );
    if (!mounted) return;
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
            _InlineError(onRetry: _reloadReports)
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
    profile: _profile,
    onOpenProfile: _openProfile,
    onChangePassword: () => openChangePassword(context, widget.service),
    onSignOut: widget.onSignOut,
  );

  Future<void> _showReportDetails(Map<String, dynamic> report) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${report['report_code'] ?? 'Report'}'),
        content: Text(
          '${report['description'] ?? ''}\n\nStatus: ${_statusLabel(report['status'] as String? ?? '')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onNotifications});
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Semantics(
        label: 'XiuTa',
        child: Image.asset(
          'assets/xiuta_logo_login.png',
          width: 84,
          height: 40,
          fit: BoxFit.contain,
        ),
      ),
      const Spacer(),
      IconButton(
        tooltip: 'Notifications',
        onPressed: onNotifications,
        icon: const Icon(Icons.notifications_rounded),
        color: XiuTaColors.pinkBright,
        iconSize: 25,
      ),
    ],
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
                        _StatusPill(status: status),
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
                      description.isEmpty ? code : description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: XiuTaColors.ink,
                      ),
                    ),
                    Text(
                      code,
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

class _InlineError extends StatelessWidget {
  const _InlineError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(
        Icons.cloud_off_outlined,
        color: XiuTaColors.rejected,
      ),
      title: const Text('Could not load your reports.'),
      trailing: TextButton(onPressed: onRetry, child: const Text('Retry')),
    ),
  );
}

class _ReportsPage extends StatelessWidget {
  const _ReportsPage({
    required this.reports,
    required this.onRetry,
    required this.onOpen,
  });
  final Future<List<Map<String, dynamic>>> reports;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: reports,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Map<String, dynamic>>[];
      return CustomScrollView(
        slivers: [
          const SliverAppBar(
            pinned: true,
            backgroundColor: XiuTaColors.background,
            title: Text('My Reports'),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            SliverFillRemaining(
              child: Center(
                child: FilledButton(
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
              ),
            )
          else if (rows.isEmpty)
            const SliverFillRemaining(
              child: Center(child: Text('Your reports will appear here.')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) => _ReportTile(
                  report: rows[index],
                  onTap: () => onOpen(rows[index]),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _DraftsPage extends StatelessWidget {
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
  Widget build(BuildContext context) => FutureBuilder(
    future: drafts,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Draft>[];
      return CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: XiuTaColors.background,
            title: const Text('Drafts'),
            actions: [
              IconButton(
                tooltip: 'New draft',
                onPressed: () => onAdd(null),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            SliverFillRemaining(
              child: Center(
                child: FilledButton(
                  onPressed: onRefresh,
                  child: const Text('Retry'),
                ),
              ),
            )
          else if (rows.isEmpty)
            const SliverFillRemaining(
              child: Center(child: Text('No saved drafts yet.')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final draft = rows[index];
                  return Card(
                    child: ListTile(
                      title: Text(
                        draft.description.trim().isEmpty
                            ? 'Untitled draft'
                            : draft.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          draft.building,
                          draft.room,
                          draft.category,
                        ].where((value) => value.isNotEmpty).join(' · '),
                      ),
                      onTap: () => onEdit(draft),
                      trailing: IconButton(
                        tooltip: 'Delete draft',
                        onPressed: () => onDelete(draft),
                        icon: const Icon(Icons.delete_outline),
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
    required this.profile,
    required this.onOpenProfile,
    required this.onChangePassword,
    required this.onSignOut,
  });
  final AccountProfile profile;
  final VoidCallback onOpenProfile;
  final VoidCallback onChangePassword;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
    children: [
      Center(
        child: Image.asset('assets/xiuta_logo_login.png', width: 78, height: 38),
      ),
      const SizedBox(height: 2),
      Text(
        'Profile',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: XiuTaColors.ink,
        ),
      ),
      const Text('View and manage your account information.',
          style: TextStyle(fontSize: 11, color: XiuTaColors.secondaryInk)),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: XiuTaColors.pinkPale,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: XiuTaColors.border),
        ),
        child: Row(children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: Colors.white,
            child: Text(
              profile.name.isEmpty ? '?' : profile.name[0].toUpperCase(),
              style: const TextStyle(color: XiuTaColors.primaryStrong,
                  fontWeight: FontWeight.w800, fontSize: 20),
            ),
          ),
          const SizedBox(width: 11),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(profile.name, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(profile.role[0].toUpperCase() + profile.role.substring(1),
                style: const TextStyle(fontSize: 11, color: XiuTaColors.secondaryInk)),
          ]),
        ]),
      ),
      const SizedBox(height: 9),
      Container(
        padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
        decoration: BoxDecoration(color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: XiuTaColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 5),
            child: Row(children: [
              Icon(Icons.person_outline, color: XiuTaColors.primaryStrong, size: 16),
              SizedBox(width: 6),
              Text('Account Information', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            ]),
          ),
          _ProfileInfoRow(icon: Icons.badge_outlined, label: 'User ID', value: profile.institutionId),
          _ProfileInfoRow(icon: Icons.mail_outline, label: 'Gmail', value: profile.email),
          _ProfileInfoRow(icon: Icons.school_outlined, label: 'Faculty', value: profile.field('faculty')),
          if (profile.role == 'student')
            _ProfileInfoRow(icon: Icons.menu_book_outlined, label: 'Programme', value: profile.field('programme')),
          _ProfileInfoRow(icon: Icons.calendar_month_outlined, label: 'Date of Birth', value: _displayProfileDate(context, profile.field('date_of_birth'))),
          _ProfileInfoRow(icon: Icons.phone_outlined, label: 'Phone Number', value: profile.field('phone'), last: true),
        ]),
      ),
      const SizedBox(height: 9),
      SizedBox(height: 40, child: FilledButton.icon(
        onPressed: onOpenProfile,
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: const Text('Edit Profile'),
      )),
      const SizedBox(height: 5),
      SizedBox(height: 36, child: OutlinedButton.icon(
        onPressed: onChangePassword,
        icon: const Icon(Icons.lock_outline, size: 15),
        label: const Text('Change Login Password'),
        style: OutlinedButton.styleFrom(
          foregroundColor: XiuTaColors.primaryStrong,
          side: const BorderSide(color: XiuTaColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      )),
      const SizedBox(height: 5),
      SizedBox(height: 34, child: OutlinedButton.icon(
        onPressed: onSignOut,
        icon: const Icon(Icons.logout, size: 15),
        label: const Text('Logout'),
        style: OutlinedButton.styleFrom(
          foregroundColor: XiuTaColors.primaryStrong,
          side: const BorderSide(color: XiuTaColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      )),
    ],
  );
}

String _displayProfileDate(BuildContext context, String value) {
  final date = DateTime.tryParse(value);
  return date == null ? value : MaterialLocalizations.of(context).formatMediumDate(date);
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({required this.icon, required this.label,
    required this.value, this.last = false});
  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    margin: EdgeInsets.only(bottom: last ? 0 : 4),
    decoration: BoxDecoration(color: XiuTaColors.background,
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: XiuTaColors.border)),
    child: Row(children: [
      Icon(icon, color: XiuTaColors.secondaryInk, size: 15),
      const SizedBox(width: 7),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 10)),
        Text(value.isEmpty ? 'Not provided' : value, maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, color: XiuTaColors.secondaryInk)),
      ])),
    ]),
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
