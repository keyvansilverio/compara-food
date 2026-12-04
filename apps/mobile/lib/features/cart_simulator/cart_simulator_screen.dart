// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/deep_link_helper.dart';
import '../../core/food_visuals.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/widgets/skeleton_loader.dart';
import '../../core/widgets/state_views.dart';
import 'cart_provider.dart';

class CartSimulatorScreen extends ConsumerStatefulWidget {
  const CartSimulatorScreen({super.key});

  @override
  ConsumerState<CartSimulatorScreen> createState() => _CartSimulatorScreenState();
}

class _CartSimulatorScreenState extends ConsumerState<CartSimulatorScreen> {
  final Set<String> _expandedPlatforms = {};

  Future<void> _handleRefresh() async {
    try {
      ref.invalidate(cartComparisonProvider);
      await ref.read(cartComparisonProvider.future);
    } catch (_) {
      // Estado de erro já é exibido pelo AsyncValue.
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final comparisonAsync = ref.watch(cartComparisonProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          cart.restaurantName ?? 'Simulador de Carrinho',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        actions: [
          if (cart.lines.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(cartProvider.notifier).clear(),
              child: const Text('Limpar', style: TextStyle(color: AppColors.primary)),
            ),
        ],
      ),
      body: cart.lines.isEmpty
          ? const AppEmptyView(
              icon: Icons.shopping_bag_outlined,
              title: 'Seu simulador está vazio',
              subtitle: 'Adicione pratos de um restaurante para comparar o carrinho completo entre iFood, 99 Food e Keeta.',
            )
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  // Card branco superior com os itens selecionados (estilo Toastr)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ITENS DO CARRINHO',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...cart.lines.map(
                          (line) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    line.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Semantics(
                                        button: true,
                                        label: 'Remover uma unidade de ${line.name}',
                                        child: InkWell(
                                          onTap: () => ref
                                              .read(cartProvider.notifier)
                                              .decrementItem(line.canonicalItemId),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                            child: Text(
                                              '−',
                                              style: TextStyle(
                                                color: AppColors.success,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${line.quantity}',
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                      ),
                                      Semantics(
                                        button: true,
                                        label: 'Adicionar mais uma unidade de ${line.name}',
                                        child: InkWell(
                                          onTap: () => ref.read(cartProvider.notifier).addItem(
                                                restaurantId: cart.restaurantId!,
                                                restaurantName: cart.restaurantName!,
                                                itemId: line.canonicalItemId,
                                                itemName: line.name,
                                              ),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                            child: Text(
                                              '+',
                                              style: TextStyle(
                                                color: AppColors.success,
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
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  comparisonAsync.when(
                    loading: () => const CartComparisonSkeleton(),
                    error: (err, _) => AppErrorView(
                      title: 'Erro ao simular carrinho',
                      error: err,
                      onRetry: () => ref.invalidate(cartComparisonProvider),
                    ),
                    data: (result) {
                      if (result == null) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (result.potentialSavingsCents > 0 && result.bestPlatform != null)
                            Semantics(
                              liveRegion: true,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: AppColors.successSoft,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.success),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.savings_outlined, color: AppColors.success, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Economize até ${formatBrlFromCents(result.potentialSavingsCents)} pedindo no ${AppColors.labelForPlatform(result.bestPlatform!)}!',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.success,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ...result.platforms.map((p) {
                            final color = AppColors.forPlatform(p.platform);
                            final missingMinCents = p.minOrderCents - p.subtotalCents;
                            final isExpanded = _expandedPlatforms.contains(p.platform);

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: p.isCheapest ? color : AppColors.border,
                                  width: p.isCheapest ? 1.8 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          AppColors.labelForPlatform(p.platform),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: color,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          formatBrlFromCents(p.totalCents),
                                          style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Icon(
                                        p.freeDeliveryApplied ? Icons.local_offer : Icons.delivery_dining,
                                        size: 15,
                                        color: p.freeDeliveryApplied ? AppColors.success : AppColors.textMuted,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          p.freeDeliveryApplied
                                              ? 'Frete grátis aplicado'
                                              : 'Entrega ${formatBrlFromCents(p.deliveryFeeCents)} · Serviço ${formatBrlFromCents(p.serviceFeeCents)}',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: p.freeDeliveryApplied
                                                ? AppColors.success
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                      if (p.isCheapest || p.isFastest) ...[
                                        const SizedBox(width: 6),
                                        CouponTag(
                                          label: p.isCheapest ? 'MENOR TOTAL' : 'MAIS RÁPIDO',
                                          color: p.isCheapest ? AppColors.couponBg : AppColors.textMuted,
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${cart.totalItems} ${cart.totalItems == 1 ? 'item' : 'itens'} · ${formatEtaRange(p.etaMinMinutes, p.etaMaxMinutes)}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                  if (!p.meetsMinOrder && p.subtotalCents > 0 && missingMinCents > 0) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Falta ${formatBrlFromCents(missingMinCents)} para atingir o pedido mínimo (${formatBrlFromCents(p.minOrderCents)})',
                                      style: const TextStyle(
                                        color: Color(0xFFB45309),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                  if (!p.allItemsAvailable) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Indisponível nesta plataforma: ${p.missingItemNames.join(', ')}',
                                      style: const TextStyle(
                                        color: Color(0xFFB91C1C),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                  if (isExpanded) ...[
                                    const Divider(height: 18),
                                    _PriceLine('Subtotal dos pratos', formatBrlFromCents(p.subtotalCents)),
                                    _PriceLine(
                                      'Entrega',
                                      p.freeDeliveryApplied
                                          ? 'Grátis'
                                          : formatBrlFromCents(p.deliveryFeeCents),
                                    ),
                                    _PriceLine('Taxa de serviço', formatBrlFromCents(p.serviceFeeCents)),
                                    _PriceLine('Pedido mínimo', formatBrlFromCents(p.minOrderCents)),
                                  ],
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Semantics(
                                        button: true,
                                        label: '${isExpanded ? 'Recolher' : 'Ver'} detalhes de ${AppColors.labelForPlatform(p.platform)}',
                                        child: TextButton.icon(
                                          onPressed: () => setState(() {
                                            if (isExpanded) {
                                              _expandedPlatforms.remove(p.platform);
                                            } else {
                                              _expandedPlatforms.add(p.platform);
                                            }
                                          }),
                                          icon: Icon(
                                            isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                            size: 18,
                                          ),
                                          label: const Text('Detalhes'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: FilledButton(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: color,
                                            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                          onPressed: p.allItemsAvailable
                                              ? () async {
                                                  try {
                                                    await openPlatformOrder(
                                                      api: ref.read(apiClientProvider),
                                                      canonicalRestaurantId: result.canonicalRestaurantId,
                                                      platform: p.platform,
                                                      estimatedTotalCents: p.totalCents,
                                                    );
                                                  } catch (err) {
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            formatApiError(
                                                              err,
                                                              fallback: 'Não foi possível abrir o app escolhido.',
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  }
                                                }
                                              : null,
                                          child: Text(
                                            'Pedir no ${AppColors.labelForPlatform(p.platform)} →',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w800),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 8),
                          const Text(
                            'A finalização e pagamento do pedido acontecem diretamente no app escolhido.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}

class _PriceLine extends StatelessWidget {
  const _PriceLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ),
          const SizedBox(width: 8),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
