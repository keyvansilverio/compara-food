import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../core/repositories/compara_repository.dart';

const _defaultPaulista = SpLocation(
  label: 'Av. Paulista',
  cep: '01310-100',
  street: 'Avenida Paulista',
  neighborhood: 'Bela Vista',
  latitude: -23.5632,
  longitude: -46.6542,
);

class LocationNotifier extends StateNotifier<SpLocation> {
  LocationNotifier(this._repo) : super(_defaultPaulista);

  final ComparaRepository _repo;

  Future<void> resolveAddress({String? cep, String? query}) async {
    state = await _repo.resolveAddress(cep: cep, query: query);
  }

  void setPreset(SpLocation preset) {
    state = preset;
  }
}

final locationProvider = StateNotifierProvider<LocationNotifier, SpLocation>((ref) {
  return LocationNotifier(ref.watch(comparaRepositoryProvider));
});

final savedAddressesProvider = FutureProvider<List<SpLocation>>((ref) async {
  final repo = ref.watch(comparaRepositoryProvider);
  try {
    return await repo.fetchSavedAddresses();
  } catch (_) {
    return const [];
  }
});
