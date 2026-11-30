import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import '../models/telemetry.models.dart';

typedef JsonMap = Map<String, dynamic>;

class TelemetryApiClient {
  static const String defaultBaseUrl = 'http://127.0.0.1:8080';

  final Dio _dio;

  TelemetryApiClient({String baseUrl = defaultBaseUrl})
      : _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 15),
          ),
        );

  JsonMap _asJsonMap(dynamic data) {
    if (data is Map) {
      return JsonMap.from(data);
    }
    return JsonMap();
  }

  List<JsonMap> _asJsonMapList(dynamic data) {
    if (data is! List) return <JsonMap>[];
    final result = <JsonMap>[];
    for (final item in data) {
      if (item is Map) {
        result.add(JsonMap.from(item));
      }
    }
    return result;
  }

  Future<HealthStatus> fetchHealth() async {
    final res = await _dio.get('/api/health');
    return HealthStatus.fromJson(_asJsonMap(res.data));
  }

  Future<List<ActiveModelInfo>> fetchActiveModels() async {
    final res = await _dio.get('/api/lm/active');
    final body = _asJsonMap(res.data);
    return _asJsonMapList(body['models'])
        .map(ActiveModelInfo.fromJson)
        .toList();
  }

  Future<OverviewStats> fetchOverview({
    required TimeRange range,
    String? agent,
    String? model,
  }) async {
    final params = JsonMap();
    params['range'] = range.apiValue;
    if (agent != null && agent.isNotEmpty) params['agent'] = agent;
    if (model != null && model.isNotEmpty) params['model'] = model;

    final res = await _dio.get('/api/stats/overview', queryParameters: params);
    return OverviewStats.fromJson(_asJsonMap(res.data));
    
  }

  Future<List<TimeseriesBucket>> fetchTimeseries({
    required TimeRange range,
    String? agent,
    String? model,
  }) async {
    final params = JsonMap();
    params['range'] = range.apiValue;
    if (agent != null && agent.isNotEmpty) params['agent'] = agent;
    if (model != null && model.isNotEmpty) params['model'] = model;

    final res = await _dio.get('/api/stats/timeseries', queryParameters: params);
    final body = _asJsonMap(res.data);
    return _asJsonMapList(body['series'])
        .map(TimeseriesBucket.fromJson)
        .toList();
  }

  Future<List<AgentStat>> fetchByAgent({
    required TimeRange range,
    String? model,
  }) async {
    final params = JsonMap();
    params['range'] = range.apiValue;
    if (model != null && model.isNotEmpty) params['model'] = model;

    final res = await _dio.get('/api/stats/by-agent', queryParameters: params);
    final body = _asJsonMap(res.data);
    return _asJsonMapList(body['agents'])
        .map(AgentStat.fromJson)
        .toList();
  }

  Future<List<ModelStat>> fetchByModel({
    required TimeRange range,
    String? agent,
  }) async {
    final params = JsonMap();
    params['range'] = range.apiValue;
    if (agent != null && agent.isNotEmpty) params['agent'] = agent;

    final res = await _dio.get('/api/stats/by-model', queryParameters: params);
    final body = _asJsonMap(res.data);
    return _asJsonMapList(body['models'])
        .map(ModelStat.fromJson)
        .toList();
  }

  Future<List<TokenLogItem>> fetchLogs({
    required TimeRange range,
    String? agent,
    String? model,
    int limit = 50,
  }) async {
    final params = JsonMap();
    params['range'] = range.apiValue;
    params['limit'] = limit;
    if (agent != null && agent.isNotEmpty) params['agent'] = agent;
    if (model != null && model.isNotEmpty) params['model'] = model;

    final res = await _dio.get('/api/stats/logs', queryParameters: params);
    final body = _asJsonMap(res.data);
    return _asJsonMapList(body['items'])
        .map(TokenLogItem.fromJson)
        .toList();
  }

  Future<int> wipeAllData() async {
    final res = await _dio.delete('/api/data/wipe');
    final body = _asJsonMap(res.data);
    return (body['deleted_rows'] as num?)?.toInt() ?? 0;
  }

  /// Auto-reconnecting Server-Sent Events stream emitting whenever `token_logged` fires.
  Stream<JsonMap> watchLiveEvents() async* {
    while (true) {
      try {
        final response = await _dio.get<ResponseBody>(
          '/api/events',
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: Duration.zero,
          ),
        );

        final stream = response.data?.stream;
        if (stream != null) {
          String buffer = '';
          String currentEvent = 'message';

          await for (final chunk in stream) {
            buffer += utf8.decode(chunk, allowMalformed: true);
            while (buffer.contains('\n')) {
              final idx = buffer.indexOf('\n');
              final line = buffer.substring(0, idx).trim();
              buffer = buffer.substring(idx + 1);

              if (line.isEmpty) {
                currentEvent = 'message';
                continue;
              }
              if (line.startsWith('event:')) {
                currentEvent = line.substring(6).trim();
              } else if (line.startsWith('data:') &&
                  currentEvent == 'token_logged') {
                final rawJson = line.substring(5).trim();
                try {
                  final decoded = jsonDecode(rawJson);
                  if (decoded is Map) {
                    yield JsonMap.from(decoded);
                  }
                } catch (_) {}
              }
            }
          }
        }
      } catch (_) {
        // Backend unreachable or restarted; retry after 3 seconds
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }
}