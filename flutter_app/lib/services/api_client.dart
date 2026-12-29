import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/app_config.dart';

enum ApiExceptionKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  badRequest,
  server,
}

class ApiException implements Exception {
  final ApiExceptionKind kind;
  final String message;
  final int? statusCode;

  const ApiException({
    required this.kind,
    required this.message,
    this.statusCode,
  });

  @override
  String toString() => message;
}

/// Clean HTTP client reused from reference API client pattern.
class ApiClient {
  final String baseUrl;
  final http.Client _client;
  String? Function()? tokenGetter;
  void Function()? onUnauthorized;

  static const Duration _timeout = Duration(seconds: 12);

  ApiClient({
    String? baseUrl,
    http.Client? client,
    this.tokenGetter,
    this.onUnauthorized,
  })  : baseUrl = (baseUrl ?? AppConfig.backendUrl).replaceAll(RegExp(r'/+$'), ''),
        _client = client ?? http.Client();

  Uri _uri(String path) {
    final clean = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$clean');
  }

  Map<String, String> _headers() {
    final h = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final token = tokenGetter?.call();
    if (token != null && token.isNotEmpty) {
      h['Authorization'] = 'Bearer $token';
    }
    return h;
  }

  Future<dynamic> get(String path) async {
    try {
      return await _send(() => _client.get(_uri(path), headers: _headers()));
    } on ApiException catch (e) {
      if (e.kind == ApiExceptionKind.network) {
        return _send(() => _client.get(_uri(path), headers: _headers()));
      }
      rethrow;
    }
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) {
    return _send(
      () => _client.post(_uri(path), headers: _headers(), body: body == null ? null : jsonEncode(body)),
    );
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) {
    return _send(
      () => _client.patch(_uri(path), headers: _headers(), body: body == null ? null : jsonEncode(body)),
    );
  }

  Future<dynamic> put(String path, {Map<String, dynamic>? body}) {
    return _send(
      () => _client.put(_uri(path), headers: _headers(), body: body == null ? null : jsonEncode(body)),
    );
  }

  Future<dynamic> delete(String path, {Map<String, dynamic>? body}) {
    return _send(
      () => _client.delete(_uri(path), headers: _headers(), body: body == null ? null : jsonEncode(body)),
    );
  }

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    if (kReleaseMode && baseUrl.toLowerCase().startsWith('http://')) {
      throw const ApiException(
        kind: ApiExceptionKind.badRequest,
        message: 'Plain HTTP backend URLs are blocked in release builds. Use HTTPS.',
      );
    }
    try {
      final res = await request().timeout(_timeout);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        if (res.body.isEmpty) return {};
        return jsonDecode(res.body);
      }
      String detail = 'Request failed (${res.statusCode})';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['detail'] != null) {
          detail = decoded['detail'].toString();
        }
      } catch (_) {}

      if (res.statusCode == 401) {
        onUnauthorized?.call();
        throw ApiException(kind: ApiExceptionKind.unauthorized, message: detail, statusCode: 401);
      }
      if (res.statusCode == 403) {
        throw ApiException(kind: ApiExceptionKind.forbidden, message: detail, statusCode: 403);
      }
      if (res.statusCode == 404) {
        throw ApiException(kind: ApiExceptionKind.notFound, message: detail, statusCode: 404);
      }
      if (res.statusCode == 409) {
        throw ApiException(kind: ApiExceptionKind.conflict, message: detail, statusCode: 409);
      }
      if (res.statusCode == 400 || res.statusCode == 422) {
        throw ApiException(kind: ApiExceptionKind.badRequest, message: detail, statusCode: res.statusCode);
      }
      throw ApiException(kind: ApiExceptionKind.server, message: detail, statusCode: res.statusCode);
    } on TimeoutException {
      throw const ApiException(kind: ApiExceptionKind.timeout, message: 'Server timed out.');
    } on SocketException {
      throw const ApiException(kind: ApiExceptionKind.network, message: 'No internet or server unreachable.');
    } on http.ClientException {
      throw const ApiException(kind: ApiExceptionKind.network, message: 'Could not reach server.');
    }
  }
}
