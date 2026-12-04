class SpLocation {
  const SpLocation({
    this.id,
    required this.label,
    this.cep,
    required this.street,
    this.number,
    required this.neighborhood,
    required this.latitude,
    required this.longitude,
  });

  final String? id;
  final String label;
  final String? cep;
  final String street;
  final String? number;
  final String neighborhood;
  final double latitude;
  final double longitude;

  factory SpLocation.fromJson(Map<String, dynamic> json) {
    return SpLocation(
      id: json['id'] as String?,
      label: json['label'] as String? ?? 'São Paulo',
      cep: json['cep'] as String?,
      street: json['street'] as String? ?? '',
      number: json['number'] as String?,
      neighborhood: json['neighborhood'] as String? ?? 'Bela Vista',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }
}

class PlatformSummary {
  const PlatformSummary({
    required this.platform,
    required this.displayName,
    required this.isOpen,
    required this.deliveryFeeCents,
    required this.serviceFeeCents,
    required this.minOrderCents,
    this.freeDeliveryOverCents,
    required this.etaMinMinutes,
    required this.etaMaxMinutes,
    this.estimatedReferenceTotalCents,
    required this.deepLinkUrl,
    required this.webFallbackUrl,
    this.lastSyncedAt,
  });

  final String platform;
  final String displayName;
  final bool isOpen;
  final int deliveryFeeCents;
  final int serviceFeeCents;
  final int minOrderCents;
  final int? freeDeliveryOverCents;
  final int etaMinMinutes;
  final int etaMaxMinutes;
  final int? estimatedReferenceTotalCents;
  final String deepLinkUrl;
  final String webFallbackUrl;
  final DateTime? lastSyncedAt;

  factory PlatformSummary.fromJson(Map<String, dynamic> json) {
    final syncedRaw = json['last_synced_at'] as String?;
    return PlatformSummary(
      platform: json['platform'] as String,
      displayName: json['display_name'] as String,
      isOpen: json['is_open'] as bool? ?? true,
      deliveryFeeCents: json['delivery_fee_cents'] as int,
      serviceFeeCents: json['service_fee_cents'] as int,
      minOrderCents: json['min_order_cents'] as int,
      freeDeliveryOverCents: json['free_delivery_over_cents'] as int?,
      etaMinMinutes: json['eta_min_minutes'] as int,
      etaMaxMinutes: json['eta_max_minutes'] as int,
      estimatedReferenceTotalCents: json['estimated_reference_total_cents'] as int?,
      deepLinkUrl: json['deep_link_url'] as String,
      webFallbackUrl: json['web_fallback_url'] as String,
      lastSyncedAt: syncedRaw != null ? DateTime.tryParse(syncedRaw) : null,
    );
  }
}

class RestaurantCard {
  const RestaurantCard({
    required this.canonicalId,
    required this.name,
    required this.cuisineTags,
    required this.neighborhood,
    required this.addressLine,
    required this.distanceKm,
    required this.avgRating,
    this.imageUrl,
    required this.isSponsored,
    this.cheapestPlatform,
    this.fastestPlatform,
    required this.platforms,
  });

  final String canonicalId;
  final String name;
  final List<String> cuisineTags;
  final String neighborhood;
  final String addressLine;
  final double distanceKm;
  final double avgRating;
  final String? imageUrl;
  final bool isSponsored;
  final String? cheapestPlatform;
  final String? fastestPlatform;
  final List<PlatformSummary> platforms;

  factory RestaurantCard.fromJson(Map<String, dynamic> json) {
    return RestaurantCard(
      canonicalId: json['canonical_id'] as String,
      name: json['name'] as String,
      cuisineTags: List<String>.from(json['cuisine_tags'] as List? ?? const []),
      neighborhood: json['neighborhood'] as String,
      addressLine: json['address_line'] as String,
      distanceKm: (json['distance_km'] as num).toDouble(),
      avgRating: (json['avg_rating'] as num).toDouble(),
      imageUrl: json['image_url'] as String?,
      isSponsored: json['is_sponsored'] as bool? ?? false,
      cheapestPlatform: json['cheapest_platform'] as String?,
      fastestPlatform: json['fastest_platform'] as String?,
      platforms: (json['platforms'] as List)
          .map((e) => PlatformSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SearchResult {
  const SearchResult({
    required this.restaurants,
    this.degradedPlatforms = const [],
  });

  final List<RestaurantCard> restaurants;
  final List<String> degradedPlatforms;
}

class ItemPlatformPrice {
  const ItemPlatformPrice({
    required this.platform,
    required this.priceCents,
    this.promoPriceCents,
    required this.effectivePriceCents,
    required this.isAvailable,
  });

  final String platform;
  final int priceCents;
  final int? promoPriceCents;
  final int effectivePriceCents;
  final bool isAvailable;

  factory ItemPlatformPrice.fromJson(Map<String, dynamic> json) {
    return ItemPlatformPrice(
      platform: json['platform'] as String,
      priceCents: json['price_cents'] as int,
      promoPriceCents: json['promo_price_cents'] as int?,
      effectivePriceCents: json['effective_price_cents'] as int,
      isAvailable: json['is_available'] as bool? ?? true,
    );
  }
}

class MenuItemDetail {
  const MenuItemDetail({
    required this.canonicalItemId,
    required this.name,
    required this.description,
    required this.category,
    this.imageUrl,
    this.bestPlatform,
    this.bestPriceCents,
    required this.prices,
  });

  final String canonicalItemId;
  final String name;
  final String description;
  final String category;
  final String? imageUrl;
  final String? bestPlatform;
  final int? bestPriceCents;
  final List<ItemPlatformPrice> prices;

  factory MenuItemDetail.fromJson(Map<String, dynamic> json) {
    return MenuItemDetail(
      canonicalItemId: json['canonical_item_id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      category: json['category'] as String,
      imageUrl: json['image_url'] as String?,
      bestPlatform: json['best_platform'] as String?,
      bestPriceCents: json['best_price_cents'] as int?,
      prices: (json['prices'] as List)
          .map((e) => ItemPlatformPrice.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class RestaurantDetail {
  const RestaurantDetail({
    required this.canonicalId,
    required this.name,
    required this.cuisineTags,
    required this.neighborhood,
    required this.addressLine,
    required this.distanceKm,
    required this.avgRating,
    this.imageUrl,
    required this.platforms,
    required this.menuItems,
  });

  final String canonicalId;
  final String name;
  final List<String> cuisineTags;
  final String neighborhood;
  final String addressLine;
  final double distanceKm;
  final double avgRating;
  final String? imageUrl;
  final List<PlatformSummary> platforms;
  final List<MenuItemDetail> menuItems;

  factory RestaurantDetail.fromJson(Map<String, dynamic> json) {
    return RestaurantDetail(
      canonicalId: json['canonical_id'] as String,
      name: json['name'] as String,
      cuisineTags: List<String>.from(json['cuisine_tags'] as List? ?? const []),
      neighborhood: json['neighborhood'] as String,
      addressLine: json['address_line'] as String,
      distanceKm: (json['distance_km'] as num).toDouble(),
      avgRating: (json['avg_rating'] as num).toDouble(),
      imageUrl: json['image_url'] as String?,
      platforms: (json['platforms'] as List)
          .map((e) => PlatformSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
      menuItems: (json['menu_items'] as List)
          .map((e) => MenuItemDetail.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CartPlatformBreakdown {
  const CartPlatformBreakdown({
    required this.platform,
    required this.isAvailable,
    required this.allItemsAvailable,
    required this.missingItemNames,
    required this.subtotalCents,
    required this.deliveryFeeCents,
    required this.serviceFeeCents,
    required this.freeDeliveryApplied,
    required this.totalCents,
    required this.minOrderCents,
    required this.meetsMinOrder,
    required this.etaMinMinutes,
    required this.etaMaxMinutes,
    required this.isCheapest,
    required this.isFastest,
    required this.deepLinkUrl,
    required this.webFallbackUrl,
  });

  final String platform;
  final bool isAvailable;
  final bool allItemsAvailable;
  final List<String> missingItemNames;
  final int subtotalCents;
  final int deliveryFeeCents;
  final int serviceFeeCents;
  final bool freeDeliveryApplied;
  final int totalCents;
  final int minOrderCents;
  final bool meetsMinOrder;
  final int etaMinMinutes;
  final int etaMaxMinutes;
  final bool isCheapest;
  final bool isFastest;
  final String deepLinkUrl;
  final String webFallbackUrl;

  factory CartPlatformBreakdown.fromJson(Map<String, dynamic> json) {
    return CartPlatformBreakdown(
      platform: json['platform'] as String,
      isAvailable: json['is_available'] as bool? ?? true,
      allItemsAvailable: json['all_items_available'] as bool? ?? true,
      missingItemNames: List<String>.from(json['missing_item_names'] as List? ?? const []),
      subtotalCents: json['subtotal_cents'] as int,
      deliveryFeeCents: json['delivery_fee_cents'] as int,
      serviceFeeCents: json['service_fee_cents'] as int,
      freeDeliveryApplied: json['free_delivery_applied'] as bool? ?? false,
      totalCents: json['total_cents'] as int,
      minOrderCents: json['min_order_cents'] as int,
      meetsMinOrder: json['meets_min_order'] as bool? ?? false,
      etaMinMinutes: json['eta_min_minutes'] as int,
      etaMaxMinutes: json['eta_max_minutes'] as int,
      isCheapest: json['is_cheapest'] as bool? ?? false,
      isFastest: json['is_fastest'] as bool? ?? false,
      deepLinkUrl: json['deep_link_url'] as String,
      webFallbackUrl: json['web_fallback_url'] as String,
    );
  }
}

class CartComparisonResult {
  const CartComparisonResult({
    required this.canonicalRestaurantId,
    required this.restaurantName,
    this.bestPlatform,
    required this.potentialSavingsCents,
    required this.platforms,
  });

  final String canonicalRestaurantId;
  final String restaurantName;
  final String? bestPlatform;
  final int potentialSavingsCents;
  final List<CartPlatformBreakdown> platforms;

  factory CartComparisonResult.fromJson(Map<String, dynamic> json) {
    return CartComparisonResult(
      canonicalRestaurantId: json['canonical_restaurant_id'] as String,
      restaurantName: json['restaurant_name'] as String,
      bestPlatform: json['best_platform'] as String?,
      potentialSavingsCents: json['potential_savings_cents'] as int? ?? 0,
      platforms: (json['platforms'] as List)
          .map((e) => CartPlatformBreakdown.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class FavoriteItem {
  const FavoriteItem({
    required this.id,
    required this.canonicalRestaurantId,
    required this.restaurantName,
    required this.neighborhood,
    required this.avgRating,
    required this.createdAt,
  });

  final String id;
  final String canonicalRestaurantId;
  final String restaurantName;
  final String neighborhood;
  final double avgRating;
  final DateTime createdAt;

  factory FavoriteItem.fromJson(Map<String, dynamic> json) {
    return FavoriteItem(
      id: json['id'] as String,
      canonicalRestaurantId: json['canonical_restaurant_id'] as String,
      restaurantName: json['restaurant_name'] as String,
      neighborhood: json['neighborhood'] as String,
      avgRating: (json['avg_rating'] as num).toDouble(),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class SearchHistoryItem {
  const SearchHistoryItem({
    required this.id,
    required this.queryText,
    this.neighborhood,
    required this.createdAt,
  });

  final String id;
  final String queryText;
  final String? neighborhood;
  final DateTime createdAt;

  factory SearchHistoryItem.fromJson(Map<String, dynamic> json) {
    return SearchHistoryItem(
      id: json['id'] as String,
      queryText: json['query_text'] as String,
      neighborhood: json['neighborhood'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class PriceAlertItem {
  const PriceAlertItem({
    required this.id,
    required this.canonicalRestaurantId,
    required this.restaurantName,
    this.canonicalMenuItemId,
    required this.alertType,
    required this.targetValueCents,
    required this.isActive,
    this.lastTriggeredAt,
    required this.createdAt,
  });

  final String id;
  final String canonicalRestaurantId;
  final String restaurantName;
  final String? canonicalMenuItemId;
  final String alertType;
  final int targetValueCents;
  final bool isActive;
  final DateTime? lastTriggeredAt;
  final DateTime createdAt;

  factory PriceAlertItem.fromJson(Map<String, dynamic> json) {
    final triggeredRaw = json['last_triggered_at'] as String?;
    return PriceAlertItem(
      id: json['id'] as String,
      canonicalRestaurantId: json['canonical_restaurant_id'] as String,
      restaurantName: json['restaurant_name'] as String,
      canonicalMenuItemId: json['canonical_menu_item_id'] as String?,
      alertType: json['alert_type'] as String,
      targetValueCents: json['target_value_cents'] as int,
      isActive: json['is_active'] as bool? ?? true,
      lastTriggeredAt: triggeredRaw != null ? DateTime.tryParse(triggeredRaw) : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
