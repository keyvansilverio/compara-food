import 'dart:async';

import 'package:compara_food/core/cart_estimator.dart';
import 'package:compara_food/core/models.dart';
import 'package:compara_food/core/theme.dart';
import 'package:compara_food/core/widgets/skeleton_loader.dart';
import 'package:compara_food/core/widgets/state_views.dart';
import 'package:compara_food/features/cart_simulator/cart_provider.dart';
import 'package:compara_food/features/cart_simulator/cart_simulator_screen.dart';
import 'package:compara_food/features/restaurant/restaurant_detail_screen.dart';
import 'package:compara_food/features/search/search_provider.dart';
import 'package:compara_food/features/search/search_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

RestaurantDetail _sampleDetail() {
  return const RestaurantDetail(
    canonicalId: 'rest-pizza-1',
    name: 'Cantina Jardins',
    cuisineTags: ['Pizza', 'Italiana'],
    neighborhood: 'Jardins',
    addressLine: 'Rua Haddock Lobo, 500',
    distanceKm: 1.1,
    avgRating: 4.7,
    platforms: [
      PlatformSummary(
        platform: 'keeta',
        displayName: 'Cantina Jardins',
        isOpen: true,
        deliveryFeeCents: 0,
        serviceFeeCents: 99,
        minOrderCents: 2500,
        etaMinMinutes: 20,
        etaMaxMinutes: 30,
        deepLinkUrl: 'keeta://restaurant/pizza',
        webFallbackUrl: 'https://www.mykeeta.com/br/sao-paulo/pizza',
      ),
      PlatformSummary(
        platform: 'ifood',
        displayName: 'Cantina Jardins',
        isOpen: true,
        deliveryFeeCents: 790,
        serviceFeeCents: 199,
        minOrderCents: 3000,
        freeDeliveryOverCents: 10000,
        etaMinMinutes: 28,
        etaMaxMinutes: 40,
        deepLinkUrl: 'ifood://restaurant/pizza',
        webFallbackUrl: 'https://www.ifood.com.br/delivery/sao-paulo-sp/pizza',
      ),
    ],
    menuItems: [
      MenuItemDetail(
        canonicalItemId: 'item-margherita',
        name: 'Pizza Margherita Clássica',
        description: 'Molho de tomate italiano, mozzarella e manjericão.',
        category: 'Pizzas',
        bestPlatform: 'keeta',
        bestPriceCents: 4490,
        prices: [
          ItemPlatformPrice(
            platform: 'keeta',
            priceCents: 4990,
            promoPriceCents: 4490,
            effectivePriceCents: 4490,
            isAvailable: true,
          ),
          ItemPlatformPrice(
            platform: 'ifood',
            priceCents: 5290,
            effectivePriceCents: 5290,
            isAvailable: true,
          ),
        ],
      ),
      MenuItemDetail(
        canonicalItemId: 'item-refri',
        name: 'Refrigerante Lata',
        description: '350 ml gelado.',
        category: 'Bebidas',
        bestPlatform: 'keeta',
        bestPriceCents: 690,
        prices: [
          ItemPlatformPrice(
            platform: 'keeta',
            priceCents: 690,
            effectivePriceCents: 690,
            isAvailable: true,
          ),
          ItemPlatformPrice(
            platform: 'ifood',
            priceCents: 790,
            effectivePriceCents: 790,
            isAvailable: true,
          ),
        ],
      ),
    ],
  );
}

