import 'package:flutter/material.dart';

import 'account_service.dart';
import 'account_widgets.dart';

Future<void> openChangePassword(
  BuildContext context,
  AccountService service,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => _ChangePassword(service: service)),
);

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.service, required this.profile});
  final AccountService service;
  final AccountProfile profile;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late AccountProfile _profile = widget.profile;

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<AccountProfile>(
      MaterialPageRoute(
        builder: (_) =>
            _EditProfile(service: widget.service, profile: _profile),
      ),
    );
    if (mounted && updated != null) setState(() => _profile = updated);
  }

  @override
  Widget build(BuildContext context) {
    final fields = {
      'Institutional ID': _profile.institutionId,
      'University email': _profile.email,
      'Role': _profile.role,
      if (!_profile.isAdmin) ...{
        'Faculty': _profile.field('faculty'),
        if (_profile.role == 'student')
          'Programme': _profile.field('programme'),
        'Date of birth': _profile.field('date_of_birth'),
        'Phone': _profile.field('phone'),
        'Address': _profile.field('address'),
      },
    };
    return AccountPage(
      title: 'My profile',
      children: [
        Text(_profile.name, style: Theme.of(context).textTheme.headlineSmall),
        Card(
          child: Column(
            children: [
              for (final field in fields.entries)
                ListTile(
                  title: Text(field.key),
                  subtitle: Text(field.value.isEmpty ? '—' : field.value),
                ),
            ],
          ),
        ),
        if (!_profile.isAdmin)
          FilledButton(onPressed: _edit, child: const Text('Edit profile')),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => _ChangePassword(service: widget.service),
            ),
          ),
          child: const Text('Change password'),
        ),
      ],
    );
  }
}

class _EditProfile extends StatefulWidget {
  const _EditProfile({required this.service, required this.profile});
  final AccountService service;
  final AccountProfile profile;
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late final _phone = TextEditingController(
    text: widget.profile.field('phone'),
  );
  late final _address = TextEditingController(
    text: widget.profile.field('address'),
  );
  late DateTime? _birth = DateTime.tryParse(
    widget.profile.field('date_of_birth'),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final earliest = DateTime(1900);
    final fallback = DateTime(today.year - 20);
    final current = _birth ?? fallback;
    final value = await showDatePicker(
      context: context,
      firstDate: earliest,
      lastDate: today,
      initialDate: current.isBefore(earliest) || current.isAfter(today)
          ? fallback
          : current,
    );
    if (mounted && value != null) setState(() => _birth = value);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final date = _birth?.toIso8601String().split('T').first;
    final fields = {
      'display_name': _name.text.trim(),
      'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
      'date_of_birth': date,
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.updateOwnProfile(widget.profile.id, fields);
      if (mounted) {
        Navigator.pop(
          context,
          AccountProfile({...widget.profile.values, ...fields}),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = accountError(error, 'Could not save your profile.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccountPage(
    title: 'Edit profile',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextFormField(
              controller: _name,
              maxLength: 120,
              validator: requiredText,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextFormField(
              controller: _phone,
              maxLength: 32,
              keyboardType: TextInputType.phone,
              validator: phoneNumber,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            TextFormField(
              controller: _address,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            ListTile(
              title: const Text('Date of birth'),
              subtitle: Text(
                _birth == null
                    ? 'Choose a date'
                    : MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(_birth!),
              ),
              onTap: _busy ? null : _pickBirthDate,
              trailing: _birth == null
                  ? const Icon(Icons.calendar_today_outlined)
                  : IconButton(
                      tooltip: 'Clear date of birth',
                      onPressed: _busy
                          ? null
                          : () => setState(() => _birth = null),
                      icon: const Icon(Icons.clear),
                    ),
            ),
            if (_error != null) Text(_error!),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : 'Save changes'),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ChangePassword extends StatefulWidget {
  const _ChangePassword({required this.service});
  final AccountService service;
  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.changePassword(_current.text, _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Password updated.')));
      Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = accountError(error, 'Could not update your password.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccountPage(
    title: 'Change password',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            PasswordField(
              controller: _current,
              label: 'Current password',
              validator: requiredText,
            ),
            PasswordField(
              controller: _password,
              label: 'New password',
              validator: newPassword,
            ),
            PasswordField(
              controller: _confirm,
              label: 'Confirm new password',
              validator: (value) =>
                  value == _password.text ? null : 'Passwords do not match.',
            ),
            if (_error != null) Text(_error!),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Updating…' : 'Update password'),
            ),
          ],
        ),
      ),
    ],
  );
}
