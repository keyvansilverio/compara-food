// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/deep_link_helper.dart';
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
  bool _isFavorite = false;
  bool _checkedFavorite = false;

  @override
  void initState() {
    super.initState();
    _loadFavoriteState();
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
      appBar: AppBar(
        title: const Text('Cardápio Comparado'),
        actions: [
          IconButton(
            tooltip: _isFavorite ? 'Remover favorito' : 'Favoritar',
            icon: Icon(
              _isFavorite ? Icons.favorite : Icons.favorite_border,
              color: _isFavorite ? AppColors.ifood : null,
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
          final grouped = <String, List<MenuItemDetail>>{};
          for (final item in detail.menuItems) {
            grouped.putIfAbsent(item.category, () => []).add(item);
          }
          final cartQtyByItem = <String, int>{};
          if (cart.restaurantId == detail.canonicalId) {
            for (final line in cart.lines) {
              cartQtyByItem[line.canonicalItemId] = line.quantity;
            }
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              Text(
                detail.name,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${detail.addressLine} · ${detail.distanceKm} km · ★ ${detail.avgRating}',
                style: const TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 12),
              Row(
                children: detail.platforms.map((p) {
                  final color = AppColors.forPlatform(p.platform);
                  final syncedTime = p.lastSyncedAt != null
                      ? '${p.lastSyncedAt!.toLocal().hour.toString().padLeft(2, '0')}:${p.lastSyncedAt!.toLocal().minute.toString().padLeft(2, '0')}'
                      : null;
                  return Expanded(
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => openPlatformOrder(
                          api: ref.read(apiClientProvider),
                          canonicalRestaurantId: detail.canonicalId,
                          platform: p.platform,
                          estimatedTotalCents: p.deliveryFeeCents + p.serviceFeeCents,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppColors.labelForPlatform(p.platform),
                                style: TextStyle(fontWeight: FontWeight.w700, color: color),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Entrega: ${p.deliveryFeeCents == 0 ? 'Grátis' : formatBrlFromCents(p.deliveryFeeCents)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              Text(
                                'Mín: ${formatBrlFromCents(p.minOrderCents)}',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                              Text(
                                '${p.etaMinMinutes}-${p.etaMaxMinutes} min',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                              if (syncedTime != null)
                                Text(
                                  'Cotação $syncedTime',
                                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Cardápio comparado nas 3 plataformas',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...grouped.entries.expand((entry) {
                return [
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 6),
                    child: Text(
                      entry.key.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  ...entry.value.map((item) {
                    final qty = cartQtyByItem[item.canonicalItemId] ?? 0;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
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
                                        item.name,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                      ),
                                      if (item.description.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          item.description,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (qty == 0)
                                  FilledButton.tonal(
                                    onPressed: () {
                                      ref.read(cartProvider.notifier).addItem(
                                            restaurantId: detail.canonicalId,
                                            restaurantName: detail.name,
                                            itemId: item.canonicalItemId,
                                            itemName: item.name,
                                          );
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('${item.name} adicionado ao simulador')),
                                      );
                                    },
                                    child: const Text('+ Simular'),
                                  )
                                else
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.remove_circle_outline),
                                        onPressed: () => ref
                                            .read(cartProvider.notifier)
                                            .decrementItem(item.canonicalItemId),
                                      ),
                                      Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      IconButton(
                                        icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
                                        onPressed: () => ref.read(cartProvider.notifier).addItem(
                                              restaurantId: detail.canonicalId,
                                              restaurantName: detail.name,
                                              itemId: item.canonicalItemId,
                                              itemName: item.name,
                                            ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: item.prices.map((pr) {
                                final isBest = pr.platform == item.bestPlatform && pr.isAvailable;
                                final color = AppColors.forPlatform(pr.platform);
                                final hasPromo = pr.isAvailable &&
                                    pr.promoPriceCents != null &&
                                    pr.promoPriceCents! < pr.priceCents;
                                return Chip(
                                  side: BorderSide(color: isBest ? color : const Color(0xFFE2E8F0)),
                                  backgroundColor: isBest ? color.withValues(alpha: 0.08) : Colors.white,
                                  label: pr.isAvailable
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${AppColors.labelForPlatform(pr.platform)}: ',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: isBest ? FontWeight.w700 : FontWeight.w500,
                                                color: color,
                                              ),
                                            ),
                                            if (hasPromo) ...[
                                              Text(
                                                formatBrlFromCents(pr.priceCents),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  decoration: TextDecoration.lineThrough,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            Text(
                                              formatBrlFromCents(pr.effectivePriceCents),
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: isBest ? FontWeight.w700 : FontWeight.w600,
                                                color: color,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Text(
                                          '${AppColors.labelForPlatform(pr.platform)}: Indisponível',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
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
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => context.push('/cart'),
                  icon: const Icon(Icons.calculate_outlined),
                  label: Text('Ver comparativo do carrinho (${cart.totalItems})'),
                ),
              ),
            )
          : null,
    );
  }
}
