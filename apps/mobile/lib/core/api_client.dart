import 'dart:io' show Platform;
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _defaultBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8000',
);

final apiClientProvider = Provider<ComparaApiClient>((ref) {
  return ComparaApiClient(baseUrl: _defaultBaseUrl);
});

class ComparaApiClient {
  ComparaApiClient({required String baseUrl})
      : dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );

  final Dio dio;
  String? _token;

  Future<String> _getOrCreateFingerprint(SharedPreferences prefs) async {
    var fingerprint = prefs.getString('device_fingerprint');
    if (fingerprint == null || fingerprint.isEmpty) {
      final rand = Random.secure().nextInt(99999999);
      fingerprint = 'cf-${DateTime.now().millisecondsSinceEpoch}-$rand';
      await prefs.setString('device_fingerprint', fingerprint);
    }
    return fingerprint;
  }

  String _currentPlatform() => (!kIsWeb && Platform.isIOS) ? 'ios' : 'android';

  Future<void> ensureGuestSession() async {
    if (_token != null) return;
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('guest_access_token');
    if (savedToken != null && savedToken.isNotEmpty) {
      _token = savedToken;
      dio.options.headers['Authorization'] = 'Bearer $savedToken';
      return;
    }

    final fingerprint = await _getOrCreateFingerprint(prefs);
    final response = await dio.post<Map<String, dynamic>>(
      '/v1/auth/guest',
      data: {'device_fingerprint': fingerprint, 'platform': _currentPlatform()},
    );
    final token = response.data!['access_token'] as String;
    _token = token;
    dio.options.headers['Authorization'] = 'Bearer $token';
    await prefs.setString('guest_access_token', token);
    final isGuest = response.data!['is_guest'] as bool? ?? true;
    await prefs.setBool('is_registered_user', !isGuest);
  }

  Future<bool> isRegisteredUser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('is_registered_user') ?? false;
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('guest_access_token', token);
    await prefs.setBool('is_registered_user', true);
    await prefs.setString('user_email', email.trim());
  }

  Future<void> loginAccount({
    required String email,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final fingerprint = await _getOrCreateFingerprint(prefs);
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
    await prefs.setString('guest_access_token', token);
    await prefs.setBool('is_registered_user', true);
    await prefs.setString('user_email', email.trim());
  }

  Future<void> registerPushToken(String pushToken) async {
    await ensureGuestSession();
    final prefs = await SharedPreferences.getInstance();
    final fingerprint = await _getOrCreateFingerprint(prefs);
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('guest_access_token');
    await prefs.remove('is_registered_user');
    await prefs.remove('user_email');
  }
}
