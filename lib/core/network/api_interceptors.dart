import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../constants/api_endpoints.dart';
import '../navigation/app_navigator.dart';
import '../storage/storage_service.dart';
import 'api_client.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor({this.onSessionExpired});
  final VoidCallback? onSessionExpired;
  final StorageService _storage = StorageService.instance;
  static Future<String?>? _refreshing;
  static bool _unauthorizedHandled = false;

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = _storage.getAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
      _unauthorizedHandled = false;
    }

    if (options.headers.containsKey('X-Use-Api-Key')) {
      options.headers.remove('X-Use-Api-Key');
    }

    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401 &&
        err.requestOptions.extra['retried'] != true) {
      if (_unauthorizedHandled) {
        handler.next(err);
        return;
      }
      final path = err.requestOptions.path;
      final isAuthEndpoint =
          path.contains(ApiEndpoints.authLogin) ||
          path.contains(ApiEndpoints.authRefresh);

      if (isAuthEndpoint ||
          err.requestOptions.headers['Authorization'] == null ||
          err.requestOptions.headers['Authorization'] !=
              'Bearer ${_storage.getAccessToken()}') {
        handler.next(err);
        return;
      }
      final refreshToken = _storage.getRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        final operation = _refreshing ??= _refreshToken(refreshToken);
        try {
          final newToken = await operation;
          if (newToken != null &&
              _storage.getAccessToken() == newToken &&
              err.requestOptions.baseUrl ==
                  ApiClient.instance.dio.options.baseUrl) {
            final options = err.requestOptions;
            options.headers['Authorization'] = 'Bearer $newToken';
            options.extra['retried'] = true;
            try {
              handler.resolve(await ApiClient.instance.dio.fetch(options));
            } on DioException catch (e) {
              handler.next(e);
            }
          } else {
            handler.next(err);
          }
          return;
        } on _RejectedRefresh {
          if (_storage.getRefreshToken() != refreshToken) {
            handler.next(err);
            return;
          }
        } finally {
          if (identical(_refreshing, operation)) _refreshing = null;
        }
      }
      if (_unauthorizedHandled ||
          err.requestOptions.headers['Authorization'] !=
              'Bearer ${_storage.getAccessToken()}') {
        handler.next(err);
        return;
      }
      _unauthorizedHandled = true;
      await _storage.clearAuthData();
      AppNavigator.showSnackBar('鉴权失败，请重新登录');
      onSessionExpired?.call();
    }

    handler.next(err);
  }

  Future<String?> _refreshToken(String refreshToken) async {
    final baseUrl = ApiClient.instance.dio.options.baseUrl;
    try {
      final dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      final response = await dio.post(
        ApiEndpoints.authRefresh,
        data: {'refresh_token': refreshToken},
      );
      final data = response.data is Map ? response.data as Map : {};
      if (_storage.getRefreshToken() != refreshToken ||
          ApiClient.instance.dio.options.baseUrl != baseUrl) {
        return null;
      }
      final access =
          data['access_token'] ?? data['accessToken'] ?? data['token'];
      final newRefresh = data['refresh_token'] ?? data['refreshToken'];
      if (access is String && access.isNotEmpty) {
        await _storage.setAccessToken(access);
        if (newRefresh is String && newRefresh.isNotEmpty) {
          await _storage.setRefreshToken(newRefresh);
        }
        return access;
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      if (e.response?.statusCode == 401 &&
          data is Map &&
          data['error'] == 'invalid refresh token' &&
          ApiClient.instance.dio.options.baseUrl == baseUrl) {
        throw _RejectedRefresh();
      }
    } catch (_) {}
    return null;
  }
}

class _RejectedRefresh implements Exception {}

class ErrorInterceptor extends Interceptor {
  static bool _realnameDialogOpen = false;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final status = err.response?.statusCode;
    final data = err.response?.data;
    final message = _extractMessage(data) ?? err.message ?? 'Request failed';
    final url = err.requestOptions.path;

    if (status == 403 &&
        url.startsWith('/v1') &&
        message.toLowerCase().contains('real name required')) {
      if (!_realnameDialogOpen) {
        _realnameDialogOpen = true;
        AppNavigator.showConfirmDialog(
          title: '需要实名认证',
          content: '该操作需要完成实名认证，是否前往认证页面？',
          confirmText: '去认证',
          cancelText: '稍后再说',
        ).then((confirmed) {
          _realnameDialogOpen = false;
          if (confirmed == true) {
            AppNavigator.goToRealname();
          }
        });
      }
      handler.next(err);
      return;
    }

    if (status != null && status >= 500) {
      AppNavigator.showSnackBar('服务端错误：$message', backgroundColor: Colors.red);
    } else if (status != null) {
      AppNavigator.showSnackBar(message, backgroundColor: Colors.red);
    }

    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: message,
        message: message,
      ),
    );
  }

  String? _extractMessage(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data['error']?.toString() ?? data['message']?.toString();
    }
    return null;
  }
}

class RetryInterceptor extends Interceptor {
  final int maxRetries;
  final Dio dio;
  int retryCount = 0;

  RetryInterceptor({required this.dio, this.maxRetries = 3});

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (_shouldRetry(err)) {
      if (retryCount < maxRetries) {
        retryCount++;
        try {
          final response = await dio.fetch(err.requestOptions);
          retryCount = 0;
          handler.resolve(response);
          return;
        } catch (_) {}
      }
      retryCount = 0;
    }

    handler.next(err);
  }

  bool _shouldRetry(DioException error) {
    return error.type == DioExceptionType.connectionError ||
        (error.type == DioExceptionType.badResponse &&
            error.response?.statusCode != null &&
            error.response!.statusCode! >= 500);
  }
}
