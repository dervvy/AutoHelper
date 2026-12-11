import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../storage/car_snapshot_store.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final bool staleSession;

  const ApiException({
    required this.statusCode,
    required this.message,
    this.staleSession = false,
  });

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  // РџСЂРё СЃРјРµРЅРµ IP РєРѕРјРїСЊСЋС‚РµСЂР° РёР·РјРµРЅРёС‚Рµ С‚РѕР»СЊРєРѕ СЌС‚РѕС‚ Р°РґСЂРµСЃ.
  static const String baseUrl = 'https://45.12.236.182';

  static const String _tokenStorageKey = 'autopomoshnik_access_token';
  static const String _accountStorageKey = 'autopomoshnik_account_id';

  final http.Client _client;
  final FlutterSecureStorage _secureStorage;
  String? _accessToken;
  int? _currentUserId;
  int _sessionGeneration = 0;

  ApiClient({
    http.Client? client,
    FlutterSecureStorage? secureStorage,
  })  : _client = client ?? http.Client(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  bool get isAuthenticated => _accessToken != null;
  int? get currentUserId => _currentUserId;
  int get sessionGeneration => _sessionGeneration;

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) async {
    final requestGeneration = _sessionGeneration;
    final request = http.Request(method, Uri.parse('$baseUrl$path'));
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (authenticated && _accessToken != null) {
      request.headers['Authorization'] = 'Bearer $_accessToken';
    }

    late http.Response response;
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      response = await http.Response.fromStream(streamed);
    } on SocketException {
      throw const ApiException(
        statusCode: 0,
        message: 'РќРµС‚ СЃРѕРµРґРёРЅРµРЅРёСЏ СЃ СЃРµСЂРІРµСЂРѕРј. РџСЂРѕРІРµСЂСЊС‚Рµ Wi-Fi Рё Р°РґСЂРµСЃ API.',
      );
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        message: 'РЎРµСЂРІРµСЂ РЅРµ РѕС‚РІРµС‚РёР» Р·Р° 20 СЃРµРєСѓРЅРґ. РџРѕРІС‚РѕСЂРёС‚Рµ Р·Р°РїСЂРѕСЃ.',
      );
    } on http.ClientException {
      throw const ApiException(
        statusCode: 0,
        message: 'РќРµ СѓРґР°Р»РѕСЃСЊ СЃРІСЏР·Р°С‚СЊСЃСЏ СЃ СЃРµСЂРІРµСЂРѕРј.',
      );
    }

    // Discard replies that belong to a session that has since been replaced
    // or logged out. This prevents old-account responses reaching new screens.
    if (authenticated && requestGeneration != _sessionGeneration) {
      throw const ApiException(
        statusCode: 401,
        message: 'РћС‚РІРµС‚ РѕС‚РЅРѕСЃРёС‚СЃСЏ Рє РїСЂРµРґС‹РґСѓС‰РµР№ СЃРµСЃСЃРёРё.',
        staleSession: true,
      );
    }

    dynamic decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        decoded = response.body;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = decoded is Map<String, dynamic>
          ? decoded['detail']
          : null;
      final message = detail is String
          ? detail
          : 'РћС€РёР±РєР° СЃРµСЂРІРµСЂР° (${response.statusCode}).';

      if (response.statusCode == 401 && authenticated) {
        _accessToken = null;
        _currentUserId = null;
        _sessionGeneration++;
        await _deleteStoredToken();
      }

      throw ApiException(
        statusCode: response.statusCode,
        message: message,
      );
    }

    return decoded;
  }

  Future<void> _deleteStoredToken() async {
    try {
      await _secureStorage.delete(key: _tokenStorageKey);
    } catch (_) {
      // The private UI is still hidden in memory if secure storage is unavailable.
    }
  }

  Future<void> _rememberUser(int userId) async {
    final previousUserId = await _secureStorage.read(
      key: _accountStorageKey,
    );

    // If the device has no known previous account or another account logs in,
    // remove snapshots so data from one account cannot appear in another.
    if (previousUserId != userId.toString()) {
      await CarSnapshotStore.instance.clearAll();
      _sessionGeneration++;
    }

    await _secureStorage.write(
      key: _accountStorageKey,
      value: userId.toString(),
    );
    _currentUserId = userId;
  }

  Future<bool> restoreSession() async {
    final savedToken = await _secureStorage.read(key: _tokenStorageKey);
    if (savedToken == null || savedToken.isEmpty) return false;

    _accessToken = savedToken;
    try {
      await getMe();
      return true;
    } on ApiException catch (error) {
      // A 401 clears the invalid token in _request. A network error keeps the
      // encrypted token on disk, but private data remains hidden until a later
      // successful online session validation.
      _accessToken = null;
      _currentUserId = null;
      if (error.statusCode == 401) {
        await _deleteStoredToken();
      }
      return false;
    } catch (_) {
      _accessToken = null;
      _currentUserId = null;
      return false;
    }
  }

  Future<void> login(String login, String password) async {
    final result = await _request(
      'POST',
      '/auth/login',
      authenticated: false,
      body: {'login': login, 'password': password},
    );
    if (result is! Map<String, dynamic> ||
        result['access_token'] is! String) {
      throw const ApiException(
        statusCode: 500,
        message: 'РЎРµСЂРІРµСЂ РІРµСЂРЅСѓР» РЅРµРєРѕСЂСЂРµРєС‚РЅС‹Р№ РѕС‚РІРµС‚ Р°РІС‚РѕСЂРёР·Р°С†РёРё.',
      );
    }
    _accessToken = result['access_token'] as String;
    _currentUserId = null;
    _sessionGeneration++;
    await _secureStorage.write(
      key: _tokenStorageKey,
      value: _accessToken,
    );
  }

  Future<void> register(String login, String password) async {
    final result = await _request(
      'POST',
      '/auth/register',
      authenticated: false,
      body: {'login': login, 'password': password},
    );
    if (result is! Map<String, dynamic> ||
        result['access_token'] is! String) {
      throw const ApiException(
        statusCode: 500,
        message: 'РЎРµСЂРІРµСЂ РІРµСЂРЅСѓР» РЅРµРєРѕСЂСЂРµРєС‚РЅС‹Р№ РѕС‚РІРµС‚ СЂРµРіРёСЃС‚СЂР°С†РёРё.',
      );
    }
    _accessToken = result['access_token'] as String;
    _currentUserId = null;
    _sessionGeneration++;
    await _secureStorage.write(
      key: _tokenStorageKey,
      value: _accessToken,
    );
  }

  Future<Map<String, dynamic>> getMe() async {
    final result = await _request('GET', '/auth/me');
    final user = Map<String, dynamic>.from(result as Map);
    final userId = (user['id'] as num).toInt();
    await _rememberUser(userId);
    return user;
  }

  Future<void> logout() async {
    try {
      if (_accessToken != null) {
        await _request('POST', '/auth/logout');
      }
    } finally {
      _accessToken = null;
      _currentUserId = null;
      _sessionGeneration++;
      try {
        await _secureStorage.delete(key: _tokenStorageKey);
      } catch (_) {
        // Clear other local session data even if secure storage reports an error.
      }
      try {
        await _secureStorage.delete(key: _accountStorageKey);
      } catch (_) {
        // The in-memory account id is already cleared.
      }
      await CarSnapshotStore.instance.clearAll();
    }
  }

  Future<void> saveCarSnapshot({
    required int carId,
    required Map<String, dynamic> carJson,
    required List<Map<String, dynamic>> maintenanceJson,
  }) async {
    final userId = _currentUserId;
    if (userId == null) return;
    final generation = _sessionGeneration;
    await CarSnapshotStore.instance.save(
      userId: userId,
      carId: carId,
      carJson: carJson,
      maintenanceJson: maintenanceJson,
    );
    // If logout/account-switch happened while SQLite was writing, remove the
    // just-written row for the old session rather than leaving a late snapshot.
    if (generation != _sessionGeneration || userId != _currentUserId) {
      await CarSnapshotStore.instance.deleteForCar(
        userId: userId,
        carId: carId,
      );
    }
  }

  Future<CachedCarSnapshot?> getCarSnapshot(int carId) async {
    final userId = _currentUserId;
    if (userId == null) return null;
    return CarSnapshotStore.instance.getForCar(
      userId: userId,
      carId: carId,
    );
  }

  Future<List<CachedCarSnapshot>> getCachedCards() async {
    final userId = _currentUserId;
    if (userId == null) return [];
    return CarSnapshotStore.instance.listForUser(userId);
  }

  Future<void> _deleteCachedCard(int carId) async {
    final userId = _currentUserId;
    if (userId == null) return;
    await CarSnapshotStore.instance.deleteForCar(
      userId: userId,
      carId: carId,
    );
  }

  Future<Map<String, dynamic>> getCars({
    String search = '',
    int limit = 20,
    int offset = 0,
  }) async {
    final query = <String, String>{
      'limit': '$limit',
      'offset': '$offset',
    };
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    final uri = Uri(path: '/cars', queryParameters: query);
    final result = await _request('GET', uri.toString());
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> getCar(int id) async {
    final result = await _request('GET', '/cars/$id');
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> createCar(Map<String, dynamic> data) async {
    final result = await _request('POST', '/cars', body: data);
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> updateCar(
    int id,
    Map<String, dynamic> data,
  ) async {
    final result = await _request('PATCH', '/cars/$id', body: data);
    await _deleteCachedCard(id);
    return Map<String, dynamic>.from(result as Map);
  }

  Future<void> deleteCar(int id) async {
    await _request('DELETE', '/cars/$id');
    await _deleteCachedCard(id);
  }

  Future<List<Map<String, dynamic>>> getMaintenanceRecords(int carId) async {
    final result = await _request('GET', '/cars/$carId/maintenance');
    if (result is! List) {
      throw const ApiException(
        statusCode: 500,
        message: 'РЎРµСЂРІРµСЂ РІРµСЂРЅСѓР» РЅРµРєРѕСЂСЂРµРєС‚РЅС‹Р№ СЃРїРёСЃРѕРє РѕР±СЃР»СѓР¶РёРІР°РЅРёСЏ.',
      );
    }
    return result
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  Future<Map<String, dynamic>> createMaintenanceRecord(
    int carId,
    Map<String, dynamic> data,
  ) async {
    final result = await _request(
      'POST',
      '/cars/$carId/maintenance',
      body: data,
    );
    await _deleteCachedCard(carId);
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> updateMaintenanceRecord(
    int carId,
    int recordId,
    Map<String, dynamic> data,
  ) async {
    final result = await _request(
      'PATCH',
      '/cars/$carId/maintenance/$recordId',
      body: data,
    );
    await _deleteCachedCard(carId);
    return Map<String, dynamic>.from(result as Map);
  }

  Future<void> deleteMaintenanceRecord(int carId, int recordId) async {
    await _request('DELETE', '/cars/$carId/maintenance/$recordId');
    await _deleteCachedCard(carId);
  }
}
