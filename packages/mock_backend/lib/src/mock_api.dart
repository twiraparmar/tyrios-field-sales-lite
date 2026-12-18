import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// In-memory backend. JWTs are demo-only; no real credentials or signing keys.
class MockApi {
  MockApi({
    required this.online,
    this.failureRate = .1,
    Random? random,
    DateTime Function()? clock,
  }) : random = random ?? Random(),
       clock = clock ?? DateTime.now {
    final names = [
      'Aarav',
      'Ishita',
      'Kiran',
      'Meera',
      'Rohan',
      'Ananya',
      'Vikram',
      'Neha',
      'Arjun',
      'Priya',
      'Rahul',
      'Nisha',
      'Dev',
      'Sana',
      'Maya',
    ];
    for (var i = 0; i < 30; i++) {
      final id =
          '00000000-0000-4000-8000-${(i + 1).toString().padLeft(12, '0')}';
      leads[id] = {
        'id': id,
        'name': '${names[i % 15]} ${i < 15 ? 'Rao' : 'Shetty'}',
        'company':
            '${['Mysuru', 'Bengaluru', 'Hubballi', 'Mangaluru', 'Udupi'][i % 5]} Retail ${i + 1}',
        'phone': '98${(10000000 + i)}',
        'status': ['new', 'contacted', 'qualified'][i % 3],
        'assignedTo': i < 15 ? 'rep1' : 'rep2',
        'version': 1,
        'updatedAt': this
            .clock()
            .subtract(Duration(minutes: i))
            .toUtc()
            .toIso8601String(),
      };
    }
  }
  final bool Function() online;
  final double failureRate;
  final Random random;
  final DateTime Function() clock;
  final leads = <String, Map<String, dynamic>>{};
  int refreshCalls = 0;
  int _serial = 0;
  final _refreshTokens = <String, String>{};
  final _consumedTokens = <String>{};
  String _part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  Map<String, dynamic> _issue(String id) {
    final role = id == 'manager' ? 'manager' : 'rep';
    final payload = {
      'sub': id,
      'role': role,
      'exp': clock().millisecondsSinceEpoch ~/ 1000 + 60,
      'jti': ++_serial,
    };
    // Mock-only format; authorization is also checked at each endpoint.
    final access =
        '${_part({'alg': 'none', 'typ': 'JWT'})}.${_part(payload)}.demo';
    // Mock-only nonce; rotation is enforced during the mock process lifetime.
    final refresh =
        'demo-refresh-$id-${clock().microsecondsSinceEpoch}-${++_serial}-${random.nextInt(1 << 31)}';
    _refreshTokens[refresh] = id;
    return {'accessToken': access, 'refreshToken': refresh};
  }

  ResponseBody _response(int status, Object data) => ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
  String? _user(RequestOptions request) {
    try {
      final token = (request.headers['Authorization'] as String)
          .split(' ')
          .last;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[1]))),
      ) as Map;
      if ((payload['exp'] as int) <= clock().millisecondsSinceEpoch ~/ 1000) {
        return null;
      }
      final id = payload['sub'] as String;
      return ['rep1', 'rep2', 'manager'].contains(id) ? id : null;
    } catch (_) {
      return null;
    }
  }

  ResponseBody handle(RequestOptions request) {
    final path = request.uri.path;
    final method = request.method;
    final raw = request.data;
    final body = raw is Map
        ? Map<String, dynamic>.from(raw)
        : raw is String && raw.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};
    if (path == '/auth/refresh') refreshCalls++;
    if (path.startsWith('/leads') && random.nextDouble() < failureRate) {
      return _response(500, {'message': 'Simulated server error'});
    }
    if (path == '/auth/token' && method == 'POST') {
      final email = body['email'];
      final id = {
        'rep1@tyrios.test': 'rep1',
        'rep2@tyrios.test': 'rep2',
        'manager@tyrios.test': 'manager',
      }[email];
      if (id == null || body['password'] != 'Pass@123') {
        return _response(401, {'message': 'Invalid credentials'});
      }
      return _response(200, _issue(id));
    }
    if (path == '/auth/refresh' && method == 'POST') {
      final token = body['refreshToken'];
      if (token is! String || _consumedTokens.contains(token)) {
        return _response(401, {});
      }
      // A restarted demo process has no server persistence; accept the demo token format.
      final match = RegExp(
        r'^demo-refresh-(rep1|rep2|manager)(?:-\d+-\d+-\d+)?$',
      ).firstMatch(token);
      final id = _refreshTokens.remove(token) ?? match?.group(1);
      if (id == null) return _response(401, {});
      _consumedTokens.add(token);
      return _response(200, _issue(id));
    }
    final id = _user(request);
    if (id == null) return _response(401, {});
    final manager = id == 'manager';
    bool visible(Map<String, dynamic> lead) =>
        manager || lead['assignedTo'] == id;
    if (path == '/leads' && method == 'GET') {
      final query = request.queryParameters;
      final q = (query['q'] ?? '').toString().toLowerCase();
      final page = max(1, int.tryParse('${query['page']}') ?? 1);
      final list =
          leads.values
              .where(
                (l) =>
                    visible(l) &&
                    (l['name'] as String).toLowerCase().contains(q),
              )
              .toList()
            ..sort(
              (a, b) => (b['updatedAt'] as String).compareTo(
                a['updatedAt'] as String,
              ),
            );
      return _response(200, {
        'items': list.skip((page - 1) * 20).take(20).toList(),
        'hasMore': list.length > page * 20,
      });
    }
    final creating = path == '/leads' && method == 'POST';
    final editing = path.startsWith('/leads/') && method == 'PATCH';
    if (creating || editing) {
      final key = creating ? body['id'] : path.split('/').last;
      if (key is! String || key.isEmpty) return _response(400, {});
      final old = leads[key];
      if (old != null && !visible(old)) return _response(403, {});
      if (creating && old != null) return _response(200, old);
      if (editing && old == null) return _response(404, {});
      if (editing && body['version'] != old!['version']) {
        return _response(409, {'current': old});
      }
      final status = body['status'];
      if (!['new', 'contacted', 'qualified', 'won', 'lost'].contains(status)) {
        return _response(400, {});
      }
      if (!manager &&
          ['won', 'lost'].contains(status) &&
          old?['status'] != status) {
        return _response(403, {});
      }
      final name = body['name'],
          company = body['company'],
          phone = body['phone'];
      if (name is! String ||
          name.trim().isEmpty ||
          company is! String ||
          company.trim().isEmpty ||
          phone is! String ||
          !RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
        return _response(400, {});
      }
      final owner = old?['assignedTo'] ?? (manager ? body['assignedTo'] : id);
      if (!['rep1', 'rep2'].contains(owner)) return _response(400, {});
      final lead = <String, dynamic>{
        'id': key,
        'name': name,
        'company': company,
        'phone': phone,
        'status': status,
        'assignedTo': owner,
        'version': (old?['version'] as int? ?? 0) + 1,
        'updatedAt': clock().toUtc().toIso8601String(),
      };
      leads[key] = lead;
      return _response(creating ? 201 : 200, lead);
    }
    return _response(404, {});
  }
}

class MockAdapter implements HttpClientAdapter {
  MockAdapter(this.mock, {this.latency = const Duration(milliseconds: 250)});
  final MockApi mock;
  final Duration latency;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (latency != Duration.zero) await Future<void>.delayed(latency);
    if (!mock.online()) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'Offline',
      );
    }
    return mock.handle(options);
  }

  @override
  void close({bool force = false}) {}
}
