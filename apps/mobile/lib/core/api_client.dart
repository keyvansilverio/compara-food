import 'dart:io' show Platform;
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session_storage.dart';

const String _defaultBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8000',
);

/// Valida a URL base da API garantindo HTTPS em builds de produção (`kReleaseMode`).
String validateApiBaseUrl(String baseUrl, {bool isRelease = kReleaseMode}) {
  final parsed = Uri.tryParse(baseUrl.trim());
  if (parsed == null || parsed.host.isEmpty) {
    throw ArgumentError('API_BASE_URL inválida.');
  }
  final scheme = parsed.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    throw ArgumentError('API_BASE_URL deve usar esquema HTTP ou HTTPS.');
  }
  final isLocalHost = parsed.host == 'localhost' || parsed.host == '127.0.0.1';
  if (isRelease && scheme != 'https' && !isLocalHost) {
    throw StateError('Builds de produção exigem HTTPS para comunicação com a API.');
  }
  return baseUrl.trim();
}

final apiClientProvider = Provider<ComparaApiClient>((ref) {
  return ComparaApiClient(baseUrl: _defaultBaseUrl);
});

class ComparaApiClient {
  ComparaApiClient({
    required String baseUrl,
    SessionStorage? storage,
    bool? enforceReleaseHttps,
  })  : _storage = storage ?? FlutterSessionStorage(),
        dio = Dio(
          BaseOptions(
            baseUrl: validateApiBaseUrl(
              baseUrl,
              isRelease: enforceReleaseHttps ?? kReleaseMode,
            ),
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 10),
          ),
        ) {
    _installAuthInterceptor();
  }

  static const _keyAccessToken = 'guest_access_token';
  static const _keyFingerprint = 'device_fingerprint';
  static const _keyRegistered = 'is_registered_user';
  static const _keyUserEmail = 'user_email';

  final Dio dio;
  final SessionStorage _storage;
  String? _token;
  Future<void>? _pendingGuestAuth;

  void _installAuthInterceptor() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (err, handler) async {
          final status = err.response?.statusCode;
          final path = err.requestOptions.path;
          final alreadyRetried = err.requestOptions.extra['retried_auth'] == true;
          if (status == 401 && !alreadyRetried && !path.startsWith('/v1/auth/')) {
            try {
              await _clearExpiredToken();
              await ensureGuestSession();
              final retryOptions = err.requestOptions;
              retryOptions.extra['retried_auth'] = true;
              if (_token != null) {
                retryOptions.headers['Authorization'] = 'Bearer $_token';
              }
              final response = await dio.fetch<dynamic>(retryOptions);
              return handler.resolve(response);
            } catch (_) {
              return handler.next(err);
            }
          }
          return handler.next(err);
        },
      ),
    );
  }

  Future<void> _clearExpiredToken() async {
    _token = null;
    dio.options.headers.remove('Authorization');
    await _storage.deleteSecure(_keyAccessToken);
    await _storage.writeBool(_keyRegistered, false);
  }

  Future<String> _getOrCreateFingerprint() async {
    var fingerprint = await _storage.readSecure(_keyFingerprint);
    if (fingerprint == null || fingerprint.isEmpty) {
      final rand = Random.secure().nextInt(99999999);
      fingerprint = 'cf-${DateTime.now().millisecondsSinceEpoch}-$rand';
      await _storage.writeSecure(_keyFingerprint, fingerprint);
    }
    // Remove resquícios em texto puro de versões anteriores.
    await _storage.removeLegacyPref(_keyFingerprint);
    return fingerprint;
  }

  String _currentPlatform() => (!kIsWeb && Platform.isIOS) ? 'ios' : 'android';

  Future<void> ensureGuestSession() async {
    if (_token != null && _token!.isNotEmpty) return;
    if (_pendingGuestAuth != null) return _pendingGuestAuth!;

    final future = _performEnsureGuestSession();
    _pendingGuestAuth = future;
    try {
      await future;
    } finally {
      _pendingGuestAuth = null;
    }
  }

  Future<void> _performEnsureGuestSession() async {
    final savedToken = await _storage.readSecure(_keyAccessToken);
    await _storage.removeLegacyPref(_keyAccessToken);
    if (savedToken != null && savedToken.isNotEmpty) {
      _token = savedToken;
      dio.options.headers['Authorization'] = 'Bearer $savedToken';
      return;
    }

    final fingerprint = await _getOrCreateFingerprint();
    final response = await dio.post<Map<String, dynamic>>(
      '/v1/auth/guest',
      data: {'device_fingerprint': fingerprint, 'platform': _currentPlatform()},
    );
    final token = response.data!['access_token'] as String;
    _token = token;
    dio.options.headers['Authorization'] = 'Bearer $token';
    await _storage.writeSecure(_keyAccessToken, token);
    final isGuest = response.data!['is_guest'] as bool? ?? true;
    await _storage.writeBool(_keyRegistered, !isGuest);
  }

  Future<bool> isRegisteredUser() async {
    return (await _storage.readBool(_keyRegistered)) ?? false;
  }

  Future<String?> savedEmail() async {
    await _storage.removeLegacyPref(_keyUserEmail);
    return _storage.readSecure(_keyUserEmail);
  }

  Future<void> upgradeToAccount({
    required String email,
    required String password,
    String? name,
  }) async {
    await ensureGuestSession();
    final response = await dio.post<Map<String, dynamic>>(
      '/v1/auth/upgrade',
      data: {'email': email, 'password': password, 'name': name},
    );
    final token = response.data!['access_token'] as String;
    _token = token;
    dio.options.headers['Authorization'] = 'Bearer $token';
    await _storage.writeSecure(_keyAccessToken, token);
    await _storage.writeBool(_keyRegistered, true);
    await _storage.writeSecure(_keyUserEmail, email.trim());
    await _storage.removeLegacyPref(_keyUserEmail);
  }

  Future<void> loginAccount({
    required String email,
    required String password,
  }) async {
    final fingerprint = await _getOrCreateFingerprint();
    final response = await dio.post<Map<String, dynamic>>(
      '/v1/auth/login',
      data: {
        'email': email,
        'password': password,
        'device_fingerprint': fingerprint,
      },
    );
    final token = response.data!['access_token'] as String;
    _token = token;
    dio.options.headers['Authorization'] = 'Bearer $token';
    await _storage.writeSecure(_keyAccessToken, token);
    await _storage.writeBool(_keyRegistered, true);
    await _storage.writeSecure(_keyUserEmail, email.trim());
    await _storage.removeLegacyPref(_keyUserEmail);
  }

  Future<void> registerPushToken(String pushToken) async {
    await ensureGuestSession();
    final fingerprint = await _getOrCreateFingerprint();
    await dio.post<void>(
      '/v1/auth/push-token',
      data: {
        'push_token': pushToken,
        'device_fingerprint': fingerprint,
        'platform': _currentPlatform(),
      },
    );
  }

  Future<void> deleteAccount() async {
    await ensureGuestSession();
    await dio.delete<void>('/v1/auth/me');
    _token = null;
    dio.options.headers.remove('Authorization');
    await _storage.deleteSecure(_keyAccessToken);
    await _storage.deleteSecure(_keyUserEmail);
    await _storage.writeBool(_keyRegistered, false);
    await _storage.removeLegacyPref(_keyAccessToken);
    await _storage.removeLegacyPref(_keyUserEmail);
  }
}
