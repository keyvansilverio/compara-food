import 'package:compara_food/core/api_client.dart';
import 'package:compara_food/core/deep_link_helper.dart';
import 'package:compara_food/core/formatters.dart';
import 'package:compara_food/core/session_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeepLinkValidator (OWASP MASVS)', () {
    test('permite deep links nativos e fallbacks HTTPS de plataformas confiáveis', () {
      expect(
        DeepLinkValidator.isAllowedDeepLink(
          Uri.parse('ifood://restaurant/izakaya-paulista?clickout=1'),
          platform: 'ifood',
        ),
        isTrue,
      );
      expect(
        DeepLinkValidator.isAllowedDeepLink(
          Uri.parse('ninety9food://store/cantina-jardins'),
          platform: '99food',
        ),
        isTrue,
      );
      expect(
        DeepLinkValidator.isAllowedDeepLink(
          Uri.parse('keeta://restaurant/burger-moema'),
          platform: 'keeta',
        ),
        isTrue,
      );

      expect(
        DeepLinkValidator.isAllowedWebFallback(
          Uri.parse('https://www.ifood.com.br/delivery/sao-paulo-sp/izakaya'),
          platform: 'ifood',
        ),
        isTrue,
      );
      expect(
        DeepLinkValidator.isAllowedWebFallback(
          Uri.parse('https://99app.com/99food/sao-paulo/cantina'),
          platform: '99food',
        ),
        isTrue,
      );
      expect(
        DeepLinkValidator.isAllowedWebFallback(
          Uri.parse('https://www.mykeeta.com/br/sao-paulo/burger'),
          platform: 'keeta',
        ),
        isTrue,
      );
    });

    test('bloqueia esquemas perigosos, HTTP cleartext, userinfo spoofing e domínios não confiáveis', () {
      const dangerous = [
        'javascript:alert(1)',
        'file:///etc/passwd',
        'data:text/html,<script>alert(1)</script>',
        'intent://scan/#Intent;scheme=zxing;end',
        'vbscript:msgbox(1)',
        'http://www.ifood.com.br/delivery/sp/loja',
        'https://evil.com/ifood',
        'https://ifood.com.br.evil.com/phishing',
        'https://www.ifood.com.br@evil.com/login',
        'https://127.0.0.1/redirect',
        'https://www.ifood.com.br:8443/custom-port',
        'ifood://restaurant/../admin',
      ];

      for (final raw in dangerous) {
        expect(
          DeepLinkValidator.parseSafeDeepLink(raw),
          isNull,
          reason: 'Deep link inseguro deveria ser bloqueado: $raw',
        );
        expect(
          DeepLinkValidator.parseSafeWebFallback(raw),
          isNull,
          reason: 'Web fallback inseguro deveria ser bloqueado: $raw',
        );
      }
    });

    test('bloqueia esquema incompatível com a plataforma informada', () {
      expect(
        DeepLinkValidator.parseSafeDeepLink(
          'keeta://restaurant/loja',
          platform: 'ifood',
        ),
        isNull,
      );
      expect(
        DeepLinkValidator.parseSafeWebFallback(
          'https://www.mykeeta.com/br/loja',
          platform: 'ifood',
        ),
        isNull,
      );
    });

    test('launchValidatedPlatformUrls faz fallback seguro e bloqueia quando ambos são inválidos', () async {
      final launched = <Uri>[];
      await launchValidatedPlatformUrls(
        deepLinkRaw: 'javascript:alert(1)',
        webFallbackRaw: 'https://www.mykeeta.com/br/sao-paulo/izakaya',
        platform: 'keeta',
        launcher: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(launched, [Uri.parse('https://www.mykeeta.com/br/sao-paulo/izakaya')]);

      final blockedCalls = <Uri>[];
      await expectLater(
        () => launchValidatedPlatformUrls(
          deepLinkRaw: 'file:///etc/hosts',
          webFallbackRaw: 'https://evil.example/steal',
          platform: 'ifood',
          launcher: (uri) async {
            blockedCalls.add(uri);
            return true;
          },
        ),
        throwsA(isA<UnsafeDeepLinkException>()),
      );
      expect(blockedCalls, isEmpty);
    });
  });

  group('Segurança de API e sanitização de erros', () {
    test('validateApiBaseUrl bloqueia HTTP remoto em produção e exige esquema válido', () {
      expect(
        validateApiBaseUrl('http://129.80.133.67', isRelease: false),
        'http://129.80.133.67',
      );
      expect(
        validateApiBaseUrl('http://localhost:8000', isRelease: true),
        'http://localhost:8000',
      );
      expect(
        validateApiBaseUrl('https://api.comparafood.com.br', isRelease: true),
        'https://api.comparafood.com.br',
      );
      expect(
        () => validateApiBaseUrl('http://129.80.133.67', isRelease: true),
        throwsStateError,
      );
      expect(
        () => validateApiBaseUrl('ftp://129.80.133.67', isRelease: false),
        throwsArgumentError,
      );
    });

    test('formatApiError oculta tokens, headers e URLs internas', () {
      final req = RequestOptions(
        path: '/v1/search',
        baseUrl: 'http://129.80.133.67',
        headers: {'Authorization': 'Bearer secret-jwt-token'},
      );
      final err = DioException(
        requestOptions: req,
        response: Response(requestOptions: req, statusCode: 401),
        type: DioExceptionType.badResponse,
      );

      final formatted = formatApiError(err);
      expect(formatted, isNot(contains('secret-jwt-token')));
      expect(formatted, isNot(contains('129.80.133.67')));
      expect(formatted, contains('sessão'));
    });

    test('ComparaApiClient armazena sessão no SessionStorage seguro e limpa ao excluir conta', () async {
      final storage = InMemorySessionStorage();
      await storage.writeSecure('guest_access_token', 'tok-inicial');

      final client = ComparaApiClient(
        baseUrl: 'https://api.comparafood.com.br',
        storage: storage,
        enforceReleaseHttps: true,
      );
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/v1/auth/me' && options.method == 'DELETE') {
              return handler.resolve(Response(requestOptions: options, statusCode: 204));
            }
            return handler.next(options);
          },
        ),
      );

      await client.ensureGuestSession();
      expect(client.dio.options.headers['Authorization'], 'Bearer tok-inicial');

      await client.deleteAccount();
      expect(client.dio.options.headers.containsKey('Authorization'), isFalse);
      expect(await storage.readSecure('guest_access_token'), isNull);
      expect(await client.isRegisteredUser(), isFalse);
    });
  });
}
