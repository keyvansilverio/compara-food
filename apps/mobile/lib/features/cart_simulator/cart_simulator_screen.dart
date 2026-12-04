// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/deep_link_helper.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import 'cart_provider.dart';

class CartSimulatorScreen extends ConsumerWidget {
  const CartSimulatorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final comparisonAsync = ref.watch(cartComparisonProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulador de Carrinho'),
        actions: [
          if (cart.lines.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(cartProvider.notifier).clear(),
              child: const Text('Limpar'),
            ),
        ],
      ),
      body: cart.lines.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Adicione pratos de um restaurante para comparar o carrinho completo.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  cart.restaurantName ?? '',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                ...cart.lines.map(
                  (line) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(line.name),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => ref.read(cartProvider.notifier).decrementItem(line.canonicalItemId),
                        ),
                        Text('${line.quantity}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () => ref.read(cartProvider.notifier).addItem(
                                restaurantId: cart.restaurantId!,
                                restaurantName: cart.restaurantName!,
                                itemId: line.canonicalItemId,
                                itemName: line.name,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 24),
                comparisonAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Text('Erro ao simular carrinho: $err'),
                  data: (result) {
                    if (result == null) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (result.potentialSavingsCents > 0 && result.bestPlatform != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.primary),
                            ),
                            child: Text(
                              'Economize até ${formatBrlFromCents(result.potentialSavingsCents)} pedindo no ${AppColors.labelForPlatform(result.bestPlatform!)}!',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ...result.platforms.map((p) {
                          final color = AppColors.forPlatform(p.platform);
                          final missingMinCents = p.minOrderCents - p.subtotalCents;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: p.isCheapest ? color : const Color(0xFFE2E8F0),
                                width: p.isCheapest ? 2 : 1,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        AppColors.labelForPlatform(p.platform),
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: color,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (p.isCheapest) const Chip(label: Text('Menor Total')),
                                      if (p.isFastest)
                                        const Padding(
                                          padding: EdgeInsets.only(left: 6),
                                          child: Chip(label: Text('Mais Rápido')),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  _PriceLine('Subtotal', formatBrlFromCents(p.subtotalCents)),
                                  _PriceLine(
                                    'Entrega',
                                    p.freeDeliveryApplied
                                        ? 'Grátis (meta atingida)'
                                        : formatBrlFromCents(p.deliveryFeeCents),
                                  ),
                                  _PriceLine('Taxa de serviço', formatBrlFromCents(p.serviceFeeCents)),
                                  const Divider(height: 16),
                                  _PriceLine(
                                    'Total estimado',
                                    formatBrlFromCents(p.totalCents),
                                    bold: true,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Prazo: ${p.etaMinMinutes}-${p.etaMaxMinutes} min · Pedido mínimo: ${formatBrlFromCents(p.minOrderCents)}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                  if (!p.meetsMinOrder && p.subtotalCents > 0 && missingMinCents > 0) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Falta ${formatBrlFromCents(missingMinCents)} para atingir o pedido mínimo',
                                      style: const TextStyle(
                                        color: Color(0xFFB45309),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                  if (!p.allItemsAvailable) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      'Indisponível nesta plataforma: ${p.missingItemNames.join(', ')}',
                                      style: const TextStyle(
                                        color: Color(0xFFB91C1C),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(backgroundColor: color),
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
                                                    SnackBar(content: Text('Não foi possível abrir o app: $err')),
                                                  );
                                                }
                                              }
                                            }
                                          : null,
                                      child: Text('Pedir no ${AppColors.labelForPlatform(p.platform)}'),
                                    ),
                                  ),
                                ],
                              ),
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
    );
  }
}

class _PriceLine extends StatelessWidget {
  const _PriceLine(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
      fontSize: bold ? 16 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(value, style: style)],
      ),
    );
  }
}
