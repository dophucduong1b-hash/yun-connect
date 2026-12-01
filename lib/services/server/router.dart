import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Kiểu hàm xử lý một HTTP request cho router nội bộ.
typedef RouteHandler = FutureOr<void> Function(HttpRequest request);

/// Router HTTP tối giản tự viết dựa trên `dart:io`, không cần phụ thuộc shelf.
class MiniRouter {
  final Map<String, Map<String, RouteHandler>> _routes = {};

  void get(String path, RouteHandler handler) => _add('GET', path, handler);
  void post(String path, RouteHandler handler) => _add('POST', path, handler);

  void _add(String method, String path, RouteHandler handler) {
    final methods = _routes.putIfAbsent(path, () => <String, RouteHandler>{});
    methods[method.toUpperCase()] = handler;
  }

  /// Điều phối request tới handler phù hợp; trả 404 hoặc 405 dạng JSON nếu không khớp.
  Future<void> handle(HttpRequest request) async {
    final path = request.uri.path;
    final methodMap = _routes[path];
    if (methodMap == null) {
      await writeJson(
        request.response,
        HttpStatus.notFound,
        {'error': 'not_found'},
      );
      return;
    }

    final handler = methodMap[request.method.toUpperCase()];
    if (handler == null) {
      request.response.headers.set(
        HttpHeaders.allowHeader,
        methodMap.keys.join(', '),
      );
      await writeJson(
        request.response,
        HttpStatus.methodNotAllowed,
        {'error': 'method_not_allowed'},
      );
      return;
    }

    await handler(request);
  }

  /// Ghi phản hồi JSON chuẩn UTF-8 và đóng response stream.
  static Future<void> writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }
}
