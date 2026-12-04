import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

typedef UrlLauncherCallback = Future<bool> Function(Uri uri);

/// Exceção lançada quando uma URL externa falha na validação allowlist (OWASP MASVS).
class UnsafeDeepLinkException implements Exception {
  const UnsafeDeepLinkException([
    this.message = 'Link externo bloqueado por não pertencer a uma plataforma confiável.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Validador estrito (allowlist) de deep links e URLs web de fallback.
class DeepLinkValidator {
  static const Map<String, String> platformSchemes = {
    'ifood': 'ifood',
    '99food': 'ninety9food',
    'keeta': 'keeta',
  };

  static const Set<String> allowedAppSchemes = {
    'ifood',
    'ninety9food',
    'keeta',
  };

  static const Map<String, Set<String>> trustedWebDomainsByPlatform = {
    'ifood': {'ifood.com.br'},
    '99food': {'99app.com', '99food.com.br'},
    'keeta': {'mykeeta.com', 'keeta.com'},
  };

  static const Set<String> blockedSchemes = {
    'javascript',
    'file',
    'data',
    'vbscript',
    'about',
    'blob',
    'content',
    'intent',
    'tel',
    'sms',
    'mailto',
    'http',
  };

  static final RegExp _controlCharsRegex = RegExp(r'[\x00-\x1F\x7F\s]');
  static final RegExp _ipv4Regex = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  static bool _hasUnsafeChars(String raw) => _controlCharsRegex.hasMatch(raw);

  static bool _isTrustedHostForPlatform(String host, {String? platform}) {
    final normalizedHost = host.toLowerCase();
    if (normalizedHost.isEmpty ||
        normalizedHost.endsWith('.') ||
        normalizedHost.contains('..') ||
        _ipv4Regex.hasMatch(normalizedHost) ||
        normalizedHost.contains(':')) {
      return false;
    }

    final allowedRoots = platform != null && trustedWebDomainsByPlatform.containsKey(platform)
        ? trustedWebDomainsByPlatform[platform]!
        : trustedWebDomainsByPlatform.values.expand((domains) => domains).toSet();

    for (final root in allowedRoots) {
      if (normalizedHost == root || normalizedHost.endsWith('.$root')) {
        return true;
      }
    }
    return false;
  }

  /// Valida URL HTTPS para fallback web em domínios confiáveis das plataformas.
  static bool isAllowedWebFallback(Uri uri, {String? platform}) {
    final raw = uri.toString();
    if (_hasUnsafeChars(raw)) return false;

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    if (uri.hasPort && uri.port != 443) return false;

    return _isTrustedHostForPlatform(uri.host, platform: platform);
  }

  /// Valida deep link nativo (`ifood://`, `ninety9food://`, `keeta://`) ou fallback HTTPS confiável.
  static bool isAllowedDeepLink(Uri uri, {String? platform}) {
    final raw = uri.toString();
    if (_hasUnsafeChars(raw)) return false;

    final scheme = uri.scheme.toLowerCase();
    if (scheme.isEmpty || blockedSchemes.contains(scheme)) return false;
    if (uri.userInfo.isNotEmpty) return false;

    if (scheme == 'https') {
      return isAllowedWebFallback(uri, platform: platform);
    }

    if (!allowedAppSchemes.contains(scheme)) return false;
    if (platform != null && platformSchemes[platform] != scheme) return false;

    if (uri.host.isEmpty || uri.host.contains('..') || uri.path.contains('..')) {
      return false;
    }

    return true;
  }

  static Uri? parseSafeDeepLink(String raw, {String? platform}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _hasUnsafeChars(trimmed) || trimmed.contains('..')) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) return null;
    return isAllowedDeepLink(parsed, platform: platform) ? parsed : null;
  }

  static Uri? parseSafeWebFallback(String raw, {String? platform}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _hasUnsafeChars(trimmed) || trimmed.contains('..')) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) return null;
    return isAllowedWebFallback(parsed, platform: platform) ? parsed : null;
  }
}

Future<bool> _defaultUrlLauncher(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Registra clickout na API e abre somente URLs validadas pela allowlist.
Future<void> openPlatformOrder({
  required ComparaApiClient api,
  required String canonicalRestaurantId,
  required String platform,
  required int estimatedTotalCents,
  UrlLauncherCallback? launcher,
}) async {
  await api.ensureGuestSession();
  final res = await api.dio.post<Map<String, dynamic>>(
    '/v1/clickout',
    data: {
      'canonical_restaurant_id': canonicalRestaurantId,
      'platform': platform,
      'estimated_total_cents': estimatedTotalCents,
    },
  );
  final data = res.data ?? const <String, dynamic>{};
  final rawDeepLink = (data['deep_link_url'] as String?) ?? '';
  final rawWebFallback = (data['web_fallback_url'] as String?) ?? '';

  await launchValidatedPlatformUrls(
    deepLinkRaw: rawDeepLink,
    webFallbackRaw: rawWebFallback,
    platform: platform,
    launcher: launcher,
  );
}

/// Valida e abre primeiro o deep link nativo e, em caso de indisponibilidade, o fallback HTTPS.
Future<void> launchValidatedPlatformUrls({
  required String deepLinkRaw,
  required String webFallbackRaw,
  required String platform,
  UrlLauncherCallback? launcher,
}) async {
  final launch = launcher ?? _defaultUrlLauncher;
  final safeDeepLink = DeepLinkValidator.parseSafeDeepLink(deepLinkRaw, platform: platform);
  final safeWebFallback = DeepLinkValidator.parseSafeWebFallback(webFallbackRaw, platform: platform);

  if (safeDeepLink == null && safeWebFallback == null) {
    throw const UnsafeDeepLinkException();
  }

  if (safeDeepLink != null) {
    final openedApp = await launch(safeDeepLink);
    if (openedApp) return;
  }

  if (safeWebFallback != null) {
    final openedWeb = await launch(safeWebFallback);
    if (openedWeb) return;
  }

  throw const UnsafeDeepLinkException(
    'Não foi possível abrir o aplicativo ou página segura da plataforma.',
  );
}
