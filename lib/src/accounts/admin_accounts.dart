import 'package:flutter/material.dart';

import '../app_colors.dart';
import 'account_service.dart';
import 'account_widgets.dart';

class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({
    super.key,
    required this.service,
    required this.onProfile,
  });
  final AccountService service;
  final VoidCallback onProfile;
  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  final _search = TextEditingController();
  final _accounts = <AccountProfile>[];
  String? _role;
  bool _loading = true;
  bool _hasMore = false;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    final offset = more ? _accounts.length : 0;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _accounts.clear();
        _hasMore = false;
      }
    });
    try {
      final page = await widget.service.accounts(
        _search.text.trim(),
        _role,
        offset,
      );
      if (mounted && request == _request) {
        setState(() {
          _accounts.addAll(page);
          _hasMore = page.length == 30;
        });
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(
          () => _error = accountError(error, 'Could not load accounts.'),
        );
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _open([AccountProfile? account]) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _AccountEditor(service: widget.service, profile: account),
      ),
    );
    if (mounted && updated == true) await _load();
  }

  Future<void> _block(AccountProfile account) async {
    final verb = account.active ? 'Block' : 'Unblock';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$verb ${account.name}?'),
        content: Text(
          account.active
              ? 'This account will lose access to its XiuTa data and actions.'
              : 'This account will regain access to XiuTa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _loading = true);
    try {
      await widget.service.setActive(account.id, !account.active);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            account.active ? 'Account blocked.' : 'Account unblocked.',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accountError(error, 'Could not change account access.'),
            ),
          ),
        );
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: XiuTaColors.background,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
        children: [
          SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Center(child: _UserManagementLogo()),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Admin profile',
                    onPressed: widget.onProfile,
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
                  'User Management',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh accounts',
                onPressed: _loading ? null : () => _load(),
                icon: const Icon(
                  Icons.refresh,
                  color: XiuTaColors.primaryStrong,
                ),
              ),
            ],
          ),
          const Text(
            'Manage all student and staff accounts.',
            style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _loading ? null : () => _open(),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Create User'),
            style: FilledButton.styleFrom(backgroundColor: XiuTaColors.primary),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _search,
            enabled: !_loading,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Search by name, User ID or Email',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Search accounts',
                onPressed: _loading ? null : () => _load(),
                icon: const Icon(Icons.search),
              ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String?>(
            segments: const [
              ButtonSegment<String?>(value: null, label: Text('All')),
              ButtonSegment<String?>(value: 'student', label: Text('Student')),
              ButtonSegment<String?>(value: 'staff', label: Text('Staff')),
            ],
            selected: {_role},
            onSelectionChanged: _loading
                ? null
                : (value) {
                    setState(() => _role = value.first);
                    _load();
                  },
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
          if (_error != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: XiuTaColors.rejected),
              ),
            ),
            OutlinedButton(
              onPressed: () => _load(),
              child: const Text('Retry'),
            ),
          ],
          if (!_loading && _error == null && _accounts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 26),
              child: Center(
                child: Text(
                  'No accounts match your search.',
                  style: TextStyle(color: XiuTaColors.secondaryInk),
                ),
              ),
            ),
          for (final account in _accounts)
            Card(
              margin: const EdgeInsets.only(top: 8),
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: XiuTaColors.border),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: XiuTaColors.pinkPale,
                  child: Icon(
                    account.active ? Icons.person_outline : Icons.block,
                    color: account.active
                        ? XiuTaColors.primary
                        : XiuTaColors.rejected,
                  ),
                ),
                title: Text(
                  account.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: XiuTaColors.ink,
                  ),
                ),
                subtitle: Text(
                  '${account.institutionId}\n${account.email}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
                isThreeLine: true,
                onTap: _loading ? null : () => _open(account),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: XiuTaColors.pinkCard,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        account.role == 'student' ? 'Student' : 'Staff',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: XiuTaColors.primaryStrong,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      enabled: !_loading,
                      tooltip: 'Actions for ${account.name}',
                      onSelected: (action) {
                        if (action == 'edit') {
                          _open(account);
                        } else {
                          _block(account);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('View or edit'),
                        ),
                        PopupMenuItem(
                          value: 'block',
                          child: Text(account.active ? 'Block' : 'Unblock'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (_hasMore && !_loading && _error == null)
            OutlinedButton(
              onPressed: () => _load(more: true),
              child: const Text('Load more'),
            ),
        ],
      ),
    ),
  );
}

