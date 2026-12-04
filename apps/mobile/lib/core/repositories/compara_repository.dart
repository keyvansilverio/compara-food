import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/cart_simulator/cart_provider.dart';
import '../api_client.dart';
import '../models.dart';

class EngagementSnapshot {
  const EngagementSnapshot({
    this.favorites = const [],
    this.history = const [],
    this.alerts = const [],
  });

  final List<FavoriteItem> favorites;
  final List<SearchHistoryItem> history;
  final List<PriceAlertItem> alerts;
}

final comparaRepositoryProvider = Provider<ComparaRepository>((ref) {
  return ComparaRepository(ref.watch(apiClientProvider));
});

/// Camada de repositório desacoplada para chamadas REST da API Compara Food.
class ComparaRepository {
  ComparaRepository(this._api);

  final ComparaApiClient _api;

  Future<SearchResult> searchRestaurants({
    required double latitude,
    required double longitude,
    required String sort,
    String query = '',
    String? cuisine,
  }) async {
    await _api.ensureGuestSession();
    final res = await _api.dio.get<Map<String, dynamic>>(
      '/v1/search',
      queryParameters: {
        'lat': latitude,
        'lng': longitude,
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (cuisine != null && cuisine.isNotEmpty) 'cuisine': cuisine,
        'sort': sort,
      },
    );
    final data = res.data!;
    final items = data['restaurants'] as List;
    final degraded = List<String>.from(data['degraded_platforms'] as List? ?? const []);
    return SearchResult(
      restaurants: items
          .map((e) => RestaurantCard.fromJson(e as Map<String, dynamic>))
          .toList(),
      degradedPlatforms: degraded,
    );
  }

  Future<RestaurantDetail> fetchRestaurantDetail({
    required String canonicalId,
    required double latitude,
    required double longitude,
  }) async {
    await _api.ensureGuestSession();
    final res = await _api.dio.get<Map<String, dynamic>>(
      '/v1/restaurants/$canonicalId',
      queryParameters: {
        'lat': latitude,
        'lng': longitude,
      },
    );
    return RestaurantDetail.fromJson(res.data!);
  }

  Future<CartComparisonResult> compareCart({
    required String canonicalRestaurantId,
    required double latitude,
    required double longitude,
    required List<CartLine> lines,
  }) async {
    await _api.ensureGuestSession();
    final res = await _api.dio.post<Map<String, dynamic>>(
      '/v1/cart/compare',
      data: {
        'canonical_restaurant_id': canonicalRestaurantId,
        'latitude': latitude,
        'longitude': longitude,
        'items': lines
            .map((l) => {'canonical_item_id': l.canonicalItemId, 'quantity': l.quantity})
            .toList(),
      },
    );
    return CartComparisonResult.fromJson(res.data!);
  }

  Future<SpLocation> resolveAddress({String? cep, String? query}) async {
    await _api.ensureGuestSession();
    final res = await _api.dio.post<Map<String, dynamic>>(
      '/v1/addresses/resolve',
      data: {
        if (cep != null && cep.isNotEmpty) 'cep': cep,
        if (query != null && query.isNotEmpty) 'query': query,
        'label': query ?? cep ?? 'São Paulo',
      },
    );
    return SpLocation.fromJson(res.data!);
  }

  Future<List<SpLocation>> fetchSavedAddresses() async {
    await _api.ensureGuestSession();
    final res = await _api.dio.get<List<dynamic>>('/v1/addresses');
    return (res.data ?? [])
        .map((e) => SpLocation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Set<String>> fetchFavoriteIds() async {
    await _api.ensureGuestSession();
    final res = await _api.dio.get<List<dynamic>>('/v1/favorites');
    return (res.data ?? [])
        .map((e) => (e as Map<String, dynamic>)['canonical_restaurant_id'] as String)
        .toSet();
  }

  Future<void> addFavorite(String canonicalRestaurantId) async {
    await _api.ensureGuestSession();
    await _api.dio.post<void>(
      '/v1/favorites',
      data: {'canonical_restaurant_id': canonicalRestaurantId},
    );
  }

  Future<void> removeFavorite(String canonicalRestaurantId) async {
    await _api.ensureGuestSession();
    await _api.dio.delete<void>('/v1/favorites/$canonicalRestaurantId');
  }

  Future<void> createAlert({
    required String canonicalRestaurantId,
    required String alertType,
    required int targetValueCents,
    String? canonicalMenuItemId,
  }) async {
    await _api.ensureGuestSession();
    await _api.dio.post<void>(
      '/v1/alerts',
      data: {
        'canonical_restaurant_id': canonicalRestaurantId,
        'alert_type': alertType,
        'target_value_cents': targetValueCents,
        if (canonicalMenuItemId != null) 'canonical_menu_item_id': canonicalMenuItemId,
      },
    );
  }

  Future<EngagementSnapshot> fetchEngagementSnapshot() async {
    await _api.ensureGuestSession();
    final results = await Future.wait([
      _api.dio.get<List<dynamic>>('/v1/favorites'),
      _api.dio.get<List<dynamic>>('/v1/history'),
      _api.dio.get<List<dynamic>>('/v1/alerts'),
    ]);
    return EngagementSnapshot(
      favorites: (results[0].data ?? [])
          .map((e) => FavoriteItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      history: (results[1].data ?? [])
          .map((e) => SearchHistoryItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      alerts: (results[2].data ?? [])
          .map((e) => PriceAlertItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> clearSearchHistory() async {
    await _api.ensureGuestSession();
    await _api.dio.delete<void>('/v1/history');
  }

  Future<void> toggleAlert(String alertId, {required bool isActive}) async {
    await _api.ensureGuestSession();
    await _api.dio.patch<void>(
      '/v1/alerts/$alertId',
      data: {'is_active': isActive},
    );
  }

  Future<void> deleteAlert(String alertId) async {
    await _api.ensureGuestSession();
    await _api.dio.delete<void>('/v1/alerts/$alertId');
  }
}
