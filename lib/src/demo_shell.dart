import 'package:flutter/material.dart';

import 'draft_editor.dart';
import 'drafts.dart';

const _reports = [
  ('Air Conditioner Not Working', 'Block A · A101', 'Pending'),
  ('Broken Chair', 'Block B · B201', 'In Progress'),
  ('Water Leakage', 'DK · DK X', 'In Progress'),
  ('Damaged Table', 'Block A · A102', 'Completed'),
];

class DemoShell extends StatefulWidget {
  const DemoShell({super.key, required this.admin});

  final bool admin;

  @override
  State<DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends State<DemoShell> {
  final _store = DraftStore();
  late Future<List<Draft>> _drafts;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _drafts = Future.value([]);
  }

  void _loadDrafts() {
    final drafts = _store.list();
    setState(() {
      _drafts = drafts;
    });
  }

  Future<void> _edit([Draft? draft]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DraftEditor(store: _store, draft: draft),
      ),
    );
    if (mounted && saved == true) {
      setState(() => _index = 3);
      _loadDrafts();
    }
  }

  Future<void> _delete(Draft draft) async {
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
    if (!mounted || confirmed != true) return;
    try {
      await _store.delete(draft.id!);
      if (mounted) _loadDrafts();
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

  @override
  Widget build(BuildContext context) {
    final destinations = widget.admin
        ? const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              label: 'Reports',
            ),
            NavigationDestination(
              icon: Icon(Icons.apartment_outlined),
              label: 'Facilities',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              label: 'Users',
            ),
          ]
        : const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            NavigationDestination(icon: Icon(Icons.history), label: 'History'),
            NavigationDestination(
              icon: Icon(Icons.add_circle),
              label: 'Add Report',
            ),
            NavigationDestination(icon: Icon(Icons.edit_note), label: 'Draft'),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Profile',
            ),
          ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_index == 0 ? 'XiuTa' : destinations[_index].label),
        actions: [
          IconButton(
            tooltip: 'Exit demo',
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        destinations: destinations,
        onDestinationSelected: (index) {
          if (!widget.admin && index == 2) {
            _edit();
          } else {
            setState(() => _index = index);
            if (!widget.admin && index == 3) _loadDrafts();
          }
        },
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              widget.admin
                  ? 'Admin demo · Sample data'
                  : 'Student demo · On this device',
            ),
            const SizedBox(height: 16),
            ..._content(),
          ],
        ),
      ),
    );
  }

  List<Widget> _content() {
    if (_index == 0) {
      return [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.admin ? 'Maintenance overview' : 'Welcome, Alya',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  widget.admin
                      ? 'Review campus facility reports.'
                      : 'Spotted a facility issue? Save a draft with the details.',
                ),
                if (!widget.admin)
                  FilledButton(
                    onPressed: () => _edit(),
                    child: const Text('Add a report'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          widget.admin ? 'Report summary' : 'My reports',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Wrap(
            spacing: 8,
            children: [
              Chip(label: Text('Total ${_reports.length}')),
              if (widget.admin) const Chip(label: Text('Pending 1')),
              const Chip(label: Text('In progress 2')),
              const Chip(label: Text('Completed 1')),
            ],
          ),
        ),
        ..._reportCards(_reports.take(2)),
      ];
    }
    if (_index == 1) return _reportCards(_reports);
    if (!widget.admin && _index == 3) {
      return [
        FilledButton(onPressed: () => _edit(), child: const Text('New draft')),
        const SizedBox(height: 12),
        FutureBuilder(
          future: _drafts,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ListTile(
                title: const Text('Draft storage is available on Android.'),
                trailing: TextButton(
                  onPressed: _loadDrafts,
                  child: const Text('Retry'),
                ),
              );
            }
            final drafts = snapshot.data ?? [];
            if (drafts.isEmpty) {
              return const ListTile(title: Text('No saved drafts yet.'));
            }
            return Column(
              children: [
                for (final draft in drafts)
                  Card(
                    child: ListTile(
                      title: Text(
                        draft.description.isEmpty
                            ? 'Untitled draft'
                            : draft.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: const Text('Saved on this device'),
                      onTap: () => _edit(draft),
                      trailing: IconButton(
                        tooltip: 'Delete draft',
                        onPressed: () => _delete(draft),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ];
    }
    if (!widget.admin) {
      return const [
        Card(
          child: ListTile(
            leading: Icon(Icons.person_outline),
            title: Text('Alya · Demo student'),
            subtitle: Text('Sample profile'),
          ),
        ),
      ];
    }
    if (_index == 2) {
      return const [
        ListTile(title: Text('Block A'), subtitle: Text('A101, A102')),
        ListTile(title: Text('Block B'), subtitle: Text('B201')),
        ListTile(title: Text('DK'), subtitle: Text('DK X')),
        ListTile(title: Text('Sports Facilities'), subtitle: Text('Gym 1')),
      ];
    }
    return const [
      ListTile(title: Text('Alya'), subtitle: Text('Sample student')),
      ListTile(title: Text('Daniel'), subtitle: Text('Sample staff')),
    ];
  }

  List<Widget> _reportCards(Iterable<(String, String, String)> reports) => [
    for (final (title, location, status) in reports)
      Card(
        child: ListTile(
          title: Text(title),
          subtitle: Text('$location · $status'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(title),
              content: Text('$location\nStatus: $status\nSample report'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
      ),
  ];
}
