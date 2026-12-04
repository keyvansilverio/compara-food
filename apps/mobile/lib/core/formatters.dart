import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

import 'deep_link_helper.dart';

final _brlFormatter = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

String formatBrlFromCents(int cents) {
  return _brlFormatter.format(cents / 100.0);
}

String formatDistanceKm(double km) {
  return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
}

String formatEtaRange(int minMinutes, int maxMinutes) {
  return '$minMinutes-$maxMinutes min';
}

String formatTimeHm(DateTime dt) {
  final local = dt.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// Converte exceções de rede/validação em mensagens amigáveis em PT-BR sem vazar URLs, tokens ou PII.
String formatApiError(Object error, {String fallback = 'Ocorreu um erro inesperado. Tente novamente.'}) {
  if (error is UnsafeDeepLinkException) {
    return error.message;
  }
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return 'Tempo de resposta esgotado. Verifique sua conexão e tente novamente.';
      case DioExceptionType.connectionError:
        return 'Sem conexão com o servidor no momento. Tente novamente em instantes.';
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        if (status == 401 || status == 403) {
          return 'Sua sessão expirou. Tente novamente para reconectar.';
        }
        if (status == 404) {
          return 'Conteúdo não encontrado no momento.';
        }
        if (status == 429) {
          return 'Muitas solicitações seguidas. Aguarde alguns segundos e tente novamente.';
        }
        if (status != null && status >= 500) {
          return 'Serviço temporariamente indisponível. Tente novamente em instantes.';
        }
        return 'Não foi possível concluir a solicitação. Verifique os dados informados.';
      case DioExceptionType.cancel:
        return 'Solicitação cancelada.';
      case DioExceptionType.badCertificate:
        return 'Falha na verificação de segurança da conexão.';
      case DioExceptionType.unknown:
        return 'Falha de comunicação com o servidor. Tente novamente.';
    }
  }
  return fallback;
}
