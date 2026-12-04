// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/repositories/compara_repository.dart';
import '../../core/theme.dart';
import '../../core/widgets/skeleton_loader.dart';
import '../../core/widgets/state_views.dart';
import '../auth/account_sheet.dart';
import '../search/search_provider.dart';

class EngagementScreen extends ConsumerStatefulWidget {
  const EngagementScreen({super.key});

  @override
  ConsumerState<EngagementScreen> createState() => _EngagementScreenState();
}

class _EngagementScreenState extends ConsumerState<EngagementScreen> {
  late Future<EngagementSnapshot> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = ref.read(comparaRepositoryProvider).fetchEngagementSnapshot();
  }

  Future<void> _reload() async {
    setState(() {
      _dataFuture = ref.read(comparaRepositoryProvider).fetchEngagementSnapshot();
    });
    try {
      await _dataFuture;
    } catch (_) {
      // Estado de erro já tratado no FutureBuilder.
    }
  }

  Future<void> _runAction(Future<void> Function() action, {required String errorFallback}) async {
    try {
      await action();
      await _reload();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatApiError(err, fallback: errorFallback))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Favoritos, Histórico e Alertas'),
          actions: [
            IconButton(
              tooltip: 'Conta e Sincronização',
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: () async {
                final changed = await showAccountSheet(context, ref);
                if (changed == true && mounted) {
                  _reload();
                }
              },
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Favoritos'),
              Tab(text: 'Histórico'),
              Tab(text: 'Alertas'),
            ],
          ),
        ),
        body: FutureBuilder<EngagementSnapshot>(
          future: _dataFuture,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const EngagementLoadingSkeleton();
            }
            if (snap.hasError) {
              return AppErrorView(
                title: 'Erro ao carregar seus dados',
                error: snap.error!,
                onRetry: _reload,
              );
            }
            final data = snap.data ?? const EngagementSnapshot();
            return TabBarView(
              children: [
                _buildFavorites(data.favorites),
                _buildHistory(data.history),
                _buildAlerts(data.alerts),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFavorites(List<FavoriteItem> items) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _reload,
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 80),
                AppEmptyView(
                  icon: Icons.favorite_border,
                  title: 'Nenhum favorito salvo',
                  subtitle: 'Toque no coração dentro de um restaurante para salvar aqui.',
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, idx) {
                final item = items[idx];
                return ListTile(
                  leading: const Icon(Icons.favorite, color: AppColors.ifood),
                  title: Text(item.restaurantName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${item.neighborhood} · ★ ${item.avgRating.toStringAsFixed(1)}'),
                  onTap: () => context.push('/restaurant/${item.canonicalRestaurantId}'),
                  trailing: IconButton(
                    tooltip: 'Remover favorito',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _runAction(
                      () => ref.read(comparaRepositoryProvider).removeFavorite(item.canonicalRestaurantId),
                      errorFallback: 'Não foi possível remover dos favoritos.',
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildHistory(List<SearchHistoryItem> items) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _reload,
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 80),
                AppEmptyView(
                  icon: Icons.history,
                  title: 'Nenhuma busca recente',
                  subtitle: 'Suas buscas por restaurantes e pratos aparecem aqui.',
                ),
              ],
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => _runAction(
                          () => ref.read(comparaRepositoryProvider).clearSearchHistory(),
                          errorFallback: 'Não foi possível limpar o histórico.',
                        ),
                        icon: const Icon(Icons.clear_all, size: 18),
                        label: const Text('Limpar histórico'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length,
                    itemBuilder: (_, idx) {
                      final item = items[idx];
                      return ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(item.queryText),
                        trailing: const Icon(Icons.north_west, size: 16),
                        onTap: () {
                          ref.read(searchFilterProvider.notifier).setQuery(item.queryText);
                          context.go('/');
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildAlerts(List<PriceAlertItem> items) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _reload,
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 80),
                AppEmptyView(
                  icon: Icons.notifications_none,
                  title: 'Nenhum alerta ativo',
                  subtitle: 'Crie alertas de frete baixo ou redução de preço nos restaurantes.',
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, idx) {
                final item = items[idx];
                final tipoLabel = item.alertType == 'free_delivery'
                    ? (item.targetValueCents == 0
                        ? 'Frete grátis'
                        : 'Frete até ${formatBrlFromCents(item.targetValueCents)}')
                    : 'Prato até ${formatBrlFromCents(item.targetValueCents)}';
                return ListTile(
                  leading: Icon(
                    item.isActive ? Icons.notifications_active : Icons.notifications_paused_outlined,
                    color: item.isActive ? AppColors.primary : AppColors.textMuted,
                  ),
                  title: Text(item.restaurantName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    item.lastTriggeredAt != null ? '$tipoLabel · Último disparo recente' : tipoLabel,
                  ),
                  onTap: () => context.push('/restaurant/${item.canonicalRestaurantId}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: item.isActive,
                        onChanged: (val) => _runAction(
                          () => ref
                              .read(comparaRepositoryProvider)
                              .toggleAlert(item.id, isActive: val),
                          errorFallback: 'Não foi possível atualizar o alerta.',
                        ),
                      ),
                      IconButton(
                        tooltip: 'Excluir alerta',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _runAction(
                          () => ref.read(comparaRepositoryProvider).deleteAlert(item.id),
                          errorFallback: 'Não foi possível excluir o alerta.',
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
