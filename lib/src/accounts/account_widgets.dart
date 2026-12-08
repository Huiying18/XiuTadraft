import 'package:flutter/material.dart';

String? requiredText(String? value) =>
    (value ?? '').trim().isEmpty ? 'Required' : null;

String? universityEmail(String? value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((value ?? '').trim())
    ? null
    : 'Enter a valid university email.';

String? loginIdentifier(String? value) {
  final identifier = (value ?? '').trim();
  if (identifier.contains('@')) return universityEmail(identifier);
  return RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,39}$').hasMatch(identifier)
      ? null
      : 'Enter a valid Login ID.';
}

String? phoneNumber(String? value) {
  final phone = (value ?? '').trim();
  return phone.isEmpty || RegExp(r'^[+\d() .-]{5,32}$').hasMatch(phone)
      ? null
      : 'Enter a valid phone number.';
}

String? newPassword(String? value) =>
    (value ?? '').length < 10 ? 'Use at least 10 characters.' : null;

String displayBirthDate(String value) {
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
  });
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final child in children)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: child,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class XiuTaLogo extends StatelessWidget {
  const XiuTaLogo({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: XiuTaPageLogo());
}

class XiuTaPageLogo extends StatelessWidget {
  const XiuTaPageLogo({super.key});

  static const width = 96.0;
  static const height = 44.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: Image.asset(
      'assets/xiuta_logo_login.png',
      fit: BoxFit.contain,
      semanticLabel: 'XiuTa',
    ),
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    validator: widget.validator,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: widget.label,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );
}
