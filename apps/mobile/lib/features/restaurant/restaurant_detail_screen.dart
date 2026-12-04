// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/deep_link_helper.dart';
import '../../core/food_visuals.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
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
  String _dishQuery = '';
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
    _dishSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFavoriteState() async {
    try {
      final api = ref.read(apiClientProvider);
      await api.ensureGuestSession();
      final res = await api.dio.get<List<dynamic>>('/v1/favorites');
      final ids = (res.data ?? [])
          .map((e) => (e as Map<String, dynamic>)['canonical_restaurant_id'] as String)
          .toSet();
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

  Future<void> _toggleFavorite() async {
    final api = ref.read(apiClientProvider);
    await api.ensureGuestSession();
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    try {
      if (next) {
        await api.dio.post<void>(
          '/v1/favorites',
          data: {'canonical_restaurant_id': widget.canonicalId},
        );
      } else {
        await api.dio.delete<void>('/v1/favorites/${widget.canonicalId}');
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
          SnackBar(content: Text('Erro ao atualizar favorito: $err')),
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
                        final api = ref.read(apiClientProvider);
                        await api.ensureGuestSession();
                        final parsedReais = int.tryParse(priceCtrl.text.trim()) ?? 30;
                        final payload = {
                          'canonical_restaurant_id': detail.canonicalId,
                          'alert_type': alertType,
                          'target_value_cents': alertType == 'free_delivery'
                              ? targetCents
                              : (parsedReais.clamp(1, 5000) * 100),
                          if (alertType == 'price_drop' && selectedItemId != null)
                            'canonical_menu_item_id': selectedItemId,
                        };
                        await api.dio.post<void>('/v1/alerts', data: payload);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Alerta ativado com sucesso!')),
                          );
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
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Erro ao carregar restaurante: $err')),
        data: (detail) {
          final queryNorm = _dishQuery.trim().toLowerCase();
          final filteredItems = queryNorm.isEmpty
              ? detail.menuItems
              : detail.menuItems
                  .where(
                    (m) =>
                        m.name.toLowerCase().contains(queryNorm) ||
                        m.description.toLowerCase().contains(queryNorm) ||
                        m.category.toLowerCase().contains(queryNorm),
                  )
                  .toList();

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

          final fastest = detail.platforms.isNotEmpty
              ? detail.platforms.reduce((a, b) => a.etaMinMinutes <= b.etaMinMinutes ? a : b)
              : null;

          return ListView(
            padding: const EdgeInsets.only(bottom: 100),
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
                                '${fastest != null ? '${fastest.etaMinMinutes}-${fastest.etaMaxMinutes} MIN • ' : ''}${detail.neighborhood} • ${detail.distanceKm} km',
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
                    final offerHeadline = p.deliveryFeeCents == 0
                        ? 'Entrega Grátis hoje'
                        : (p.freeDeliveryOverCents != null
                            ? 'Frete grátis acima de ${formatBrlFromCents(p.freeDeliveryOverCents!)}'
                            : 'Entrega por ${formatBrlFromCents(p.deliveryFeeCents)}');
                    final syncedTime = p.lastSyncedAt != null
                        ? '${p.lastSyncedAt!.toLocal().hour.toString().padLeft(2, '0')}:${p.lastSyncedAt!.toLocal().minute.toString().padLeft(2, '0')}'
                        : null;

                    return Column(
                      children: [
                        InkWell(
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
                        if (isExpanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(32, 0, 0, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Serviço ${formatBrlFromCents(p.serviceFeeCents)} · Mín ${formatBrlFromCents(p.minOrderCents)} · ${p.etaMinMinutes}-${p.etaMaxMinutes} min${syncedTime != null ? ' · Cotação $syncedTime' : ''}',
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => openPlatformOrder(
                                    api: ref.read(apiClientProvider),
                                    canonicalRestaurantId: detail.canonicalId,
                                    platform: p.platform,
                                    estimatedTotalCents: p.deliveryFeeCents + p.serviceFeeCents,
                                  ),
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

              // Campo "Buscar pratos..." local
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _dishSearchCtrl,
                  onChanged: (val) => setState(() => _dishQuery = val),
                  decoration: InputDecoration(
                    hintText: 'Buscar pratos no cardápio...',
                    hintStyle: const TextStyle(fontSize: 14, color: AppColors.textMuted),
                    prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                    suffixIcon: _dishQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _dishSearchCtrl.clear();
                              setState(() => _dishQuery = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),

              if (grouped.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Nenhum prato encontrado para essa busca.')),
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
                    return Container(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: qty > 0 ? AppColors.primary.withValues(alpha: 0.5) : AppColors.border,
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
                                                Text(
                                                  formatBrlFromCents(pr.priceCents),
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    decoration: TextDecoration.lineThrough,
                                                    color: AppColors.textMuted,
                                                  ),
                                                ),
                                              Text(
                                                formatBrlFromCents(pr.effectivePriceCents),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: isBest || hasPromo
                                                      ? AppColors.primary
                                                      : AppColors.textPrimary,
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
                            width: 106,
                            height: 108,
                            child: Stack(
                              alignment: Alignment.topCenter,
                              children: [
                                FoodThumbnail(
                                  hint: '${item.category} ${item.name}',
                                  imageUrl: item.imageUrl,
                                  width: 104,
                                  height: 90,
                                  borderRadius: 14,
                                ),
                                Positioned(
                                  bottom: 0,
                                  child: qty == 0
                                      ? Material(
                                          elevation: 2,
                                          borderRadius: BorderRadius.circular(10),
                                          color: Colors.white,
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(10),
                                            onTap: () {
                                              ref.read(cartProvider.notifier).addItem(
                                                    restaurantId: detail.canonicalId,
                                                    restaurantName: detail.name,
                                                    itemId: item.canonicalItemId,
                                                    itemName: item.name,
                                                  );
                                            },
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
                                                InkWell(
                                                  onTap: () => ref
                                                      .read(cartProvider.notifier)
                                                      .decrementItem(item.canonicalItemId),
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
                                                Text(
                                                  '$qty',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                                InkWell(
                                                  onTap: () => ref.read(cartProvider.notifier).addItem(
                                                        restaurantId: detail.canonicalId,
                                                        restaurantName: detail.name,
                                                        itemId: item.canonicalItemId,
                                                        itemName: item.name,
                                                      ),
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
                  }),
                ];
              }),
            ],
          );
        },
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
                      const Icon(Icons.calculate_outlined, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${cart.totalItems} ${cart.totalItems == 1 ? 'item' : 'itens'} no simulador',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Text('Ver comparativo →', style: TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