class _UserManagementLogo extends StatelessWidget {
  const _UserManagementLogo();
  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/xiuta_logo_login.png', width: 86, height: 40);
}

class _AccountEditor extends StatefulWidget {
  const _AccountEditor({required this.service, this.profile});
  final AccountService service;
  final AccountProfile? profile;
  @override
  State<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<_AccountEditor> {
  final _form = GlobalKey<FormState>();
  late String _role = widget.profile?.role ?? 'student';
  late final _name = TextEditingController(text: widget.profile?.name);
  late final _email = TextEditingController(text: widget.profile?.email);
  late final _id = TextEditingController(text: widget.profile?.institutionId);
  late final _faculty = TextEditingController(
    text: widget.profile?.field('faculty'),
  );
  late final _programme = TextEditingController(
    text: widget.profile?.field('programme'),
  );
  late final _phone = TextEditingController(
    text: widget.profile?.field('phone'),
  );
  bool _busy = false;
  String? _error;
  bool get _creating => widget.profile == null;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _email,
      _id,
      _faculty,
      _programme,
      _phone,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final fields = {
      'full_name': _name.text.trim(),
      'faculty': _faculty.text.trim(),
      'programme': _programme.text.trim(),
      'phone': _phone.text.trim(),
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_creating) {
        await widget.service.invite({
          ...fields,
          'role': _role,
          'email': _email.text.trim(),
          'institutional_id': _id.text.trim(),
        });
      } else {
        await widget.service.updateAccount(widget.profile!.id, fields);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_creating ? 'Invitation sent.' : 'Account updated.'),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = accountError(error, 'Could not save the account.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller,
    int limit, {
    bool locked = false,
    TextInputType? keyboard,
    FormFieldValidator<String>? validator,
  }) => TextFormField(
    controller: controller,
    readOnly: locked,
    enabled: !_busy,
    maxLength: limit,
    decoration: InputDecoration(labelText: label, counterText: ''),
    keyboardType: keyboard,
    validator: locked ? null : validator ?? requiredText,
  );

  @override
  Widget build(BuildContext context) => AccountPage(
    title: _creating ? 'Invite user' : 'Account details',
    children: [
      if (_creating)
        const Text('An invitation code will be sent to the university email.'),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (_creating)
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Role'),
                validator: (value) => value == null ? 'Choose a role.' : null,
                items: const [
                  DropdownMenuItem(value: 'student', child: Text('Student')),
                  DropdownMenuItem(value: 'staff', child: Text('Staff')),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _role = value ?? _role),
              )
            else
              Text(
                'Role: $_role · ${widget.profile!.active ? 'Active' : 'Blocked'}',
              ),
            _field(
              'Email',
              _email,
              254,
              locked: !_creating,
              keyboard: TextInputType.emailAddress,
              validator: universityEmail,
            ),
            _field(
              'User ID',
              _id,
              40,
              locked: !_creating,
              validator: (value) =>
                  RegExp(
                    r'^[a-zA-Z0-9][a-zA-Z0-9-]{0,39}$',
                  ).hasMatch((value ?? '').trim())
                  ? null
                  : 'Use the assigned ID with letters, numbers or hyphens.',
            ),
            _field('Name', _name, 120),
            _field('Faculty', _faculty, 120),
            if (_role == 'student') _field('Programme', _programme, 120),
            _field(
              'Phone (optional)',
              _phone,
              32,
              keyboard: TextInputType.phone,
              validator: phoneNumber,
            ),
            if (_error != null) Text(_error!),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(
                _busy
                    ? 'Please wait…'
                    : _creating
                    ? 'Send invitation'
                    : 'Save changes',
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
