import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/cart_estimator.dart';
import '../../core/deep_link_helper.dart';
import '../../core/food_visuals.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/repositories/compara_repository.dart';
import '../../core/theme.dart';
import '../../core/widgets/floating_cart_bar.dart';
import '../../core/widgets/skeleton_loader.dart';
import '../../core/widgets/state_views.dart';
import '../cart_simulator/cart_provider.dart';
import '../search/search_provider.dart';

class RestaurantDetailScreen extends ConsumerStatefulWidget {
  const RestaurantDetailScreen({super.key, required this.canonicalId});

  final String canonicalId;

  @override
  ConsumerState<RestaurantDetailScreen> createState() => _RestaurantDetailScreenState();
}

class _RestaurantDetailScreenState extends ConsumerState<RestaurantDetailScreen> {
  final _dishSearchCtrl = TextEditingController();
  Timer? _dishDebounce;
  String _dishQuery = '';
  String? _selectedCategory;
  bool _isFavorite = false;
  bool _checkedFavorite = false;
  final Set<String> _expandedOffers = {};

  @override
  void initState() {
    super.initState();
    _loadFavoriteState();
  }

  @override
  void dispose() {
    _dishDebounce?.cancel();
    _dishSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFavoriteState() async {
    try {
      final ids = await ref.read(comparaRepositoryProvider).fetchFavoriteIds();
      if (mounted) {
        setState(() {
          _isFavorite = ids.contains(widget.canonicalId);
          _checkedFavorite = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _checkedFavorite = true);
    }
  }

  Future<void> _handleRefresh() async {
    try {
      ref.invalidate(restaurantDetailProvider(widget.canonicalId));
      await Future.wait([
        ref.read(restaurantDetailProvider(widget.canonicalId).future),
        _loadFavoriteState(),
      ]);
    } catch (_) {
      // Estado de erro já é exibido pelo AsyncValue.
    }
  }

  Future<void> _toggleFavorite() async {
    final repo = ref.read(comparaRepositoryProvider);
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    try {
      if (next) {
        await repo.addFavorite(widget.canonicalId);
      } else {
        await repo.removeFavorite(widget.canonicalId);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              next ? 'Restaurante salvo nos favoritos!' : 'Restaurante removido dos favoritos.',
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        setState(() => _isFavorite = !next);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatApiError(err, fallback: 'Erro ao atualizar favorito.'))),
        );
      }
    }
  }

