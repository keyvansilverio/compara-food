import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

Future<void> openPlatformOrder({
  required ComparaApiClient api,
  required String canonicalRestaurantId,
  required String platform,
  required int estimatedTotalCents,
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
  final deepLink = Uri.parse(res.data!['deep_link_url'] as String);
  final webFallback = Uri.parse(res.data!['web_fallback_url'] as String);

  final openedApp = await launchUrl(
    deepLink,
    mode: LaunchMode.externalApplication,
  );
  if (!openedApp) {
    await launchUrl(webFallback, mode: LaunchMode.externalApplication);
  }
}
