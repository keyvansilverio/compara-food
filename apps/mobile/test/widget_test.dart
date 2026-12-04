// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:compara_food/core/formatters.dart';
import 'package:compara_food/core/models.dart';
import 'package:compara_food/core/theme.dart';
import 'package:compara_food/features/cart_simulator/cart_provider.dart';
import 'package:compara_food/features/cart_simulator/cart_simulator_screen.dart';
import 'package:compara_food/features/search/search_provider.dart';
import 'package:compara_food/features/search/search_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatBrlFromCents formata valores em Real brasileiro', () {
    expect(formatBrlFromCents(3490).replaceAll('\u00A0', ' '), 'R\$ 34,90');
    expect(formatBrlFromCents(0).replaceAll('\u00A0', ' '), 'R\$ 0,00');
  });

  test('AppColors mapeia nomes amigáveis das plataformas', () {
    expect(AppColors.labelForPlatform('ifood'), 'iFood');
    expect(AppColors.labelForPlatform('99food'), '99 Food');
    expect(AppColors.labelForPlatform('keeta'), 'Keeta');
  });

  test('CartNotifier gerencia quantidades e reinicia ao trocar de restaurante', () {
    final notifier = CartNotifier();
    notifier.addItem(
      restaurantId: 'rest-1',
      restaurantName: 'Sushi Paulista',
      itemId: 'item-1',
      itemName: 'Temaki Salmão',
    );
    notifier.addItem(
      restaurantId: 'rest-1',
      restaurantName: 'Sushi Paulista',
      itemId: 'item-1',
      itemName: 'Temaki Salmão',
    );
    expect(notifier.state.totalItems, 2);

    notifier.decrementItem('item-1');
    expect(notifier.state.totalItems, 1);

    notifier.addItem(
      restaurantId: 'rest-2',
      restaurantName: 'Pizza Pinheiros',
      itemId: 'item-2',
      itemName: 'Margherita',
    );
    expect(notifier.state.restaurantId, 'rest-2');
    expect(notifier.state.totalItems, 1);
  });

  testWidgets('SearchScreen renderiza cards comparativos e banner degradado', (tester) async {
    const fakeResult = SearchResult(
      degradedPlatforms: ['99food'],
      restaurants: [
        RestaurantCard(
          canonicalId: 'rest-sp-1',
          name: 'Izakaya Paulista',
          cuisineTags: ['Japonesa', 'Temaki'],
          neighborhood: 'Bela Vista',
          addressLine: 'Av. Paulista, 1000',
          distanceKm: 0.6,
          avgRating: 4.8,
          isSponsored: true,
          cheapestPlatform: 'keeta',
          fastestPlatform: 'keeta',
          platforms: [
            PlatformSummary(
              platform: 'keeta',
              displayName: 'Izakaya Paulista',
              isOpen: true,
              deliveryFeeCents: 0,
              serviceFeeCents: 99,
              minOrderCents: 2000,
              etaMinMinutes: 20,
              etaMaxMinutes: 30,
              estimatedReferenceTotalCents: 3599,
              deepLinkUrl: 'keeta://store/1',
              webFallbackUrl: 'https://mykeeta.com/1',
            ),
            PlatformSummary(
              platform: 'ifood',
              displayName: 'Izakaya Paulista',
              isOpen: true,
              deliveryFeeCents: 790,
              serviceFeeCents: 199,
              minOrderCents: 2500,
              etaMinMinutes: 30,
              etaMaxMinutes: 45,
              estimatedReferenceTotalCents: 4489,
              deepLinkUrl: 'ifood://store/1',
              webFallbackUrl: 'https://ifood.com.br/1',
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          searchResultsProvider.overrideWith((ref) async => fakeResult),
        ],
        child: MaterialApp(
          theme: buildComparaFoodTheme(),
          home: const SearchScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Izakaya Paulista'), findsOneWidget);
    expect(find.text('Patrocinado'), findsOneWidget);
    expect(find.text('Mais barato'), findsOneWidget);
    expect(find.textContaining('Instabilidade temporária em 99 Food'), findsOneWidget);
  });

  testWidgets('CartSimulatorScreen exibe economia e aviso de pedido mínimo', (tester) async {
    final notifier = CartNotifier()
      ..addItem(
        restaurantId: 'rest-sp-1',
        restaurantName: 'Burger Moema',
        itemId: 'burger-1',
        itemName: 'Smash Duplo',
      );

    const fakeComparison = CartComparisonResult(
      canonicalRestaurantId: 'rest-sp-1',
      restaurantName: 'Burger Moema',
      bestPlatform: 'keeta',
      potentialSavingsCents: 1100,
      platforms: [
        CartPlatformBreakdown(
          platform: 'keeta',
          isAvailable: true,
          allItemsAvailable: true,
          missingItemNames: [],
          subtotalCents: 2800,
          deliveryFeeCents: 0,
          serviceFeeCents: 99,
          freeDeliveryApplied: true,
          totalCents: 2899,
          minOrderCents: 3000,
          meetsMinOrder: false,
          etaMinMinutes: 22,
          etaMaxMinutes: 32,
          isCheapest: true,
          isFastest: true,
          deepLinkUrl: 'keeta://store/burger',
          webFallbackUrl: 'https://mykeeta.com/burger',
        ),
        CartPlatformBreakdown(
          platform: 'ifood',
          isAvailable: true,
          allItemsAvailable: false,
          missingItemNames: ['Batata Rústica'],
          subtotalCents: 3200,
          deliveryFeeCents: 699,
          serviceFeeCents: 100,
          freeDeliveryApplied: false,
          totalCents: 3999,
          minOrderCents: 2500,
          meetsMinOrder: true,
          etaMinMinutes: 30,
          etaMaxMinutes: 42,
          isCheapest: false,
          isFastest: false,
          deepLinkUrl: 'ifood://store/burger',
          webFallbackUrl: 'https://ifood.com.br/burger',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cartProvider.overrideWith((ref) => notifier),
          cartComparisonProvider.overrideWith((ref) async => fakeComparison),
        ],
        child: MaterialApp(
          theme: buildComparaFoodTheme(),
          home: const CartSimulatorScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.textContaining('Economize até R\$'), findsOneWidget);
    expect(find.textContaining('para atingir o pedido mínimo'), findsOneWidget);
    expect(find.textContaining('Indisponível nesta plataforma: Batata Rústica'), findsOneWidget);
  });
}
