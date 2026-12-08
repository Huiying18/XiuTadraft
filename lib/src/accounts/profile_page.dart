import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_service.dart';
import 'account_widgets.dart';

Future<void> openChangePassword(BuildContext context, AccountService service) =>
    Navigator.of(context).push<void>(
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
      'User ID': _profile.institutionId,
      'Email': _profile.email,
      'Campus': 'Kuala Lumpur Campus',
      'Role': _profile.role,
      if (!_profile.isAdmin) ...{
        'Faculty': _profile.field('faculty'),
        if (_profile.role == 'student')
          'Programme': _profile.field('programme'),
        'Date of birth': displayBirthDate(_profile.field('date_of_birth')),
        'Phone': _profile.field('phone'),
        'Address': _profile.field('address'),
      },
    };
    return AccountPage(
      title: 'My profile',
      children: [
        Center(
          child: _ProfilePhoto(
            service: widget.service,
            path: _profile.avatarPath,
            size: 104,
          ),
        ),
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
  late final _phone = TextEditingController(
    text: widget.profile.field('phone'),
  );
  late final _address = TextEditingController(
    text: widget.profile.field('address'),
  );
  bool _busy = false;
  String? _error;
  Uint8List? _photoBytes;
  String? _photoMime;
  String? _photoExtension;

  @override
  void dispose() {
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final Map<String, dynamic> fields = {
      'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? avatarPath;
      if (_photoBytes != null) {
        avatarPath = '${widget.profile.id}/avatar.$_photoExtension';
        await widget.service.client.storage
            .from('profile-photos')
            .uploadBinary(
              avatarPath,
              _photoBytes!,
              fileOptions: FileOptions(contentType: _photoMime!, upsert: true),
            );
        fields['avatar_path'] = avatarPath;
      }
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

  Future<void> _choosePhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (!mounted || file == null) return;
      final mime = file.mimeType?.toLowerCase() ?? 'image/jpeg';
      const extensions = {
        'image/jpeg': 'jpg',
        'image/png': 'png',
        'image/webp': 'webp',
      };
      final extension = extensions[mime];
      if (extension == null) {
        setState(() => _error = 'Choose a JPEG, PNG, or WebP photo.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() => _error = 'Choose a photo smaller than 5 MB.');
        return;
      }
      setState(() {
        _photoBytes = bytes;
        _photoMime = mime;
        _photoExtension = extension;
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = accountError(error, 'Could not open your photos.'),
        );
      }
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
            Center(
              child: Column(
                children: [
                  _ProfilePhoto(
                    service: widget.service,
                    path: widget.profile.avatarPath,
                    size: 112,
                    bytes: _photoBytes,
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _choosePhoto,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Choose profile photo'),
                  ),
                  Text(
                    'Photo uploads when you save changes (max 5 MB).',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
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

class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto({
    required this.service,
    required this.path,
    required this.size,
    this.bytes,
  });
  final AccountService service;
  final String path;
  final double size;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final image = bytes;
    if (image != null) {
      return CircleAvatar(
        radius: size / 2,
        backgroundImage: MemoryImage(image),
      );
    }
    if (path.isEmpty) {
      return CircleAvatar(
        radius: size / 2,
        child: Icon(Icons.person_outline, size: size * 0.55),
      );
    }
    return FutureBuilder<String>(
      future: service.client.storage
          .from('profile-photos')
          .createSignedUrl(path, 3600),
      builder: (context, snapshot) => CircleAvatar(
        radius: size / 2,
        backgroundImage: snapshot.hasData ? NetworkImage(snapshot.data!) : null,
        child: snapshot.hasData
            ? null
            : Icon(Icons.person_outline, size: size * 0.55),
      ),
    );
  }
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
