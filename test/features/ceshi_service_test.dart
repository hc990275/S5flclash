import 'package:dio/dio.dart';
import 'package:fl_clash/features/ceshi/ceshi_service.dart';
import 'package:flutter_test/flutter_test.dart';

Dio _stubDio(Map<String, dynamic> response, {Object? error}) {
  late Dio dio;
  dio = Dio();
  final interceptor = InterceptorsWrapper(
    onRequest: (options, handler) {
      if (error != null) {
        handler.reject(
          DioException(
            requestOptions: options,
            error: error,
            response: error is DioException
                ? null
                : Response(requestOptions: options, statusCode: 401),
          ),
        );
      } else {
        handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: response),
        );
      }
    },
  );
  dio.interceptors.add(interceptor);
  return dio;
}

void main() {
  test('login reads the uuid and builds the personal subscription link', () {
    final service = CeshiService(
      serviceFactory: () => _stubDio({
        'success': true,
        'user': {'uuid': '0a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d'},
      }),
    );
    return service
        .login(
          baseUrl: 'https://web.995677.xyz',
          tgid: '123456789',
          password: 'secret',
        )
        .then((account) {
          expect(account.tgid, '123456789');
          expect(
            account.subscriptionUrl,
            'https://web.995677.xyz/sub?token=0a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d',
          );
          expect(account.subscriptionBase, 'https://web.995677.xyz');
        });
  });

  test('login strips a trailing slash from the base', () {
    final service = CeshiService(
      serviceFactory: () => _stubDio({
        'success': true,
        'user': {'uuid': 'u'},
      }),
    );
    return service
        .login(baseUrl: 'https://web.995677.xyz/', tgid: '1', password: 'x')
        .then((account) {
          expect(account.subscriptionBase, 'https://web.995677.xyz');
          expect(account.subscriptionUrl, 'https://web.995677.xyz/sub?token=u');
        });
  });

  test('login rejects a missing uuid', () {
    final service = CeshiService(
      serviceFactory: () => _stubDio({'success': true, 'user': {}}),
    );
    return service
        .login(baseUrl: 'https://web.995677.xyz', tgid: '1', password: 'x')
        .then(
          (_) => fail('expected a login failure'),
          onError: (Object e) {
            expect(e, isA<CeshiLoginException>());
            expect((e as CeshiLoginException).message, '登录失败');
          },
        );
  });

  test('login surfaces the backend error text', () {
    final service = CeshiService(
      serviceFactory: () => _stubDio({'success': false, 'error': 'TGID 或密码错误'}),
    );
    return service
        .login(baseUrl: 'https://web.995677.xyz', tgid: '1', password: 'x')
        .then(
          (_) => fail('expected a login failure'),
          onError: (Object e) {
            expect(e, isA<CeshiLoginException>());
            expect((e as CeshiLoginException).message, 'TGID 或密码错误');
          },
        );
  });

  test('an invalid base throws before any request', () {
    final service = CeshiService(
      serviceFactory: () => _stubDio({'success': true}),
    );
    return service
        .login(baseUrl: 'not a url', tgid: '1', password: 'x')
        .then(
          (_) => fail('expected a login failure'),
          onError: (Object e) {
            expect(e, isA<CeshiLoginException>());
            expect((e as CeshiLoginException).message, '订阅服务器地址无效');
          },
        );
  });

  test('the subscription link is empty without a base', () {
    const account = CeshiAccount(tgid: '1', uuid: 'u', subscriptionBase: '');
    expect(account.subscriptionUrl, '');
  });
}
