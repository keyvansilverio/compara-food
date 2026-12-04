// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../auth/account_sheet.dart';
import '../search/search_provider.dart';

class EngagementScreen extends ConsumerStatefulWidget {
  const EngagementScreen({super.key});

  @override
  ConsumerState<EngagementScreen> createState() => _EngagementScreenState();
}

class _EngagementScreenState extends ConsumerState<EngagementScreen> {
  late Future<_EngagementData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadAll();
  }

  Future<_EngagementData> _loadAll() async {
    final api = ref.read(apiClientProvider);
    await api.ensureGuestSession();
    final results = await Future.wait([
      api.dio.get<List<dynamic>>('/v1/favorites'),
      api.dio.get<List<dynamic>>('/v1/history'),
      api.dio.get<List<dynamic>>('/v1/alerts'),
    ]);
    return _EngagementData(
      favorites: (results[0].data ?? [])
          .map((e) => FavoriteItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      history: (results[1].data ?? [])
          .map((e) => SearchHistoryItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      alerts: (results[2].data ?? [])
          .map((e) => PriceAlertItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> _reload() async {
    setState(() {
      _dataFuture = _loadAll();
    });
    await _dataFuture;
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
        body: FutureBuilder<_EngagementData>(
          future: _dataFuture,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Erro ao carregar dados: ${snap.error}'),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _reload, child: const Text('Tentar novamente')),
                  ],
                ),
              );
            }
            final data = snap.data ?? const _EngagementData();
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
    if (items.isEmpty) {
      return const Center(child: Text('Nenhum favorito salvo ainda.'));
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.builder(
        itemCount: items.length,
        itemBuilder: (_, idx) {
          final item = items[idx];
          return ListTile(
            leading: const Icon(Icons.favorite, color: AppColors.ifood),
            title: Text(item.restaurantName, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${item.neighborhood} · ★ ${item.avgRating}'),
            onTap: () => context.push('/restaurant/${item.canonicalRestaurantId}'),
            trailing: IconButton(
              tooltip: 'Remover favorito',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final api = ref.read(apiClientProvider);
                await api.dio.delete<void>('/v1/favorites/${item.canonicalRestaurantId}');
                _reload();
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistory(List<SearchHistoryItem> items) {
    if (items.isEmpty) {
      return const Center(child: Text('Nenhuma busca recente.'));
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    await ref.read(apiClientProvider).dio.delete<void>('/v1/history');
                    _reload();
                  },
                  icon: const Icon(Icons.clear_all, size: 18),
                  label: const Text('Limpar histórico'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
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
    if (items.isEmpty) {
      return const Center(child: Text('Nenhum alerta de preço ou frete ativo.'));
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.builder(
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
                  onChanged: (val) async {
                    await ref.read(apiClientProvider).dio.patch<void>(
                      '/v1/alerts/${item.id}',
                      data: {'is_active': val},
                    );
                    _reload();
                  },
                ),
                IconButton(
                  tooltip: 'Excluir alerta',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await ref.read(apiClientProvider).dio.delete<void>('/v1/alerts/${item.id}');
                    _reload();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EngagementData {
  const _EngagementData({
    this.favorites = const [],
    this.history = const [],
    this.alerts = const [],
  });

  final List<FavoriteItem> favorites;
  final List<SearchHistoryItem> history;
  final List<PriceAlertItem> alerts;
}
