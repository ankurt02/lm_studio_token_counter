import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/telemetry.models.dart';
import '../services/api.client.dart';
// import '../services/sse.web.dart';

final apiClientProvider = Provider<TelemetryApiClient>((ref) {
  return TelemetryApiClient();
});

final selectedRangeProvider = StateProvider<TimeRange>((ref) {
  return TimeRange.oneDay;
});

final selectedModelProvider = StateProvider<String?>((ref) => null);
final selectedAgentProvider = StateProvider<String?>((ref) => null);

/// Bumped every 8s ONLY for KPI token counts & recent activity rows
final lightweightTickProvider = StateProvider<int>((ref) => 0);

/// Bumped ONLY when user clicks Refresh or wipes data (reloads heavy charts)
final fullRefreshTickProvider = StateProvider<int>((ref) => 0);

final sseListenerProvider = StreamProvider<JsonMap>((ref) {
  final client = ref.watch(apiClientProvider);
  return client.watchLiveEvents().map((event) {
    Future.microtask(() {
      ref.read(lightweightTickProvider.notifier).state++;
    });
    return event;
  });
});

// ── Heavy / Static Providers (Only refresh on filter change or manual Refresh) ──

final healthProvider = FutureProvider<HealthStatus>((ref) async {
  ref.watch(fullRefreshTickProvider);
  return ref.watch(apiClientProvider).fetchHealth();
});

final activeModelsProvider = FutureProvider<List<ActiveModelInfo>>((ref) async {
  ref.watch(fullRefreshTickProvider);
  return ref.watch(apiClientProvider).fetchActiveModels();
});

final timeseriesProvider = FutureProvider<List<TimeseriesBucket>>((ref) async {
  ref.watch(fullRefreshTickProvider);
  final range = ref.watch(selectedRangeProvider);
  final agent = ref.watch(selectedAgentProvider);
  final model = ref.watch(selectedModelProvider);
  return ref.watch(apiClientProvider).fetchTimeseries(
        range: range,
        agent: agent,
        model: model,
      );
});

final byAgentProvider = FutureProvider<List<AgentStat>>((ref) async {
  ref.watch(fullRefreshTickProvider);
  final range = ref.watch(selectedRangeProvider);
  final model = ref.watch(selectedModelProvider);
  return ref.watch(apiClientProvider).fetchByAgent(
        range: range,
        model: model,
      );
});

final byModelProvider = FutureProvider<List<ModelStat>>((ref) async {
  ref.watch(fullRefreshTickProvider);
  final range = ref.watch(selectedRangeProvider);
  final agent = ref.watch(selectedAgentProvider);
  return ref.watch(apiClientProvider).fetchByModel(
        range: range,
        agent: agent,
      );
});

// ── Lightweight Live Providers (Auto-refresh every 8s) ──────────────────────

final overviewProvider = FutureProvider<OverviewStats>((ref) async {
  ref.watch(lightweightTickProvider);
  ref.watch(fullRefreshTickProvider);
  final range = ref.watch(selectedRangeProvider);
  final agent = ref.watch(selectedAgentProvider);
  final model = ref.watch(selectedModelProvider);
  return ref.watch(apiClientProvider).fetchOverview(
        range: range,
        agent: agent,
        model: model,
      );
});

final recentLogsProvider = FutureProvider<List<TokenLogItem>>((ref) async {
  ref.watch(lightweightTickProvider);
  ref.watch(fullRefreshTickProvider);
  final range = ref.watch(selectedRangeProvider);
  final agent = ref.watch(selectedAgentProvider);
  final model = ref.watch(selectedModelProvider);
  return ref.watch(apiClientProvider).fetchLogs(
        range: range,
        agent: agent,
        model: model,
        limit: 50,
      );
});