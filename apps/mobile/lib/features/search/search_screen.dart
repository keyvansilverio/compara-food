// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../cart_simulator/cart_provider.dart';
import '../location/location_provider.dart';
import '../location/location_sheet.dart';
import 'search_provider.dart';

const _cuisineFilters = <String>[
  'Japonesa',
  'Pizza',
  'Hambúrguer',
  'Brasileira',
  'Saudável',
  'Açaí',
];

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(locationProvider);
    final filter = ref.watch(searchFilterProvider);
    final resultsAsync = ref.watch(searchResultsProvider);
    final cart = ref.watch(cartProvider);

    ref.listen<SearchFilterState>(searchFilterProvider, (prev, next) {
      if (prev?.query != next.query && _searchCtrl.text != next.query) {
        _searchCtrl.text = next.query;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Compara Food',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            InkWell(
              onTap: () => showSpLocationSheet(context, ref),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on, size: 14, color: AppColors.primary),
                  const SizedBox(width: 4),
                  Text(
                    '${location.neighborhood}, São Paulo',
                    style: const TextStyle(fontSize: 13, color: AppColors.primary),
                  ),
                  const Icon(Icons.keyboard_arrow_down, size: 16, color: AppColors.primary),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Favoritos e Alertas',
            icon: const Icon(Icons.bookmark_border),
            onPressed: () => context.push('/engagement'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) => ref.read(searchFilterProvider.notifier).setQuery(val),
              decoration: InputDecoration(
                hintText: 'Buscar prato, restaurante ou culinária...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: filter.query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          ref.read(searchFilterProvider.notifier).setQuery('');
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _SortChip(
                  label: 'Menor preço',
                  selected: filter.sort == 'best_price',
                  onTap: () => ref.read(searchFilterProvider.notifier).setSort('best_price'),
                ),
                const SizedBox(width: 8),
                _SortChip(
                  label: 'Mais rápido',
                  selected: filter.sort == 'fastest',
                  onTap: () => ref.read(searchFilterProvider.notifier).setSort('fastest'),
                ),
                const SizedBox(width: 8),
                _SortChip(
                  label: 'Frete grátis',
                  selected: filter.sort == 'free_delivery',
                  onTap: () => ref.read(searchFilterProvider.notifier).setSort('free_delivery'),
                ),
                const SizedBox(width: 8),
                _SortChip(
                  label: 'Melhor avaliação',
                  selected: filter.sort == 'rating',
                  onTap: () => ref.read(searchFilterProvider.notifier).setSort('rating'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterChip(
                  label: const Text('Todos'),
                  selected: filter.cuisine == null,
                  onSelected: (_) => ref.read(searchFilterProvider.notifier).setCuisine(null),
                ),
                ..._cuisineFilters.map((cuisine) {
                  final selected = filter.cuisine == cuisine;
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FilterChip(
                      label: Text(cuisine),
                      selected: selected,
                      onSelected: (_) => ref
                          .read(searchFilterProvider.notifier)
                          .setCuisine(selected ? null : cuisine),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: resultsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off, size: 42, color: AppColors.textMuted),
                      const SizedBox(height: 12),
                      Text('Não foi possível carregar as ofertas.\n$err', textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => ref.invalidate(searchResultsProvider),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (result) {
                final restaurants = result.restaurants;
                if (restaurants.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Nenhum restaurante encontrado nessa região de SP.'),
                          if (filter.query.isNotEmpty || filter.cuisine != null) ...[
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                ref.read(searchFilterProvider.notifier).setQuery('');
                                ref.read(searchFilterProvider.notifier).setCuisine(null);
                              },
                              child: const Text('Limpar filtros'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(searchResultsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: restaurants.length + (result.degradedPlatforms.isNotEmpty ? 2 : 1),
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, idx) {
                      var offsetIdx = idx;
                      if (result.degradedPlatforms.isNotEmpty) {
                        if (idx == 0) {
                          final labels = result.degradedPlatforms
                              .map(AppColors.labelForPlatform)
                              .join(', ');
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF59E0B)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFB45309)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Instabilidade temporária em $labels. Exibindo demais plataformas disponíveis.',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        offsetIdx -= 1;
                      }

                      if (offsetIdx >= restaurants.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Compara Food é um comparador independente sem vínculo oficial com iFood, 99 Food ou Keeta. Os pedidos são concluídos no app escolhido.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                          ),
                        );
                      }

                      return _RestaurantCompareCard(card: restaurants[offsetIdx]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: cart.totalItems > 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => context.push('/cart'),
                  icon: const Icon(Icons.shopping_bag_outlined),
                  label: Text(
                    'Simular carrinho (${cart.totalItems} ${cart.totalItems == 1 ? 'item' : 'itens'})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _RestaurantCompareCard extends StatelessWidget {
  const _RestaurantCompareCard({required this.card});

  final RestaurantCard card;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/restaurant/${card.canonicalId}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      card.name,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  if (card.isSponsored)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Patrocinado',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${card.cuisineTags.take(2).join(' • ')} · ${card.neighborhood} (${card.distanceKm} km) · ★ ${card.avgRating}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Row(
                children: card.platforms.map((p) {
                  final isBest = p.platform == card.cheapestPlatform;
                  final isFastest = p.platform == card.fastestPlatform;
                  final color = AppColors.forPlatform(p.platform);
                  final total = p.estimatedReferenceTotalCents;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isBest ? color.withValues(alpha: 0.08) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isBest ? color : const Color(0xFFE2E8F0),
                          width: isBest ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppColors.labelForPlatform(p.platform),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            total != null
                                ? formatBrlFromCents(total)
                                : 'Frete ${p.deliveryFeeCents == 0 ? 'Grátis' : formatBrlFromCents(p.deliveryFeeCents)}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          Text(
                            '${p.etaMinMinutes}-${p.etaMaxMinutes} min · ${p.deliveryFeeCents == 0 ? 'Grátis' : 'Frete ${formatBrlFromCents(p.deliveryFeeCents)}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                          ),
                          if (isBest || isFastest)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                isBest ? 'Mais barato' : 'Mais rápido',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isBest ? AppColors.primary : AppColors.textPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
