import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../location/location_provider.dart';

class CartLine {
  const CartLine({
    required this.canonicalItemId,
    required this.name,
    required this.quantity,
  });

  final String canonicalItemId;
  final String name;
  final int quantity;

  CartLine copyWith({int? quantity}) => CartLine(
        canonicalItemId: canonicalItemId,
        name: name,
        quantity: quantity ?? this.quantity,
      );
}

class CartState {
  const CartState({
    this.restaurantId,
    this.restaurantName,
    this.lines = const [],
  });

  final String? restaurantId;
  final String? restaurantName;
  final List<CartLine> lines;

  int get totalItems => lines.fold(0, (sum, line) => sum + line.quantity);
}

class CartNotifier extends StateNotifier<CartState> {
  CartNotifier() : super(const CartState());

  void addItem({
    required String restaurantId,
    required String restaurantName,
    required String itemId,
    required String itemName,
  }) {
    // Se trocar de restaurante, reinicia o simulador para comparação justa
    final baseLines = (state.restaurantId == restaurantId) ? [...state.lines] : <CartLine>[];
    final idx = baseLines.indexWhere((l) => l.canonicalItemId == itemId);
    if (idx >= 0) {
      baseLines[idx] = baseLines[idx].copyWith(quantity: baseLines[idx].quantity + 1);
    } else {
      baseLines.add(CartLine(canonicalItemId: itemId, name: itemName, quantity: 1));
    }
    state = CartState(
      restaurantId: restaurantId,
      restaurantName: restaurantName,
      lines: baseLines,
    );
  }

  void decrementItem(String itemId) {
    final updated = <CartLine>[];
    for (final line in state.lines) {
      if (line.canonicalItemId == itemId) {
        if (line.quantity > 1) {
          updated.add(line.copyWith(quantity: line.quantity - 1));
        }
      } else {
        updated.add(line);
      }
    }
    state = CartState(
      restaurantId: updated.isEmpty ? null : state.restaurantId,
      restaurantName: updated.isEmpty ? null : state.restaurantName,
      lines: updated,
    );
  }

  void clear() => state = const CartState();
}

final cartProvider = StateNotifierProvider<CartNotifier, CartState>((ref) {
  return CartNotifier();
});

final cartComparisonProvider = FutureProvider<CartComparisonResult?>((ref) async {
  final cart = ref.watch(cartProvider);
  if (cart.restaurantId == null || cart.lines.isEmpty) return null;

  final api = ref.watch(apiClientProvider);
  final location = ref.watch(locationProvider);
  await api.ensureGuestSession();

  final res = await api.dio.post<Map<String, dynamic>>(
    '/v1/cart/compare',
    data: {
      'canonical_restaurant_id': cart.restaurantId,
      'latitude': location.latitude,
      'longitude': location.longitude,
      'items': cart.lines
          .map((l) => {'canonical_item_id': l.canonicalItemId, 'quantity': l.quantity})
          .toList(),
    },
  );
  return CartComparisonResult.fromJson(res.data!);
});
