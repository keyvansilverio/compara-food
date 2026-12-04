import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../core/repositories/compara_repository.dart';
import '../location/location_provider.dart';

class SearchFilterState {
  const SearchFilterState({
    this.query = '',
    this.sort = 'best_price',
    this.cuisine,
    this.openOnly = false,
  });

  final String query;
  final String sort;
  final String? cuisine;
  final bool openOnly;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty || cuisine != null || openOnly || sort != 'best_price';

  SearchFilterState copyWith({
    String? query,
    String? sort,
    String? cuisine,
    bool? openOnly,
    bool clearCuisine = false,
  }) {
    return SearchFilterState(
      query: query ?? this.query,
      sort: sort ?? this.sort,
      cuisine: clearCuisine ? null : (cuisine ?? this.cuisine),
      openOnly: openOnly ?? this.openOnly,
    );
  }
}

class SearchFilterNotifier extends StateNotifier<SearchFilterState> {
  SearchFilterNotifier() : super(const SearchFilterState());

  void setQuery(String query) => state = state.copyWith(query: query);
  void setSort(String sort) => state = state.copyWith(sort: sort);
  void setOpenOnly(bool openOnly) => state = state.copyWith(openOnly: openOnly);

  void setCuisine(String? cuisine) {
    if (cuisine == null || cuisine.isEmpty) {
      state = state.copyWith(clearCuisine: true);
    } else {
      state = state.copyWith(cuisine: cuisine);
    }
  }

  void resetFilters() => state = const SearchFilterState();
}

final searchFilterProvider =
    StateNotifierProvider<SearchFilterNotifier, SearchFilterState>((ref) {
  return SearchFilterNotifier();
});

final searchResultsProvider = FutureProvider<SearchResult>((ref) async {
  final repo = ref.watch(comparaRepositoryProvider);
  final location = ref.watch(locationProvider);
  final filter = ref.watch(searchFilterProvider);

  return repo.searchRestaurants(
    latitude: location.latitude,
    longitude: location.longitude,
    sort: filter.sort,
    query: filter.query,
    cuisine: filter.cuisine,
  );
});

final restaurantDetailProvider =
    FutureProvider.family<RestaurantDetail, String>((ref, canonicalId) async {
  final repo = ref.watch(comparaRepositoryProvider);
  final location = ref.watch(locationProvider);
  return repo.fetchRestaurantDetail(
    canonicalId: canonicalId,
    latitude: location.latitude,
    longitude: location.longitude,
  );
});
