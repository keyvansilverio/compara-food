// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';

Future<bool?> showAccountSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _AccountSheetBody(),
  );
}

class _AccountSheetBody extends ConsumerStatefulWidget {
  const _AccountSheetBody();

  @override
  ConsumerState<_AccountSheetBody> createState() => _AccountSheetBodyState();
}

class _AccountSheetBodyState extends ConsumerState<_AccountSheetBody> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _isRegistered = false;
  String? _savedEmail;
  bool _isLoginMode = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final api = ref.read(apiClientProvider);
    final registered = await api.isRegisteredUser();
    final email = await api.savedEmail();
    if (!mounted) return;
    setState(() {
      _isRegistered = registered;
      _savedEmail = email;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text;
    if (email.length < 5 || !email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Informe um e-mail válido.');
      return;
    }
    if (password.length < 8) {
      setState(() => _error = 'A senha deve ter pelo menos 8 caracteres.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      if (_isLoginMode) {
        await api.loginAccount(email: email, password: password);
      } else {
        await api.upgradeToAccount(
          email: email,
          password: password,
          name: _nameCtrl.text.trim().isEmpty ? null : _nameCtrl.text.trim(),
        );
      }
      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isLoginMode ? 'Conta conectada com sucesso!' : 'Conta criada e dados sincronizados!',
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _error = _isLoginMode
              ? 'E-mail ou senha inválidos.'
              : formatApiError(
                  err,
                  fallback: 'Não foi possível criar a conta. Verifique os dados.',
                );
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir conta e dados?'),
        content: const Text(
          'Esta ação remove permanentemente seus endereços salvos, favoritos, histórico e alertas conforme a LGPD.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir tudo'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).deleteAccount();
      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dados removidos. Você continua em uma nova sessão convidado.')),
        );
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _error = formatApiError(
            err,
            fallback: 'Não foi possível excluir seus dados agora. Tente novamente.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            Row(
              children: [
                Icon(
                  _isRegistered ? Icons.verified_user : Icons.person_outline,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isRegistered ? 'Conta Sincronizada' : 'Modo Convidado (Guest-first)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _isRegistered
                  ? 'Conectado${_savedEmail != null ? ' como $_savedEmail' : ''}. Seus favoritos e alertas estão salvos.'
                  : 'Você não precisa de login para comparar preços. Conecte uma conta opcional para sincronizar favoritos e alertas em outros aparelhos.',
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
            if (!_isRegistered) ...[
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Criar conta')),
                  ButtonSegment(value: true, label: Text('Já tenho conta')),
                ],
                selected: {_isLoginMode},
                onSelectionChanged: (val) => setState(() {
                  _isLoginMode = val.first;
                  _error = null;
                }),
              ),
              const SizedBox(height: 12),
              if (!_isLoginMode) ...[
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nome (opcional)',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Senha (mínimo 8 caracteres)',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12)),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                  onPressed: _loading ? null : _submitAuth,
                  child: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_isLoginMode ? 'Entrar e sincronizar' : 'Criar conta e migrar dados'),
                ),
              ),
            ],
            const Divider(height: 28),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB91C1C),
                  side: const BorderSide(color: Color(0xFFFECACA)),
                ),
                onPressed: _loading ? null : _confirmDeleteAccount,
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Excluir meus dados / conta (LGPD)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
