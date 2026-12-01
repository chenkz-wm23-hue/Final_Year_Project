import 'package:supabase_flutter/supabase_flutter.dart';

import 'authentication.dart';

class SupabaseAuthentication implements Authentication {
  SupabaseAuthentication(this.client);
  final SupabaseClient client;
  bool registrationRequiresLogin = false;
  bool confirmationRequired = false;
  @override
  Future<void> signIn(String email, String password) async {
    registrationRequiresLogin = false;
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<void> register(String name, String email, String password) async {
    registrationRequiresLogin = true;
    final result = await client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': name.trim(), 'onboarding_required': true},
    );
    confirmationRequired = result.session == null;
    // Even projects with auto-confirm enabled must return to explicit Login.
    if (result.session != null) await signOut();
  }

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);

  @override
  Future<void> deleteAccount(String password) async {
    final userId = client.auth.currentUser?.id;
    const signInAgain = 'Please sign in again before deleting your account.';
    if (userId == null) throw const AuthException(signInAgain);

    try {
      final result = await client.functions
          .invoke('delete-account', body: {'password': password})
          .timeout(const Duration(seconds: 90));
      if (result.data case {'deleted': true}) {
        if (client.auth.currentUser?.id == userId) await signOut();
      } else {
        throw const AuthException('Could not verify the account was deleted.');
      }
    } on FunctionException catch (error) {
      throw AuthException(switch (error.status) {
        401 => signInAgain,
        403 => 'Incorrect password. Please try again.',
        409 =>
          'Account deletion is already in progress. Please try again later.',
        429 => 'Too many attempts. Please wait before trying again.',
        _ => 'Could not delete your account. Please try again.',
      });
    }
  }
}
