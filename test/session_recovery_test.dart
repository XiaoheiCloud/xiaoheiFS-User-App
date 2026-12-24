import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:opensource_userapp/core/network/api_client.dart';
import 'package:opensource_userapp/core/storage/storage_service.dart';

class _Local extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'service failure retains RT, parallel recovery rotates once, explicit rejection clears session',
    () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        SharedPreferences.setMockInitialValues({});
        await StorageService.init();
        final storage = StorageService.instance;
        await storage.setAccessToken('first');
        await storage.setRefreshToken('old');
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final dio = ApiClient.instance.dio
          ..options.baseUrl = 'http://127.0.0.1:${server.port}';
        int code = 503, calls = 0;
        server.listen((req) async {
          await req.drain<void>();
          final res = req.response;
          res.headers.contentType = ContentType.json;
          if (req.uri.path.endsWith('/auth/refresh')) {
            calls++;
            await Future<void>.delayed(const Duration(milliseconds: 90));
            res.statusCode = code;
            res.write(
              jsonEncode(
                code == 200
                    ? {'access_token': 'new', 'refresh_token': 'rotated'}
                    : {'error': 'invalid refresh token'},
              ),
            );
          } else {
            res.statusCode =
                code == 200 &&
                    req.headers.value('authorization') == 'Bearer new'
                ? 200
                : 401;
            res.write('{}');
          }
          await res.close();
        });
        await expectLater(dio.get('/me'), throwsA(isA<DioException>()));
        expect(storage.getRefreshToken(), 'old');
        expect(storage.getAccessToken(), 'first');
        code = 200;
        await Future.wait([dio.get('/me'), dio.get('/me')]);
        expect(calls, 2);
        expect(storage.getRefreshToken(), 'rotated');
        expect(storage.getAccessToken(), 'new');
        code = 401;
        await expectLater(dio.get('/me'), throwsA(isA<DioException>()));
        expect(storage.getRefreshToken(), isNull);
        expect(storage.getAccessToken(), isNull);
      }, _Local());
    },
  );
}
