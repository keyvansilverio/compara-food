// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import 'location_provider.dart';

const _spQuickPresets = [
  SpLocation(
    label: 'Av. Paulista',
    cep: '01310-100',
    street: 'Avenida Paulista',
    neighborhood: 'Bela Vista',
    latitude: -23.5632,
    longitude: -46.6542,
  ),
  SpLocation(
    label: 'Pinheiros',
    cep: '05422-001',
    street: 'Rua dos Pinheiros',
    neighborhood: 'Pinheiros',
    latitude: -23.5663,
    longitude: -46.6828,
  ),
  SpLocation(
    label: 'Vila Mariana',
    cep: '04101-000',
    street: 'Rua Domingos de Morais',
    neighborhood: 'Vila Mariana',
    latitude: -23.5895,
    longitude: -46.6347,
  ),
  SpLocation(
    label: 'Moema',
    cep: '04077-000',
    street: 'Avenida Ibirapuera',
    neighborhood: 'Moema',
    latitude: -23.6012,
    longitude: -46.6634,
  ),
  SpLocation(
    label: 'Itaim Bibi',
    cep: '04538-132',
    street: 'Rua Joaquim Floriano',
    neighborhood: 'Itaim Bibi',
    latitude: -23.5844,
    longitude: -46.6784,
  ),
  SpLocation(
    label: 'Tatuapé',
    cep: '03308-000',
    street: 'Rua Tuiuti',
    neighborhood: 'Tatuapé',
    latitude: -23.5404,
    longitude: -46.5761,
  ),
];

Future<void> showSpLocationSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => const _SpLocationSheetBody(),
  );
}

class _SpLocationSheetBody extends ConsumerStatefulWidget {
  const _SpLocationSheetBody();

  @override
  ConsumerState<_SpLocationSheetBody> createState() => _SpLocationSheetBodyState();
}

class _SpLocationSheetBodyState extends ConsumerState<_SpLocationSheetBody> {
  final _controller = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitAddress() async {
    final value = _controller.text.trim();
    if (value.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final isCep = RegExp(r'^\d{5}-?\d{3}$').hasMatch(value);
      await ref.read(locationProvider.notifier).resolveAddress(
            cep: isCep ? value : null,
            query: isCep ? null : value,
          );
      ref.invalidate(savedAddressesProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (err) {
      if (mounted) {
        setState(() {
          _errorText = 'Não foi possível validar esse endereço em São Paulo.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(locationProvider);
    final savedAsync = ref.watch(savedAddressesProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Onde você está em São Paulo?',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitAddress(),
              decoration: InputDecoration(
                hintText: 'Digite CEP (ex: 05422-001) ou bairro',
                errorText: _errorText,
                suffixIcon: _submitting
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.check_circle, color: AppColors.primary),
                        onPressed: _submitAddress,
                      ),
              ),
            ),
            savedAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
              data: (saved) {
                if (saved.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    Text('Endereços salvos', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 6),
                    ...saved.take(3).map((addr) {
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.bookmark_outline, color: AppColors.primary),
                        title: Text('${addr.label} · ${addr.neighborhood}'),
                        subtitle: Text(addr.street),
                        onTap: () {
                          ref.read(locationProvider.notifier).setPreset(addr);
                          Navigator.of(context).pop();
                        },
                      );
                    }),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Bairros populares de SP',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _spQuickPresets.map((preset) {
                final isSelected = preset.neighborhood == current.neighborhood;
                return ChoiceChip(
                  avatar: Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: isSelected ? AppColors.primary : AppColors.textMuted,
                  ),
                  label: Text(preset.neighborhood),
                  selected: isSelected,
                  onSelected: (_) {
                    ref.read(locationProvider.notifier).setPreset(preset);
                    Navigator.of(context).pop();
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
