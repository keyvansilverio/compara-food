import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/food_visuals.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/widgets/floating_cart_bar.dart';
import '../../core/widgets/skeleton_loader.dart';
import '../../core/widgets/state_views.dart';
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
  Timer? _searchDebounce;
  int _bannerPage = 0;
  bool _hasTypedText = false;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _bannerCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _hasTypedText = value.isNotEmpty);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      ref.read(searchFilterProvider.notifier).setQuery(value);
    });
  }

  void _clearAllFilters() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() => _hasTypedText = false);
    ref.read(searchFilterProvider.notifier).resetFilters();
  }

  Future<void> _handleRefresh() async {
    try {
      ref.invalidate(searchResultsProvider);
      await ref.read(searchResultsProvider.future);
    } catch (_) {
      // Estado de erro já é exibido pelo AsyncValue.
    }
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
        setState(() => _hasTypedText = next.query.isNotEmpty);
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
                onRefresh: _handleRefresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(child: _buildPromoCarousel()),
                    SliverToBoxAdapter(child: _buildCategoryGrid(filter)),
                    SliverToBoxAdapter(child: _buildSortHeader(filter)),
                    ...resultsAsync.when(
                      loading: () => const [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
                          sliver: SliverToBoxAdapter(
                            child: SearchLoadingSkeleton(),
                          ),
                        ),
                      ],
                      error: (err, _) => [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 32),
                            child: AppErrorView(
                              title: 'Não foi possível carregar as ofertas',
                              error: err,
                              onRetry: () => ref.invalidate(searchResultsProvider),
                            ),
                          ),
                        ),
                      ],
                      data: (result) {
                        final restaurants = filter.openOnly
                            ? result.restaurants
                                .where((r) => r.platforms.any((p) => p.isOpen))
                                .toList()
                            : result.restaurants;

                        if (restaurants.isEmpty) {
                          return [
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 32),
                                child: AppEmptyView(
                                  icon: Icons.storefront_outlined,
                                  title: 'Nenhum restaurante encontrado',
                                  subtitle: filter.hasActiveFilters
                                      ? 'Tente ajustar a busca ou limpar os filtros ativos para ver mais opções em ${location.neighborhood}.'
                                      : 'Ainda não há restaurantes disponíveis nessa região de SP.',
                                  actionLabel: filter.hasActiveFilters ? 'Limpar filtros' : null,
                                  onAction: filter.hasActiveFilters ? _clearAllFilters : null,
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
          ? FloatingCartBar(
              icon: Icons.shopping_bag_outlined,
              title: '${cart.totalItems} ${cart.totalItems == 1 ? 'item' : 'itens'} · ${cart.restaurantName ?? 'Simulador'}',
              subtitle: 'Toque para comparar o total completo',
              ctaLabel: 'Comparar →',
              onTap: () => context.push('/cart'),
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
            child: Semantics(
              button: true,
              label: 'Localização atual: ${location.neighborhood}, São Paulo. Toque para alterar',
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
          ),
          ExcludeSemantics(
            child: Container(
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
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Abrir favoritos, histórico e alertas',
            child: Tooltip(
              message: 'Favoritos, histórico e alertas',
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => context.push('/engagement'),
                child: const CircleAvatar(
                  radius: 18,
                  backgroundColor: Color(0xFFF3F4F6),
                  child: Icon(Icons.person_outline, size: 20, color: AppColors.textPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(SearchFilterState filter) {
    final showClear = _hasTypedText || filter.query.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Semantics(
        textField: true,
        label: 'Buscar restaurantes ou pratos',
        child: TextField(
          controller: _searchCtrl,
          textInputAction: TextInputAction.search,
          onChanged: _onSearchChanged,
          onSubmitted: (val) {
            _searchDebounce?.cancel();
            ref.read(searchFilterProvider.notifier).setQuery(val);
          },
          decoration: InputDecoration(
            hintText: 'Buscar restaurantes ou pratos...',
            hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
            prefixIcon: const Icon(Icons.search, color: AppColors.primary),
            suffixIcon: showClear
                ? IconButton(
                    tooltip: 'Limpar busca',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchDebounce?.cancel();
                      _searchCtrl.clear();
                      setState(() => _hasTypedText = false);
                      ref.read(searchFilterProvider.notifier).setQuery('');
                    },
                  )
                : null,
          ),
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
                child: Semantics(
                  button: true,
                  label: '${banner.eyebrow}. ${banner.title}. ${banner.subtitle}',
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
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
                            width: 80,
                            height: 80,
                            borderRadius: 40,
                          ),
                        ],
                      ),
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
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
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
              if (filter.cuisine != null)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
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
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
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
                  const SizedBox(width: 8),
                  _SortChip(
                    label: 'Abertos agora',
                    selected: filter.openOnly,
                    onTap: () => ref.read(searchFilterProvider.notifier).setOpenOnly(!filter.openOnly),
                  ),
                  if (filter.hasActiveFilters) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      label: const Text('Limpar', style: TextStyle(fontSize: 12)),
                      avatar: const Icon(Icons.close, size: 14, color: AppColors.primary),
                      side: const BorderSide(color: AppColors.border),
                      visualDensity: VisualDensity.compact,
                      onPressed: _clearAllFilters,
                    ),
                  ],
                ],
              ),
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
    return Semantics(
      liveRegion: true,
      child: Container(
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

  int _estimatedSavingsCents() {
    final totals = card.platforms
        .where((p) => p.isOpen && p.estimatedReferenceTotalCents != null)
        .map((p) => p.estimatedReferenceTotalCents!)
        .toList();
    if (totals.length < 2) return 0;
    totals.sort();
    return totals.last - totals.first;
  }

  @override
  Widget build(BuildContext context) {
    final openPlatforms = card.platforms.where((p) => p.isOpen).toList();
    final fastestPool = openPlatforms.isNotEmpty ? openPlatforms : card.platforms;
    final fastest = fastestPool.isNotEmpty
        ? fastestPool.reduce((a, b) => a.etaMinMinutes <= b.etaMinMinutes ? a : b)
        : null;
    final savingsCents = _estimatedSavingsCents();
    final allClosed = card.platforms.isNotEmpty && openPlatforms.isEmpty;

    return Semantics(
      button: true,
      label: '${card.name}, nota ${card.avgRating.toStringAsFixed(1)}, bairro ${card.neighborhood}, ${formatDistanceKm(card.distanceKm)}',
      child: Card(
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
                          width: 82,
                          height: 82,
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
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  card.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              if (allClosed) ...[
                                const SizedBox(width: 6),
                                const CouponTag(label: 'Fechado', color: AppColors.textMuted),
                              ],
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              RatingBadge(rating: card.avgRating),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  fastest != null
                                      ? '${formatEtaRange(fastest.etaMinMinutes, fastest.etaMaxMinutes)} · ${formatDistanceKm(card.distanceKm)}'
                                      : formatDistanceKm(card.distanceKm),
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
                          if (savingsCents >= 100 && card.cheapestPlatform != null) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.successSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Economize até ${formatBrlFromCents(savingsCents)} no ${AppColors.labelForPlatform(card.cheapestPlatform!)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                ),
                              ),
                            ),
                          ],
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
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        decoration: BoxDecoration(
                          color: !p.isOpen
                              ? const Color(0xFFF3F4F6)
                              : (isBest ? color.withValues(alpha: 0.08) : const Color(0xFFF9FAFB)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isBest && p.isOpen ? color : AppColors.border,
                            width: isBest && p.isOpen ? 1.4 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppColors.labelForPlatform(p.platform),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: p.isOpen ? color : AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                !p.isOpen
                                    ? 'Fechado'
                                    : (total != null
                                        ? formatBrlFromCents(total)
                                        : (p.deliveryFeeCents == 0
                                            ? 'Frete Grátis'
                                            : formatBrlFromCents(p.deliveryFeeCents))),
                                maxLines: 1,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: p.isOpen ? AppColors.textPrimary : AppColors.textMuted,
                                ),
                              ),
                            ),
                            if (p.isOpen) ...[
                              const SizedBox(height: 2),
                              Text(
                                '${p.etaMinMinutes}-${p.etaMaxMinutes} min',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  p.deliveryFeeCents == 0
                                      ? 'Frete grátis'
                                      : 'Frete ${formatBrlFromCents(p.deliveryFeeCents)}',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: p.deliveryFeeCents == 0
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: p.deliveryFeeCents == 0
                                        ? AppColors.success
                                        : AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                            if (p.isOpen && (isBest || isFastest))
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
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
      ),
    );
  }
}
