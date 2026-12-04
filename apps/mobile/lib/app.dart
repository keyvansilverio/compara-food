// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/theme.dart';
import 'features/cart_simulator/cart_simulator_screen.dart';
import 'features/engagement/engagement_screen.dart';
import 'features/restaurant/restaurant_detail_screen.dart';
import 'features/search/search_screen.dart';

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (_, __) => const SearchScreen(),
    ),
    GoRoute(
      path: '/restaurant/:id',
      builder: (_, state) => RestaurantDetailScreen(
        canonicalId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/cart',
      builder: (_, __) => const CartSimulatorScreen(),
    ),
    GoRoute(
      path: '/engagement',
      builder: (_, __) => const EngagementScreen(),
    ),
  ],
);

class ComparaFoodApp extends StatelessWidget {
  const ComparaFoodApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Compara Food',
      debugShowCheckedModeBanner: false,
      theme: buildComparaFoodTheme(),
      routerConfig: _router,
    );
  }
}
