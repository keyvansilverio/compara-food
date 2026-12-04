// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/food_visuals.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../cart_simulator/cart_provider.dart';
import '../location/location_provider.dart';
import '../location/location_sheet.dart';
import 'search_provider.dart';

const _categoryRow1 = ['Pizza', 'Japonesa', 'Hambúrguer', 'Brasileira'];
const _categoryRow2 = ['Saudável', 'Açaí', 'Lanches', 'Sobremesas'];

class _PromoBannerData {
  const _PromoBannerData({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.cuisine,
    required this.bgColor,
    required this.accentColor,
    required this.iconHint,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final String cta;
  final String cuisine;
  final Color bgColor;
  final Color accentColor;
  final String iconHint;
}

const _promoBanners = [
  _PromoBannerData(
    eyebrow: 'Pizza em SP',
    title: 'Economize no frete',
    subtitle: 'Compare iFood, 99 Food e Keeta',
    cta: 'VER PIZZAS',
    cuisine: 'Pizza',
    bgColor: Color(0xFFFFF7ED),
    accentColor: Color(0xFF9A3412),
    iconHint: 'Pizza',
  ),
  _PromoBannerData(
    eyebrow: 'Sushi & Temaki',
    title: 'Menor preço por prato',
    subtitle: 'Veja promoções lado a lado',
    cta: 'EXPLORAR',
    cuisine: 'Japonesa',
    bgColor: Color(0xFFFFF1F2),
    accentColor: AppColors.primary,
    iconHint: 'Japonesa',
  ),
  _PromoBannerData(
    eyebrow: 'Burger Artesanal',
    title: 'Monte seu carrinho',
    subtitle: 'Descubra onde o total é menor',
    cta: 'COMPARAR',
    cuisine: 'Hambúrguer',
    bgColor: Color(0xFFECFDF5),
    accentColor: Color(0xFF065F46),
    iconHint: 'Hambúrguer',
  ),
];

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchCtrl = TextEditingController();
  final _bannerCtrl = PageController();
  int _bannerPage = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _bannerCtrl.dispose();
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
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopHeader(context, location),
            _buildSearchBar(filter),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async => ref.invalidate(searchResultsProvider),
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _buildPromoCarousel()),
                    SliverToBoxAdapter(child: _buildCategoryGrid(filter)),
                    SliverToBoxAdapter(child: _buildSortHeader(filter)),
                    ...resultsAsync.when(
                      loading: () => const [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: CircularProgressIndicator(),
                            ),
                          ),
                        ),
                      ],
                      error: (err, _) => [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.cloud_off, size: 42, color: AppColors.textMuted),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Não foi possível carregar as ofertas.\n$err',
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                    onPressed: () => ref.invalidate(searchResultsProvider),
                                    child: const Text('Tentar novamente'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      data: (result) {
                        final restaurants = result.restaurants;
                        if (restaurants.isEmpty) {
                          return [
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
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
                              ),
                            ),
                          ];
                        }

                        return [
                          if (result.degradedPlatforms.isNotEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                child: _DegradedBanner(platforms: result.degradedPlatforms),
                              ),
                            ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                            sliver: SliverList.separated(
                              itemCount: restaurants.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (_, idx) => _RestaurantCompareCard(card: restaurants[idx]),
                            ),
                          ),
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(20, 4, 20, 96),
                              child: Text(
                                'Compara Food é um comparador independente sem vínculo oficial com iFood, 99 Food ou Keeta. Os pedidos são concluídos no app escolhido.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ),
                          ),
                        ];
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: cart.totalItems > 0
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => context.push('/cart'),
                  child: Row(
                    children: [
                      const Icon(Icons.shopping_bag_outlined, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${cart.totalItems} ${cart.totalItems == 1 ? 'item' : 'itens'} · ${cart.restaurantName ?? 'Simulador'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Text('Comparar →', style: TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildTopHeader(BuildContext context, SpLocation location) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showSpLocationSheet(context, ref),
              child: Row(
                children: [
                  const Icon(Icons.location_on, size: 26, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                location.neighborhood,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.textPrimary),
                          ],
                        ),
                        const Text(
                          'São Paulo, SP',
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.restaurant_menu, size: 14, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'Compara',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => context.push('/engagement'),
            child: const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xFFF3F4F6),
              child: Icon(Icons.person_outline, size: 20, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(SearchFilterState filter) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: TextField(
        controller: _searchCtrl,
        textInputAction: TextInputAction.search,
        onSubmitted: (val) => ref.read(searchFilterProvider.notifier).setQuery(val),
        decoration: InputDecoration(
          hintText: 'Buscar restaurantes ou pratos...',
          hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          prefixIcon: const Icon(Icons.search, color: AppColors.primary),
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
    );
  }

  Widget _buildPromoCarousel() {
    return Column(
      children: [
        SizedBox(
          height: 126,
          child: PageView.builder(
            controller: _bannerCtrl,
            itemCount: _promoBanners.length,
            onPageChanged: (idx) => setState(() => _bannerPage = idx),
            itemBuilder: (_, idx) {
              final banner = _promoBanners[idx];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => ref.read(searchFilterProvider.notifier).setCuisine(banner.cuisine),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: banner.bgColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                banner.eyebrow,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              Text(
                                banner.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: banner.accentColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                banner.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: banner.accentColor,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  banner.cta,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        FoodThumbnail(
                          hint: banner.iconHint,
                          width: 84,
                          height: 84,
                          borderRadius: 42,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_promoBanners.length, (idx) {
            final active = idx == _bannerPage;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 18 : 6,
              height: 4,
              decoration: BoxDecoration(
                color: active ? AppColors.primary : const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildCategoryGrid(SearchFilterState filter) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        children: [
          const Text(
            'O QUE VOCÊ QUER HOJE?',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: _categoryRow1.map((cat) {
              final selected = filter.cuisine == cat;
              return Expanded(
                child: CategoryAvatar(
                  label: cat,
                  selected: selected,
                  onTap: () => ref
                      .read(searchFilterProvider.notifier)
                      .setCuisine(selected ? null : cat),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Row(
            children: _categoryRow2.map((cat) {
              final selected = filter.cuisine == cat;
              return Expanded(
                child: CategoryAvatar(
                  label: cat,
                  selected: selected,
                  onTap: () => ref
                      .read(searchFilterProvider.notifier)
                      .setCuisine(selected ? null : cat),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSortHeader(SearchFilterState filter) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'TODOS OS RESTAURANTES',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: AppColors.textMuted,
                ),
              ),
              if (filter.cuisine != null) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => ref.read(searchFilterProvider.notifier).setCuisine(null),
                  child: Text(
                    '(${filter.cuisine} ×)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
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
                  label: 'Avaliação',
                  selected: filter.sort == 'rating',
                  onTap: () => ref.read(searchFilterProvider.notifier).setSort('rating'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DegradedBanner extends StatelessWidget {
  const _DegradedBanner({required this.platforms});

  final List<String> platforms;

  @override
  Widget build(BuildContext context) {
    final labels = platforms.map(AppColors.labelForPlatform).join(', ');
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
}

class _SortChip extends StatelessWidget {
  const _SortChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      selectedColor: AppColors.primarySoft,
      labelStyle: TextStyle(
        color: selected ? AppColors.primary : AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    );
  }
}

class _RestaurantCompareCard extends StatelessWidget {
  const _RestaurantCompareCard({required this.card});

  final RestaurantCard card;

  @override
  Widget build(BuildContext context) {
    final fastest = card.platforms.isNotEmpty
        ? card.platforms.reduce((a, b) => a.etaMinMinutes <= b.etaMinMinutes ? a : b)
        : null;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push('/restaurant/${card.canonicalId}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      FoodThumbnail(
                        hint: card.cuisineTags.join(' '),
                        imageUrl: card.imageUrl,
                        width: 86,
                        height: 86,
                        borderRadius: 14,
                      ),
                      if (card.isSponsored)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Patrocinado',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            RatingBadge(rating: card.avgRating),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                fastest != null
                                    ? '${fastest.etaMinMinutes}-${fastest.etaMaxMinutes} min · ${card.distanceKm} km'
                                    : '${card.distanceKm} km',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${card.cuisineTags.take(3).join(', ')} · ${card.neighborhood}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: card.platforms.map((p) {
                  final isBest = p.platform == card.cheapestPlatform;
                  final isFastest = p.platform == card.fastestPlatform;
                  final color = AppColors.forPlatform(p.platform);
                  final total = p.estimatedReferenceTotalCents;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      decoration: BoxDecoration(
                        color: isBest ? color.withValues(alpha: 0.07) : const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isBest ? color : AppColors.border,
                          width: isBest ? 1.4 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppColors.labelForPlatform(p.platform),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            total != null
                                ? formatBrlFromCents(total)
                                : (p.deliveryFeeCents == 0
                                    ? 'Frete Grátis'
                                    : formatBrlFromCents(p.deliveryFeeCents)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                          ),
                          Text(
                            '${p.etaMinMinutes}-${p.etaMaxMinutes} min · ${p.deliveryFeeCents == 0 ? 'Grátis' : formatBrlFromCents(p.deliveryFeeCents)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                          ),
                          if (isBest || isFastest)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: CouponTag(
                                label: isBest ? 'Mais barato' : 'Mais rápido',
                                color: isBest ? AppColors.couponBg : AppColors.textMuted,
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
