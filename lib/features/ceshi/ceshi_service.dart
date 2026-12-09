import 'package:dio/dio.dart';

final class CeshiLoginException implements Exception {
  final String message;

  const CeshiLoginException(this.message);

  @override
  String toString() => message;
}

/// The result of a ceshi web login: the tgid it authenticated as and the
/// user uuid that keys the personal subscription link it builds.
final class CeshiAccount {
  final String tgid;
  final String uuid;
  final String subscriptionBase;

  const CeshiAccount({
    required this.tgid,
    required this.uuid,
    required this.subscriptionBase,
  });

  /// The personal subscription link; empty when [subscriptionBase] is not set.
  String get subscriptionUrl {
    final base = subscriptionBase.trim();
    if (base.isEmpty) {
      return '';
    }
    final normalized = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    return '$normalized/sub?token=$uuid';
  }
}

/// Talks to a ceshi web login + personal subscription backend: the account
/// authenticates against it and the personal link it builds is what FlClash
/// imports as a url profile.
class CeshiService {
  static const _loginPath = '/api/auth/login';

  /// The ceshi web backend exposes `login(username, password)` where
  /// [username] is the tgid; the JSON key the endpoint accepts is `username`.
  static const _usernameKey = 'username';

  CeshiService({CeshiServiceFactory? serviceFactory})
    : _serviceFactory = serviceFactory ?? Dio.new;

  final CeshiServiceFactory _serviceFactory;

  /// The [serviceFactory] a test or caller swaps in for the default Dio.
  CeshiServiceFactory get serviceFactory => _serviceFactory;

  Future<CeshiAccount> login({
    required String baseUrl,
    required String tgid,
    required String password,
  }) async {
    final base = _normalizedBase(baseUrl);
    final dio = _serviceFactory();
    late final Response<dynamic> response;
    try {
      final baseUrl = base.toString();
      response = await dio.postUri<dynamic>(
        base.resolve(_loginPath),
        data: {_usernameKey: tgid.trim(), 'password': password},
        options: Options(
          contentType: Headers.jsonContentType,
          responseType: ResponseType.json,
          headers: {
            'Origin': baseUrl,
            'Referer': '$baseUrl/',
          },
        ),
      );
    } on DioException catch (exception) {
      final status = exception.response?.statusCode;
      if (status == 429) {
        throw const CeshiLoginException('登录尝试过多，请稍后再试');
      }
      if (status == 401 || status == 403) {
        final body = exception.response?.data;
        if (body is Map && body['error'] is String &&
            (body['error'] as String).isNotEmpty) {
          throw CeshiLoginException(body['error'] as String);
        }
        throw const CeshiLoginException('TGID 或密码错误');
      }
      if (status != null && status >= 400) {
        final body = exception.response?.data;
        if (body is Map && body['error'] is String &&
            (body['error'] as String).isNotEmpty) {
          throw CeshiLoginException(body['error'] as String);
        }
      }
      throw CeshiLoginException(_connectionFailureOf(exception));
    }
    final body = response.data;
    if (body is! Map || body['success'] != true) {
      final message = switch (body) {
        {'error': final String error} when error.isNotEmpty => error,
        _ => '登录失败',
      };
      throw CeshiLoginException(message);
    }
    final uuid = switch (body['user']) {
      Map<String, dynamic> user when user['uuid'] is String =>
        user['uuid'] as String,
      _ => null,
    };
    if (uuid == null) {
      throw const CeshiLoginException('登录失败');
    }
    return CeshiAccount(
      tgid: tgid.trim(),
      uuid: uuid,
      subscriptionBase: base.toString(),
    );
  }

  Uri _normalizedBase(String baseUrl) {
    final uri = Uri.tryParse(baseUrl.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      throw const CeshiLoginException('订阅服务器地址无效');
    }
    var path = uri.path.isNotEmpty ? uri.path : '';
    if (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.port == -1 ? -1 : uri.port,
      path: path,
    );
  }

  String _connectionFailureOf(DioException exception) {
    final type = exception.type;
    return switch (type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => '连接超时',
      DioExceptionType.connectionError => '连接失败',
      DioExceptionType.badCertificate => '证书校验失败',
      DioExceptionType.cancel => '请求已取消',
      DioExceptionType.badResponse => '服务暂时未响应',
      _ => '登录请求失败',
    };
  }
}

typedef CeshiServiceFactory = Dio Function();