  Future<void> _showCreateAlertSheet(RestaurantDetail detail) async {
    String alertType = 'free_delivery';
    int targetCents = 0;
    String? selectedItemId = detail.menuItems.isNotEmpty ? detail.menuItems.first.canonicalItemId : null;
    final priceCtrl = TextEditingController(
      text: detail.menuItems.isNotEmpty && detail.menuItems.first.bestPriceCents != null
          ? (detail.menuItems.first.bestPriceCents! ~/ 100).toString()
          : '30',
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Criar alerta em ${detail.name}',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'free_delivery', label: Text('Frete baixo')),
                      ButtonSegment(value: 'price_drop', label: Text('Preço de prato')),
                    ],
                    selected: {alertType},
                    onSelectionChanged: (val) => setModalState(() {
                      alertType = val.first;
                    }),
                  ),
                  const SizedBox(height: 12),
                  if (alertType == 'free_delivery') ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Frete grátis (R\$ 0)'),
                          selected: targetCents == 0,
                          onSelected: (_) => setModalState(() => targetCents = 0),
                        ),
                        ChoiceChip(
                          label: const Text('Até R\$ 5,00'),
                          selected: targetCents == 500,
                          onSelected: (_) => setModalState(() => targetCents = 500),
                        ),
                        ChoiceChip(
                          label: const Text('Até R\$ 8,00'),
                          selected: targetCents == 800,
                          onSelected: (_) => setModalState(() => targetCents = 800),
                        ),
                      ],
                    ),
                  ] else if (detail.menuItems.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedItemId,
                      decoration: const InputDecoration(labelText: 'Prato monitorado'),
                      items: detail.menuItems
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.canonicalItemId,
                              child: Text(m.name, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (val) => setModalState(() => selectedItemId = val),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Avisar quando baixar de (R\$)',
                        prefixText: 'R\$ ',
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                      onPressed: () async {
                        try {
                          final parsedReais = int.tryParse(priceCtrl.text.trim()) ?? 30;
                          await ref.read(comparaRepositoryProvider).createAlert(
                                canonicalRestaurantId: detail.canonicalId,
                                alertType: alertType,
                                targetValueCents: alertType == 'free_delivery'
                                    ? targetCents
                                    : (parsedReais.clamp(1, 5000) * 100),
                                canonicalMenuItemId:
                                    alertType == 'price_drop' ? selectedItemId : null,
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Alerta ativado com sucesso!')),
                            );
                          }
                        } catch (err) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  formatApiError(err, fallback: 'Não foi possível criar o alerta.'),
                                ),
                              ),
                            );
                          }
                        }
                      },
                      child: const Text('Ativar alerta'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    priceCtrl.dispose();
  }

  Widget? _buildFloatingCartBar(
    AsyncValue<RestaurantDetail> detailAsync,
    CartState cart,
  ) {
    if (cart.totalItems == 0) return null;

    final detail = detailAsync.valueOrNull;
    final estimate = detail != null ? estimateCartFromDetail(detail, cart) : null;

    final countLabel = '${cart.totalItems} ${cart.totalItems == 1 ? 'item' : 'itens'}';
    final title = estimate != null
        ? '$countLabel · A partir de ${formatBrlFromCents(estimate.minTotalCents)}'
        : '$countLabel no simulador';
    final subtitle = estimate != null
        ? 'Menor total estimado no ${AppColors.labelForPlatform(estimate.bestPlatform)}'
        : (cart.restaurantName ?? 'Compare no carrinho completo');
    final highlightBadge = (estimate != null && estimate.estimatedSavingsCents > 0)
        ? 'Economia estimada de ${formatBrlFromCents(estimate.estimatedSavingsCents)}'
        : null;

    return FloatingCartBar(
      icon: Icons.calculate_outlined,
      title: title,
      subtitle: subtitle,
      highlightBadge: highlightBadge,
      ctaLabel: 'Ver comparativo →',
      onTap: () => context.push('/cart'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(restaurantDetailProvider(widget.canonicalId));
    final cart = ref.watch(cartProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          detailAsync.valueOrNull?.name ?? 'Cardápio Comparado',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          IconButton(
            tooltip: _isFavorite ? 'Remover favorito' : 'Favoritar',
            icon: Icon(
              _isFavorite ? Icons.favorite : Icons.favorite_border,
              color: _isFavorite ? AppColors.primary : null,
            ),
            onPressed: _checkedFavorite ? _toggleFavorite : null,
          ),
          if (detailAsync.hasValue)
            IconButton(
              tooltip: 'Criar alerta de preço ou frete',
              icon: const Icon(Icons.notifications_none),
              onPressed: () => _showCreateAlertSheet(detailAsync.value!),
            ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const RestaurantDetailSkeleton(),
        error: (err, _) => AppErrorView(
          title: 'Erro ao carregar restaurante',
          error: err,
          onRetry: () => ref.invalidate(restaurantDetailProvider(widget.canonicalId)),
        ),
        data: (detail) {
          final allCategories = <String>[];
          for (final item in detail.menuItems) {
            if (!allCategories.contains(item.category)) {
              allCategories.add(item.category);
            }
          }

          final queryNorm = _dishQuery.trim().toLowerCase();
          final filteredItems = detail.menuItems.where((m) {
            if (_selectedCategory != null && m.category != _selectedCategory) {
              return false;
            }
            if (queryNorm.isEmpty) return true;
            return m.name.toLowerCase().contains(queryNorm) ||
                m.description.toLowerCase().contains(queryNorm) ||
                m.category.toLowerCase().contains(queryNorm);
          }).toList();

          final grouped = <String, List<MenuItemDetail>>{};
          for (final item in filteredItems) {
            grouped.putIfAbsent(item.category, () => []).add(item);
          }

          final cartQtyByItem = <String, int>{};
          if (cart.restaurantId == detail.canonicalId) {
            for (final line in cart.lines) {
              cartQtyByItem[line.canonicalItemId] = line.quantity;
            }
          }

          final openPlatforms = detail.platforms.where((p) => p.isOpen).toList();
          final fastestPool = openPlatforms.isNotEmpty ? openPlatforms : detail.platforms;
          final fastest = fastestPool.isNotEmpty
              ? fastestPool.reduce((a, b) => a.etaMinMinutes <= b.etaMinMinutes ? a : b)
              : null;

          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _handleRefresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 120),
              children: [
                // Card resumo do restaurante estilo Toastr
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  detail.name,
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${fastest != null ? '${formatEtaRange(fastest.etaMinMinutes, fastest.etaMaxMinutes).toUpperCase()} • ' : ''}${detail.neighborhood} • ${formatDistanceKm(detail.distanceKm)}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              RatingBadge(rating: detail.avgRating),
                              const SizedBox(height: 3),
                              Text(
                                '${detail.platforms.length} plataformas',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      Text(
                        detail.cuisineTags.join(' • '),
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),

                // Ofertas das plataformas unificadas estilo "All the Offers Shown At Once"
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(
                    children: detail.platforms.map((p) {
                      final color = AppColors.forPlatform(p.platform);
                      final isExpanded = _expandedOffers.contains(p.platform);
                      final offerHeadline = !p.isOpen
                          ? 'Loja fechada no momento'
                          : (p.deliveryFeeCents == 0
                              ? 'Entrega Grátis hoje'
                              : (p.freeDeliveryOverCents != null
                                  ? 'Frete grátis acima de ${formatBrlFromCents(p.freeDeliveryOverCents!)}'
                                  : 'Entrega por ${formatBrlFromCents(p.deliveryFeeCents)}'));
                      final syncedTime =
                          p.lastSyncedAt != null ? formatTimeHm(p.lastSyncedAt!) : null;

                      return Column(
                        children: [
                          Semantics(
                            button: true,
                            label: '$offerHeadline em ${AppColors.labelForPlatform(p.platform)}',
                            child: InkWell(
                              onTap: () => setState(() {
                                if (isExpanded) {
                                  _expandedOffers.remove(p.platform);
                                } else {
                                  _expandedOffers.add(p.platform);
                                }
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: AppColors.primarySoft,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.percent, size: 13, color: AppColors.primary),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        offerHeadline,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      AppColors.labelForPlatform(p.platform),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                        color: color,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                      size: 18,
                                      color: AppColors.textMuted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (isExpanded)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(32, 0, 0, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Serviço ${formatBrlFromCents(p.serviceFeeCents)} · Mín ${formatBrlFromCents(p.minOrderCents)} · ${formatEtaRange(p.etaMinMinutes, p.etaMaxMinutes)}${syncedTime != null ? ' · Cotação $syncedTime' : ''}',
                                      style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () async {
                                      try {
                                        await openPlatformOrder(
                                          api: ref.read(apiClientProvider),
                                          canonicalRestaurantId: detail.canonicalId,
                                          platform: p.platform,
                                          estimatedTotalCents: p.deliveryFeeCents + p.serviceFeeCents,
                                        );
                                      } catch (err) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                formatApiError(
                                                  err,
                                                  fallback: 'Não foi possível abrir o app.',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                                    child: const Text('Abrir', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    }).toList(),
                  ),
                ),

                // Campo "Buscar pratos..." local com debounce leve
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _dishSearchCtrl,
                    onChanged: (val) {
                      _dishDebounce?.cancel();
                      _dishDebounce = Timer(const Duration(milliseconds: 200), () {
                        if (mounted) setState(() => _dishQuery = val);
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Buscar pratos no cardápio...',
                      hintStyle: const TextStyle(fontSize: 14, color: AppColors.textMuted),
                      prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                      suffixIcon: (_dishSearchCtrl.text.isNotEmpty || _dishQuery.isNotEmpty)
                          ? IconButton(
                              tooltip: 'Limpar busca de pratos',
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _dishDebounce?.cancel();
                                _dishSearchCtrl.clear();
                                setState(() => _dishQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ),

                if (allCategories.length > 1)
                  SizedBox(
                    height: 36,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Todos', style: TextStyle(fontSize: 12)),
                            selected: _selectedCategory == null,
                            selectedColor: AppColors.primarySoft,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _selectedCategory = null),
                          ),
                        ),
                        ...allCategories.map(
                          (cat) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(cat, style: const TextStyle(fontSize: 12)),
                              selected: _selectedCategory == cat,
                              selectedColor: AppColors.primarySoft,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) => setState(
                                () => _selectedCategory = _selectedCategory == cat ? null : cat,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (grouped.isEmpty)
                  AppEmptyView(
                    icon: Icons.restaurant_menu_outlined,
                    title: 'Nenhum prato encontrado',
                    subtitle: 'Tente outro termo ou limpe os filtros do cardápio.',
                    actionLabel: (_dishQuery.isNotEmpty || _selectedCategory != null)
                        ? 'Limpar filtros'
                        : null,
                    onAction: () {
                      _dishDebounce?.cancel();
                      _dishSearchCtrl.clear();
                      setState(() {
                        _dishQuery = '';
                        _selectedCategory = null;
                      });
                    },
                  ),

                ...grouped.entries.expand((entry) {
                  return [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Text(
                        entry.key.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    ...entry.value.map((item) {
                      final qty = cartQtyByItem[item.canonicalItemId] ?? 0;
                      return _MenuItemCompareCard(
                        item: item,
                        quantity: qty,
                        onAdd: () => ref.read(cartProvider.notifier).addItem(
                              restaurantId: detail.canonicalId,
                              restaurantName: detail.name,
                              itemId: item.canonicalItemId,
                              itemName: item.name,
                            ),
                        onDecrement: () =>
                            ref.read(cartProvider.notifier).decrementItem(item.canonicalItemId),
                      );
                    }),
                  ];
                }),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: _buildFloatingCartBar(detailAsync, cart),
    );
  }
}

class _MenuItemCompareCard extends StatelessWidget {
  const _MenuItemCompareCard({
    required this.item,
    required this.quantity,
    required this.onAdd,
    required this.onDecrement,
  });

  final MenuItemDetail item;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: quantity > 0 ? AppColors.primary.withValues(alpha: 0.5) : AppColors.border,
          width: quantity > 0 ? 1.4 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: item.prices.map((pr) {
                    final color = AppColors.forPlatform(pr.platform);
                    final isBest = pr.platform == item.bestPlatform && pr.isAvailable;
                    final hasPromo = pr.isAvailable &&
                        pr.promoPriceCents != null &&
                        pr.promoPriceCents! < pr.priceCents;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppColors.labelForPlatform(pr.platform),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                            if (pr.isAvailable) ...[
                              if (hasPromo)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    formatBrlFromCents(pr.priceCents),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      decoration: TextDecoration.lineThrough,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  formatBrlFromCents(pr.effectivePriceCents),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: isBest || hasPromo
                                        ? AppColors.primary
                                        : AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              if (isBest || hasPromo) ...[
                                const SizedBox(height: 2),
                                CouponTag(label: hasPromo ? 'OFERTA' : 'MELHOR'),
                              ],
                            ] else
                              const Text(
                                'Indisp.',
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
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
          const SizedBox(width: 10),
          SizedBox(
            width: 104,
            height: 108,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                FoodThumbnail(
                  hint: '${item.category} ${item.name}',
                  imageUrl: item.imageUrl,
                  width: 100,
                  height: 88,
                  borderRadius: 14,
                ),
                Positioned(
                  bottom: 0,
                  child: quantity == 0
                      ? Semantics(
                          button: true,
                          label: 'Adicionar ${item.name}',
                          child: Material(
                            elevation: 2,
                            borderRadius: BorderRadius.circular(10),
                            color: Colors.white,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: onAdd,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: const Text(
                                  'ADICIONAR',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      : Material(
                          elevation: 2,
                          borderRadius: BorderRadius.circular(10),
                          color: Colors.white,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.primary),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Semantics(
                                  button: true,
                                  label: 'Remover uma unidade de ${item.name}',
                                  child: InkWell(
                                    onTap: onDecrement,
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      child: Text(
                                        '−',
                                        style: TextStyle(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Semantics(
                                  label: '$quantity unidades de ${item.name}',
                                  child: Text(
                                    '$quantity',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Semantics(
                                  button: true,
                                  label: 'Adicionar mais uma unidade de ${item.name}',
                                  child: InkWell(
                                    onTap: onAdd,
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      child: Text(
                                        '+',
                                        style: TextStyle(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
