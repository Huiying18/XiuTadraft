import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account_service.dart';
import 'account_widgets.dart';

enum _SignInMode { login, recovery, invite }

class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.service,
    required this.onAuthenticated,
    this.recoveryEmail,
  });

  final AccountService service;
  final VoidCallback onAuthenticated;
  final String? recoveryEmail;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  _SignInMode _mode = _SignInMode.login;
  bool _busy = false;
  bool _passwordHidden = true;
  late bool _codeRequested;
  late bool _verified;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _email.text = widget.recoveryEmail ?? '';
    _mode = widget.recoveryEmail == null
        ? _SignInMode.login
        : _SignInMode.recovery;
    _codeRequested = widget.recoveryEmail != null;
    _verified = widget.recoveryEmail != null;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _code.dispose();
    super.dispose();
  }

  void _switch(_SignInMode mode) {
    _form.currentState?.reset();
    setState(() {
      _mode = mode;
      _codeRequested = false;
      _feedback = null;
      _password.clear();
      _confirm.clear();
      _code.clear();
    });
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final email = _email.text.trim();
    try {
      if (_mode == _SignInMode.login) {
        await widget.service.signIn(email, _password.text);
        if (mounted) widget.onAuthenticated();
      } else if (_mode == _SignInMode.recovery && !_codeRequested) {
        try {
          await widget.service.requestRecovery(email);
        } catch (_) {
          // Keep the response identical for registered and unregistered addresses.
        }
        if (mounted) {
          setState(() {
            _codeRequested = true;
            _feedback =
                'If an account exists, a verification code will be emailed to it.';
          });
        }
      } else if (!_verified) {
        await widget.service.verifyCode(
          email,
          _code.text.trim(),
          invite: _mode == _SignInMode.invite,
        );
        if (mounted) setState(() => _verified = true);
      } else {
        await widget.service.setPassword(_password.text);
        if (mounted) widget.onAuthenticated();
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _feedback = accountError(
            error,
            'Could not complete this step. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelSetup() async {
    setState(() => _busy = true);
    try {
      await widget.service.signOut();
      if (mounted) {
        _verified = false;
        _switch(_SignInMode.login);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _feedback = 'Could not end the session. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final login = _mode == _SignInMode.login;
    final recoveryStart = _mode == _SignInMode.recovery && !_codeRequested;
    if (login) return _buildDesignedLogin(context);

    final title = switch (_mode) {
      _SignInMode.login => 'Sign in',
      _SignInMode.recovery => 'Reset password',
      _SignInMode.invite => 'Accept invitation',
    };
    return AccountPage(
      title: '',
      children: [
        const XiuTaLogo(),
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        if (login) const Text('Sign in with your university email.'),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (!_verified)
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'University email',
                  ),
                  validator: universityEmail,
                ),
              if (!login && !recoveryStart && !_verified)
                TextFormField(
                  controller: _code,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  decoration: const InputDecoration(
                    labelText: 'Email verification code',
                  ),
                  validator: (value) =>
                      value?.length == 6 ? null : 'Enter the six-digit code.',
                ),
              if (login || _verified)
                PasswordField(
                  controller: _password,
                  label: login ? 'Password' : 'New password',
                  validator: login ? requiredText : newPassword,
                ),
              if (_verified)
                PasswordField(
                  controller: _confirm,
                  label: 'Confirm new password',
                  validator: (value) => value == _password.text
                      ? null
                      : 'Passwords do not match.',
                ),
              if (_feedback != null) Text(_feedback!),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(
                  _busy
                      ? 'Please wait…'
                      : login
                      ? 'Sign in'
                      : _verified
                      ? 'Set password'
                      : recoveryStart
                      ? 'Send verification code'
                      : 'Verify code',
                ),
              ),
              if (login) ...[
                TextButton(
                  onPressed: _busy ? null : () => _switch(_SignInMode.recovery),
                  child: const Text('Forgot password?'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _switch(_SignInMode.invite),
                  child: const Text('I have an invitation code'),
                ),
              ] else ...[
                TextButton(
                  onPressed: _busy
                      ? null
                      : _verified
                      ? _cancelSetup
                      : () => _switch(_SignInMode.login),
                  child: const Text('Back to sign in'),
                ),
                if (_mode == _SignInMode.recovery && !_verified)
                  TextButton(
                    onPressed: _busy ? null : () => _switch(_SignInMode.invite),
                    child: const Text('I have an invitation code'),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesignedLogin(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFFF8FC),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 40,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 80),
                    SizedBox(
                      height: 190,
                      child: Center(
                        child: Image.asset(
                          'assets/xiuta_logo_login.png',
                          width: 240,
                          height: 160,
                          fit: BoxFit.contain,
                          semanticLabel: 'XiuTa',
                        ),
                      ),
                    ),
                    const SizedBox(height: 50),
                    Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _email,
                            enabled: !_busy,
                            keyboardType: TextInputType.text,
                            autofillHints: const [AutofillHints.username],
                            validator: loginIdentifier,
                            decoration: _loginInputDecoration(
                              hint: 'Login ID',
                              icon: Icons.person_outline,
                            ),
                          ),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _password,
                            enabled: !_busy,
                            obscureText: _passwordHidden,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [AutofillHints.password],
                            validator: requiredText,
                            onFieldSubmitted: (_) => _submit(),
                            decoration:
                                _loginInputDecoration(
                                  hint: 'Password',
                                  icon: Icons.lock_outline,
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    tooltip: _passwordHidden
                                        ? 'Show password'
                                        : 'Hide password',
                                    onPressed: () => setState(
                                      () => _passwordHidden = !_passwordHidden,
                                    ),
                                    icon: Icon(
                                      _passwordHidden
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 20,
                                      color: const Color(0xFF9E929A),
                                    ),
                                  ),
                                ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _switch(_SignInMode.recovery),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFD46F9D),
                                padding: const EdgeInsets.only(
                                  top: 5,
                                  bottom: 12,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Forget Password?',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(height: 40),
                          if (_feedback != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              _feedback!,
                              style: const TextStyle(color: Color(0xFF9C315D)),
                            ),
                            const SizedBox(height: 8),
                          ],
                          SizedBox(
                            height: 54,
                            child: FilledButton(
                              onPressed: _busy ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFE583B1),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: const Color(
                                  0xFFE8A6C3,
                                ),
                                shape: const StadiumBorder(),
                                elevation: 0,
                              ),
                              child: _busy
                                  ? const SizedBox.square(
                                      dimension: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Login',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        SizedBox(width: 10),
                                        Icon(Icons.arrow_forward, size: 20),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 88),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  InputDecoration _loginInputDecoration({
    required String hint,
    required IconData icon,
  }) {
    const outline = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(28)),
      borderSide: BorderSide(color: Color(0xFFF0D8E3), width: 1),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFFAAA0A7), fontSize: 14),
      filled: true,
      fillColor: const Color(0xFFFFF3F8),
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      prefixIcon: Icon(icon, size: 19, color: const Color(0xFF786D75)),
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: Color(0xFFE583B1), width: 1.4),
      ),
      errorBorder: outline.copyWith(
        borderSide: const BorderSide(color: Color(0xFFC84E78)),
      ),
      focusedErrorBorder: outline.copyWith(
        borderSide: const BorderSide(color: Color(0xFFC84E78), width: 1.4),
      ),
    );
  }
}
