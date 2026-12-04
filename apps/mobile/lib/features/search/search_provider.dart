import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../location/location_provider.dart';

class SearchFilterState {
  const SearchFilterState({
    this.query = '',
    this.sort = 'best_price',
    this.cuisine,
  });

  final String query;
  final String sort;
  final String? cuisine;

  SearchFilterState copyWith({
    String? query,
    String? sort,
    String? cuisine,
    bool clearCuisine = false,
  }) {
    return SearchFilterState(
      query: query ?? this.query,
      sort: sort ?? this.sort,
      cuisine: clearCuisine ? null : (cuisine ?? this.cuisine),
    );
  }
}

class SearchFilterNotifier extends StateNotifier<SearchFilterState> {
  SearchFilterNotifier() : super(const SearchFilterState());

  void setQuery(String query) => state = state.copyWith(query: query);
  void setSort(String sort) => state = state.copyWith(sort: sort);
  void setCuisine(String? cuisine) {
    if (cuisine == null || cuisine.isEmpty) {
      state = state.copyWith(clearCuisine: true);
    } else {
      state = state.copyWith(cuisine: cuisine);
    }
  }
}

final searchFilterProvider =
    StateNotifierProvider<SearchFilterNotifier, SearchFilterState>((ref) {
  return SearchFilterNotifier();
});

final searchResultsProvider = FutureProvider<SearchResult>((ref) async {
  final api = ref.watch(apiClientProvider);
  final location = ref.watch(locationProvider);
  final filter = ref.watch(searchFilterProvider);

  await api.ensureGuestSession();
  final res = await api.dio.get<Map<String, dynamic>>(
    '/v1/search',
    queryParameters: {
      'lat': location.latitude,
      'lng': location.longitude,
      if (filter.query.trim().isNotEmpty) 'q': filter.query.trim(),
      if (filter.cuisine != null && filter.cuisine!.isNotEmpty) 'cuisine': filter.cuisine,
      'sort': filter.sort,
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
});

final restaurantDetailProvider =
    FutureProvider.family<RestaurantDetail, String>((ref, canonicalId) async {
  final api = ref.watch(apiClientProvider);
  final location = ref.watch(locationProvider);
  await api.ensureGuestSession();

  final res = await api.dio.get<Map<String, dynamic>>(
    '/v1/restaurants/$canonicalId',
    queryParameters: {
      'lat': location.latitude,
      'lng': location.longitude,
    },
  );
  return RestaurantDetail.fromJson(res.data!);
});
