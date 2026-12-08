import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../drafts.dart';

class AccountProfile {
  const AccountProfile(this.values);

  final Map<String, dynamic> values;
  String get id => values['id'] as String;
  String get role => values['role'] as String;
  bool get active => values['is_active'] == true;
  bool get isAdmin => role == 'admin';
  String get name {
    final fullName = field('full_name');
    return fullName.isEmpty ? field('display_name') : fullName;
  }

  String get email => field('email');
  String get institutionId => field('institutional_id');
  String get avatarPath => field('avatar_path');
  String field(String key) => values[key] as String? ?? '';
}

class AccountService {
  const AccountService(this.client);

  final SupabaseClient client;
  GoTrueClient get auth => client.auth;

  Future<AccountProfile?> currentProfile() async {
    final id = auth.currentUser?.id;
    if (id == null) return null;
    final local = DraftStore(ownerId: id);
    try {
      final row = await client
          .from('profiles')
          .select()
          .eq('id', id)
          .maybeSingle();
      if (row == null) return null;
      try {
        await local.cacheJson('account_profile', row);
      } catch (_) {
        // The account still works online if local storage is unavailable.
      }
      return AccountProfile(row);
    } catch (_) {
      try {
        final cached = await local.readCachedJson('account_profile');
        if (cached is Map) {
          final profile = AccountProfile(Map<String, dynamic>.from(cached));
          // Admin operations must always validate against Supabase.
          if (!profile.isAdmin) return profile;
        }
      } catch (_) {
        // Report the original profile-load error below.
      }
      rethrow;
    }
  }

  Future<void> signIn(String identifier, String password) async {
    final value = identifier.trim();
    if (value.contains('@')) {
      await auth.signInWithPassword(email: value, password: password);
      return;
    }

    final response = await client.functions.invoke(
      'sign-in-with-id',
      body: {'student_id': value.toUpperCase(), 'password': password},
    );
    final session = response.data;
    if (session is! Map ||
        session['access_token'] is! String ||
        session['refresh_token'] is! String) {
      throw StateError('Invalid sign-in response.');
    }
    await auth.setSession(
      session['refresh_token'] as String,
      accessToken: session['access_token'] as String,
    );
  }

  Future<void> requestRecovery(String email) async {
    await auth.resetPasswordForEmail(
      email,
      redirectTo: 'xiuta://auth-callback',
    );
  }

  Future<void> verifyCode(
    String email,
    String code, {
    required bool invite,
  }) async {
    final response = await auth.verifyOTP(
      email: email,
      token: code,
      type: invite ? OtpType.invite : OtpType.recovery,
    );
    if (response.session == null) throw StateError('No verified session');
  }

  Future<void> setPassword(String password) async {
    await auth.updateUser(UserAttributes(password: password));
  }

  Future<void> changePassword(String current, String replacement) async {
    final email = auth.currentUser?.email;
    if (email == null) throw StateError('No active account');
    await signIn(email, current);
    await setPassword(replacement);
  }

  Future<void> signOut() => auth.signOut(scope: SignOutScope.local);

  Future<void> updateOwnProfile(String id, Map<String, dynamic> fields) async {
    try {
      await client
          .from('profiles')
          .update(fields)
          .eq('id', id)
          .select('id')
          .single();
      await _updateCachedProfile(id, fields);
    } on PostgrestException catch (error) {
      final missingFullName =
          error.code == '42703' ||
          (error.code == 'PGRST204' &&
              error.message.toLowerCase().contains('full_name'));
      if (!missingFullName || !fields.containsKey('full_name')) rethrow;

      // Keep profile editing available until the deployed DB migration is applied.
      final legacyFields = Map<String, dynamic>.from(fields)
        ..['display_name'] = fields['full_name']
        ..remove('full_name');
      await client
          .from('profiles')
          .update(legacyFields)
          .eq('id', id)
          .select('id')
          .single();
      await _updateCachedProfile(id, fields);
    }
  }

  Future<void> _updateCachedProfile(
    String id,
    Map<String, dynamic> fields,
  ) async {
    try {
      final local = DraftStore(ownerId: id);
      final cached = await local.readCachedJson('account_profile');
      if (cached is Map) {
        await local.cacheJson('account_profile', {
          ...Map<String, dynamic>.from(cached),
          ...fields,
        });
      }
    } catch (_) {
      // Profile updates are already stored remotely.
    }
  }

  Future<List<AccountProfile>> accounts(
    String search,
    String? role,
    int offset,
  ) async {
    final rows = await client.rpc<List<dynamic>>(
      'admin_search_accounts',
      params: {'query_text': search, 'filter_role': role, 'page_start': offset},
    );
    return rows
        .map((row) => AccountProfile(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> invite(Map<String, String> fields) async {
    await client.functions.invoke('invite-account', body: fields);
  }

  Future<void> updateAccount(String id, Map<String, String> fields) async {
    await client.rpc<dynamic>(
      'admin_edit_account',
      params: {
        'target_id': id,
        'new_name': fields['full_name'],
        'new_faculty': fields['faculty'],
        'new_programme': fields['programme'],
        'new_phone': fields['phone'],
      },
    );
  }

  Future<void> setActive(String id, bool active) async {
    await client.rpc<dynamic>(
      'admin_set_account_active',
      params: {'target_id': id, 'active': active},
    );
  }
}

String accountError(Object error, String fallback) {
  if (error is PostgrestException && error.message.isNotEmpty) {
    return error.message;
  }
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map && details['message'] is String) {
      return details['message'] as String;
    }
  }
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'Check your Login ID or email and password.',
      'otp_expired' => 'That code has expired or is invalid.',
      'weak_password' => 'Choose a stronger password.',
      'same_password' =>
        'Choose a password different from your current password.',
      'over_email_send_rate_limit' || 'over_request_rate_limit' =>
        'Too many requests. Wait a moment and try again.',
      _ => fallback,
    };
  }
  return fallback;
}
