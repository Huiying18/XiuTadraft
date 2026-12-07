import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/accounts/account_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  final project = Uri.tryParse(url);
  if (project == null ||
      project.scheme != 'https' ||
      !project.hasAuthority ||
      !_isPublicKey(key) ||
      project.userInfo.isNotEmpty) {
    runApp(const XiuTaApp());
    return;
  }
  try {
    final supabase = await Supabase.initialize(
      url: url,
      publishableKey: key,
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: true,
        detectSessionInUriPredicate: _isXiuTaCallback,
      ),
    );
    runApp(XiuTaApp(accounts: AccountService(supabase.client)));
  } catch (_) {
    runApp(
      const XiuTaApp(
        setupError:
            'Could not initialize Supabase. Check the project configuration.',
      ),
    );
  }
}

bool _isPublicKey(String key) {
  if (key.startsWith('sb_publishable_')) return true;
  final parts = key.split('.');
  if (parts.length != 3) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map && payload['role'] == 'anon';
  } on FormatException {
    return false;
  }
}

bool _isXiuTaCallback(Uri uri) =>
    uri.scheme == 'xiuta' && uri.host == 'auth-callback';
