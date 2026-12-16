import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'http_client.dart';

class ApiException implements Exception {
  ApiException(this.message, this.status);
  final String message;

  /// Code HTTP ; 0 = pas de réseau / serveur injoignable.
  final int status;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;

  @override
  String toString() => message;
}

/// Client HTTP : l'API d'origine authentifie par cookies (`access_token`,
/// `refresh_token`). Sur mobile on les stocke et on les renvoie nous-mêmes ;
/// sur le web c'est le navigateur qui s'en charge.
class ApiClient {
  ApiClient(this._prefs, {http.Client? client})
      : _http = client ?? createHttpClient() {
    final raw = _prefs.getString(_cookieKey);
    if (raw != null) {
      try {
        _cookies.addAll(Map<String, String>.from(jsonDecode(raw) as Map));
      } catch (_) {}
    }
  }

  static const _cookieKey = 'auth_cookies';
  static const _baseUrlKey = 'api_base_url';

  final SharedPreferences _prefs;
  final http.Client _http;
  final Map<String, String> _cookies = {};

  String get baseUrl =>
      _prefs.getString(_baseUrlKey) ?? AppConfig.defaultApiBaseUrl;

  Future<void> setBaseUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    await _prefs.setString(_baseUrlKey, clean);
  }

  bool get hasSession => kIsWeb || _cookies.containsKey('refresh_token');

  Uri _uri(String path, Map<String, String>? query) {
    final base = Uri.parse(baseUrl);
    final prefix = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(
      path: '$prefix$path',
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      send('GET', path, query: query);
  Future<dynamic> post(String path, {Object? body, Duration? timeout}) =>
      send('POST', path, body: body ?? const {}, timeout: timeout);
  Future<dynamic> put(String path, {Object? body}) =>
      send('PUT', path, body: body ?? const {});
  Future<dynamic> patch(String path, {Object? body}) =>
      send('PATCH', path, body: body ?? const {});
  Future<dynamic> delete(String path) => send('DELETE', path);

  Future<dynamic> send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool allowRefresh = true,
    Duration? timeout,
  }) async {
    final req = http.Request(method, _uri(path, query));
    req.headers['Accept'] = 'application/json';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    if (!kIsWeb && _cookies.isNotEmpty) {
      req.headers['Cookie'] =
          _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }

    http.Response res;
    try {
      final streamed = await _http.send(req).timeout(timeout ?? const Duration(seconds: 25));
      res = await http.Response.fromStream(streamed);
    } catch (_) {
      throw ApiException(
        'Impossible de joindre le serveur. Vérifiez votre connexion.',
        0,
      );
    }

    await _storeCookies(res.headers['set-cookie']);

    if (res.statusCode == 401 &&
        allowRefresh &&
        _canRefresh(path) &&
        await _refresh()) {
      return send(method, path,
          body: body, query: query, allowRefresh: false, timeout: timeout);
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      var message = 'Une erreur est survenue.';
      try {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['error'] != null) {
          message = decoded['error'].toString();
        }
      } catch (_) {}
      throw ApiException(message, res.statusCode);
    }
    if (res.statusCode == 204 || res.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  bool _canRefresh(String path) =>
      !path.startsWith('/api/auth/') || path == '/api/auth/me';

  Future<bool> _refresh() async {
    if (!hasSession) return false;
    try {
      await send('POST', '/api/auth/refresh', body: const {}, allowRefresh: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  static final _cookieRe =
      RegExp(r'(?:^|[,\s])(access_token|refresh_token)=([^;,\s]*)');

  Future<void> _storeCookies(String? header) async {
    if (header == null || header.isEmpty) return;
    var changed = false;
    for (final m in _cookieRe.allMatches(header)) {
      final name = m.group(1)!;
      final value = m.group(2)!;
      if (value.isEmpty) {
        changed = _cookies.remove(name) != null || changed;
      } else {
        _cookies[name] = value;
        changed = true;
      }
    }
    if (changed) await _prefs.setString(_cookieKey, jsonEncode(_cookies));
  }

  Future<void> clearSession() async {
    _cookies.clear();
    await _prefs.remove(_cookieKey);
  }
}