void main() {
  test('estimateCartFromDetail calcula menor total e economia em centavos', () {
    final detail = _sampleDetail();
    const cart = CartState(
      restaurantId: 'rest-pizza-1',
      restaurantName: 'Cantina Jardins',
      lines: [
        CartLine(canonicalItemId: 'item-margherita', name: 'Pizza Margherita Clássica', quantity: 1),
      ],
    );

    final estimate = estimateCartFromDetail(detail, cart);
    expect(estimate, isNotNull);
    expect(estimate!.bestPlatform, 'keeta');
    // Keeta: 4490 + 0 + 99 = 4589
    expect(estimate.minTotalCents, 4589);
    // iFood: 5290 + 790 + 199 = 6279
    expect(estimate.maxTotalCents, 6279);
    expect(estimate.estimatedSavingsCents, 1690);
  });

  testWidgets('SearchScreen exibe skeleton no loading, erro com retry e empty state com limpar filtros',
      (tester) async {
    final completer = Completer<SearchResult>();
    var shouldFail = true;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          searchResultsProvider.overrideWith((ref) {
            if (shouldFail) {
              return completer.future;
            }
            return Future.value(const SearchResult(restaurants: []));
          }),
        ],
        child: MaterialApp(
          theme: buildComparaFoodTheme(),
          home: const SearchScreen(),
        ),
      ),
    );

    expect(find.byType(SearchLoadingSkeleton), findsOneWidget);

    completer.completeError(Exception('falha simulada'));
    await tester.pumpAndSettle();

    expect(find.byType(AppErrorView), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);

    shouldFail = false;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(find.byType(AppEmptyView), findsOneWidget);
    expect(find.text('Nenhum restaurante encontrado'), findsOneWidget);
  });

  testWidgets('SearchScreen aplica debounce na busca e filtro Abertos agora sem overflow em tela estreita',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const fakeResult = SearchResult(
      restaurants: [
        RestaurantCard(
          canonicalId: 'rest-open',
          name: 'Pizzaria Aberta Paulista Super Longa Para Testar Quebra',
          cuisineTags: ['Pizza', 'Italiana'],
          neighborhood: 'Bela Vista',
          addressLine: 'Av. Paulista, 900',
          distanceKm: 0.7,
          avgRating: 4.9,
          isSponsored: false,
          cheapestPlatform: 'keeta',
          fastestPlatform: 'keeta',
          platforms: [
            PlatformSummary(
              platform: 'keeta',
              displayName: 'Pizzaria Aberta',
              isOpen: true,
              deliveryFeeCents: 0,
              serviceFeeCents: 99,
              minOrderCents: 2000,
              etaMinMinutes: 18,
              etaMaxMinutes: 28,
              estimatedReferenceTotalCents: 4590,
              deepLinkUrl: 'keeta://restaurant/open',
              webFallbackUrl: 'https://www.mykeeta.com/br/open',
            ),
            PlatformSummary(
              platform: '99food',
              displayName: 'Pizzaria Aberta',
              isOpen: true,
              deliveryFeeCents: 490,
              serviceFeeCents: 100,
              minOrderCents: 2000,
              etaMinMinutes: 25,
              etaMaxMinutes: 35,
              estimatedReferenceTotalCents: 5190,
              deepLinkUrl: 'ninety9food://store/open',
              webFallbackUrl: 'https://99app.com/99food/open',
            ),
            PlatformSummary(
              platform: 'ifood',
              displayName: 'Pizzaria Aberta',
              isOpen: true,
              deliveryFeeCents: 790,
              serviceFeeCents: 199,
              minOrderCents: 2500,
              etaMinMinutes: 30,
              etaMaxMinutes: 45,
              estimatedReferenceTotalCents: 5690,
              deepLinkUrl: 'ifood://restaurant/open',
              webFallbackUrl: 'https://www.ifood.com.br/delivery/sp/open',
            ),
          ],
        ),
        RestaurantCard(
          canonicalId: 'rest-closed',
          name: 'Temakeria Fechada',
          cuisineTags: ['Japonesa'],
          neighborhood: 'Pinheiros',
          addressLine: 'Rua dos Pinheiros, 10',
          distanceKm: 2.1,
          avgRating: 4.5,
          isSponsored: false,
          platforms: [
            PlatformSummary(
              platform: 'ifood',
              displayName: 'Temakeria Fechada',
              isOpen: false,
              deliveryFeeCents: 500,
              serviceFeeCents: 100,
              minOrderCents: 2000,
              etaMinMinutes: 30,
              etaMaxMinutes: 40,
              deepLinkUrl: 'ifood://restaurant/closed',
              webFallbackUrl: 'https://www.ifood.com.br/delivery/sp/closed',
            ),
          ],
        ),
      ],
    );

    final filterNotifier = SearchFilterNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          searchFilterProvider.overrideWith((ref) => filterNotifier),
          searchResultsProvider.overrideWith((ref) async => fakeResult),
        ],
        child: MaterialApp(
          theme: buildComparaFoodTheme(),
          home: const SearchScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'pizza');
    await tester.pump(const Duration(milliseconds: 400));
    expect(filterNotifier.state.query, 'pizza');

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -360));
    await tester.pumpAndSettle();
    expect(find.text('Temakeria Fechada'), findsOneWidget);

    await tester.ensureVisible(find.text('Abertos agora'));
    await tester.tap(find.text('Abertos agora'));
    await tester.pumpAndSettle();
    expect(find.text('Temakeria Fechada'), findsNothing);
    expect(find.textContaining('Pizzaria Aberta'), findsOneWidget);
  });

  testWidgets('RestaurantDetailScreen exibe barra flutuante com economia estimada e filtra por categoria',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final detail = _sampleDetail();
    final cartNotifier = CartNotifier();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          restaurantDetailProvider('rest-pizza-1').overrideWith((ref) async => detail),
          cartProvider.overrideWith((ref) => cartNotifier),
        ],
        child: MaterialApp(
          theme: buildComparaFoodTheme(),
          home: const RestaurantDetailScreen(canonicalId: 'rest-pizza-1'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Filtra categoria Bebidas
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bebidas'));
    await tester.pumpAndSettle();
    expect(find.text('Refrigerante Lata'), findsOneWidget);
    expect(find.text('Pizza Margherita Clássica'), findsNothing);

    // Volta para Todos e adiciona pizza
    await tester.tap(find.widgetWithText(ChoiceChip, 'Todos'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ADICIONAR').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('A partir de R\$'), findsOneWidget);
    expect(find.textContaining('Economia estimada de R\$'), findsOneWidget);
    expect(find.text('Ver comparativo →'), findsOneWidget);
  });

  testWidgets('CartSimulatorScreen exibe estado vazio e erro com retry sem overflow em tela estreita',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cartNotifier = CartNotifier();

    var failOnce = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cartProvider.overrideWith((ref) => cartNotifier),
          cartComparisonProvider.overrideWith((ref) async {
            if (failOnce) {
              throw Exception('erro simulado');
            }
            return const CartComparisonResult(
              canonicalRestaurantId: 'rest-pizza-1',
              restaurantName: 'Cantina Jardins',
              bestPlatform: 'keeta',
              potentialSavingsCents: 900,
              platforms: [
                CartPlatformBreakdown(
                  platform: 'keeta',
                  isAvailable: true,
                  allItemsAvailable: true,
                  missingItemNames: [],
                  subtotalCents: 4490,
                  deliveryFeeCents: 0,
                  serviceFeeCents: 99,
                  freeDeliveryApplied: true,
                  totalCents: 4589,
                  minOrderCents: 2500,
                  meetsMinOrder: true,
                  etaMinMinutes: 20,
                  etaMaxMinutes: 30,
                  isCheapest: true,
                  isFastest: true,
                  deepLinkUrl: 'keeta://restaurant/pizza',
                  webFallbackUrl: 'https://www.mykeeta.com/br/pizza',
                ),
              ],
            );
          }),
        ],
        child: MaterialApp(
          theme: buildComparaFoodTheme(),
          home: const CartSimulatorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Seu simulador está vazio'), findsOneWidget);

    cartNotifier.addItem(
      restaurantId: 'rest-pizza-1',
      restaurantName: 'Cantina Jardins',
      itemId: 'item-margherita',
      itemName: 'Pizza Margherita Clássica',
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppErrorView), findsOneWidget);
    failOnce = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(find.text('Pedir no Keeta →'), findsOneWidget);
  });
}
