import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/json_util.dart';
import '../models/user.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._api, this._prefs);

  final ApiClient _api;
  final SharedPreferences _prefs;
  static const _userKey = 'session_user';

  AppUser? user;
  bool ready = false;

  /// Au démarrage : utilisateur en cache, puis vérification auprès du serveur.
  /// Hors-ligne, on garde l'utilisateur en cache.
  Future<void> restore() async {
    final cached = _prefs.getString(_userKey);
    if (cached != null) {
      try {
        user = AppUser.fromJson(asMap(jsonDecode(cached)));
      } catch (_) {}
    }
    if (user != null) {
      try {
        final me = AppUser.fromJson(asMap(await _api.get('/api/auth/me')));
        user = me.withEmail(user?.email ?? '');
        await _persist();
      } on ApiException catch (e) {
        if (e.isUnauthorized) await _clear();
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final res = asMap(await _api.post('/api/auth/login', body: {
      'email': email.trim(),
      'password': password,
    }));
    user = AppUser.fromJson(res);
    await _persist();
    notifyListeners();
  }

  /// Inscription : un e-mail de vérification est envoyé (le compte ne peut
  /// pas se connecter avant).
  Future<void> register({
    required String name,
    required String email,
    required String password,
    required Role role,
  }) async {
    await _api.post('/api/auth/register', body: {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
      'role': role.code,
    });
  }

  /// Vérifie l'e-mail avec le jeton reçu ; connecte l'utilisateur.
  Future<void> verifyEmail(String token) async {
    final res = asMap(await _api.post('/api/auth/verify-email', body: {'token': token.trim()}));
    user = AppUser.fromJson(res);
    await _persist();
    notifyListeners();
  }

  Future<void> forgotPassword(String email) =>
      _api.post('/api/auth/forgot-password', body: {'email': email.trim()});

  Future<void> resetPassword(String token, String password) async {
    final res = asMap(await _api.post('/api/auth/reset-password', body: {
      'token': token.trim(),
      'password': password,
    }));
    user = AppUser.fromJson(res);
    await _persist();
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await _api.post('/api/auth/logout');
    } catch (_) {}
    await _clear();
    notifyListeners();
  }

  Future<void> _persist() async {
    if (user != null) await _prefs.setString(_userKey, jsonEncode(user!.toJson()));
  }

  Future<void> _clear() async {
    user = null;
    await _prefs.remove(_userKey);
    await _api.clearSession();
  }
}

/// Même règle que lib/password.ts (validatePasswordStrength).
String? passwordError(String p) {
  if (p.length < 8) return 'Au moins 8 caractères.';
  if (!RegExp(r'[A-Z]').hasMatch(p)) return 'Au moins une majuscule.';
  if (!RegExp(r'[0-9]').hasMatch(p)) return 'Au moins un chiffre.';
  return null;
}
