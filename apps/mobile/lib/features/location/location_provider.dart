import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';

const _defaultPaulista = SpLocation(
  label: 'Av. Paulista',
  cep: '01310-100',
  street: 'Avenida Paulista',
  neighborhood: 'Bela Vista',
  latitude: -23.5632,
  longitude: -46.6542,
);

class LocationNotifier extends StateNotifier<SpLocation> {
  LocationNotifier(this._api) : super(_defaultPaulista);

  final ComparaApiClient _api;

  Future<void> resolveAddress({String? cep, String? query}) async {
    await _api.ensureGuestSession();
    final res = await _api.dio.post<Map<String, dynamic>>(
      '/v1/addresses/resolve',
      data: {
        if (cep != null && cep.isNotEmpty) 'cep': cep,
        if (query != null && query.isNotEmpty) 'query': query,
        'label': query ?? cep ?? 'São Paulo',
      },
    );
    state = SpLocation.fromJson(res.data!);
  }

  void setPreset(SpLocation preset) {
    state = preset;
  }
}

final locationProvider = StateNotifierProvider<LocationNotifier, SpLocation>((ref) {
  return LocationNotifier(ref.watch(apiClientProvider));
});

final savedAddressesProvider = FutureProvider<List<SpLocation>>((ref) async {
  final api = ref.watch(apiClientProvider);
  try {
    await api.ensureGuestSession();
    final res = await api.dio.get<List<dynamic>>('/v1/addresses');
    return (res.data ?? [])
        .map((e) => SpLocation.fromJson(e as Map<String, dynamic>))
        .toList();
  } catch (_) {
    return const [];
  }
});
