import 'package:data_table_2/data_table_2.dart';
import 'package:fl_chart/fl_chart.dart' hide TooltipDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:frontend/services/api.client.dart';
import '../widgets/side.tooltip.dart';
import 'package:intl/intl.dart';
import '../models/telemetry.models.dart';
import '../providers/dashboard.providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static final NumberFormat _compactFmt = NumberFormat.compact();
  static final NumberFormat _intFmt = NumberFormat.decimalPattern();

  static const List<Color> _palette = <Color>[
    Color(0xFF6366F1),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
    Color(0xFF8B5CF6),
  ];

  @override
 @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep the background 8s lightweight ticker alive without rebuilding this root widget
    ref.listen(sseListenerProvider, (_, __) => {});

    final range = ref.watch(selectedRangeProvider);
    final selectedAgent = ref.watch(selectedAgentProvider);
    final selectedModel = ref.watch(selectedModelProvider);

    final healthAsync = ref.watch(healthProvider);
    final activeModelsAsync = ref.watch(activeModelsProvider);
    final timeseriesAsync = ref.watch(timeseriesProvider);
    final byAgentAsync = ref.watch(byAgentProvider);
    final byModelAsync = ref.watch(byModelProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: <Widget>[
            const Icon(Icons.token_rounded, color: Color(0xFF6366F1)),
            const SizedBox(width: 10),
            const Text(
              'Token Counter',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const SizedBox(width: 16),
            _buildActiveModelBadge(activeModelsAsync),
          ],
        ),
        actions: <Widget>[
          _buildRangeSelector(ref, range),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Refresh now',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.read(fullRefreshTickProvider.notifier).state++;
            },
          ),
          IconButton(
            tooltip: 'Agent Proxy & Privacy Settings',
            icon: const Icon(Icons.shield_outlined),
            onPressed: () => _showPrivacyAndSetupDialog(context, ref, healthAsync),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (selectedAgent != null || selectedModel != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Wrap(
                  spacing: 8,
                  children: <Widget>[
                    if (selectedAgent != null)
                      InputChip(
                        label: Text('Agent: $selectedAgent'),
                        onDeleted: () =>
                            ref.read(selectedAgentProvider.notifier).state = null,
                      ),
                    if (selectedModel != null)
                      InputChip(
                        label: Text('Model: $selectedModel'),
                        onDeleted: () =>
                            ref.read(selectedModelProvider.notifier).state = null,
                      ),
                  ],
                ),
              ),

            // Row 1: Scoped Consumer — updates ONLY the integer counters in-place
            _buildKpiRow(),
            const SizedBox(height: 20),

            // Row 2: Static Charts (only rebuild when range/agent/model filter changes)
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 960;
                final trendCard = _buildTimeseriesCard(timeseriesAsync, range);
                final agentCard =
                    _buildAgentBreakdownCard(ref, byAgentAsync, selectedAgent);

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(flex: 13, child: trendCard),
                      const SizedBox(width: 20),
                      Expanded(flex: 7, child: agentCard),
                    ],
                  );
                }
                return Column(
                  children: <Widget>[
                    trendCard,
                    const SizedBox(height: 20),
                    agentCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 20),

            // Row 3: Model Leaderboard + Scoped Consumer for Recent Activity
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 1100;
                final modelsCard =
                    _buildModelsLeaderboardCard(ref, byModelAsync, selectedModel);
                final logsCard = _buildRecentLogsCard();

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(flex: 5, child: modelsCard),
                      const SizedBox(width: 20),
                      Expanded(flex: 7, child: logsCard),
                    ],
                  );
                }
                return Column(
                  children: <Widget>[
                    modelsCard,
                    const SizedBox(height: 20),
                    logsCard,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildActiveModelBadge(AsyncValue<List<ActiveModelInfo>> activeAsync) {
    return activeAsync.when(
      data: (models) {
        final hasModel = models.isNotEmpty;
        final label = hasModel ? models.first.id : 'No model loaded';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: (hasModel ? Colors.green : Colors.grey).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: (hasModel ? Colors.green : Colors.grey).withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.circle,
                size: 8,
                color: hasModel ? Colors.greenAccent : Colors.grey,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const Chip(label: Text('Backend offline')),
    );
  }

  Widget _buildRangeSelector(WidgetRef ref, TimeRange current) {
    return SegmentedButton<TimeRange>(
      showSelectedIcon: false,
      segments: TimeRange.values
          .map(
            (r) => ButtonSegment<TimeRange>(
              value: r,
              label: Text(r.label),
            ),
          )
          .toList(),
      selected: <TimeRange>{current},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          ref.read(selectedRangeProvider.notifier).state = selection.first;
        }
      },
    );
  }

 Widget _buildKpiRow() {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: <Widget>[
        _LiveKpiCard(
          title: 'Total Tokens',
          icon: Icons.analytics_outlined,
          accent: const Color(0xFF6366F1),
          valueBuilder: (ref) {
            final total = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.totalTokens),
            );
            return total != null ? _intFmt.format(total) : '—';
          },
          subtitleBuilder: (ref) {
            final reqs = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.requestCount),
            );
            final tps = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.avgTokensPerSecond),
            );
            if (reqs == null) return 'Loading...';
            return '${_intFmt.format(reqs)} requests • ${tps ?? 0} tok/s avg';
          },
        ),
        _LiveKpiCard(
       title: 'Input Tokens',
       icon: Icons.input_rounded,
       accent: const Color(0xFF06B6D4),
       tooltipMessage:
           'Counts exact prompt tokens sent to the model. ',
       tooltipStatus:
           'LM Studio\'s context bar may appear slightly higher because it also includes hidden system & chat-template wrapper tokens.',
       valueBuilder: (ref) {
         final inp = ref.watch(
           overviewProvider.select((a) => a.valueOrNull?.inputTokens),
         );
         return inp != null ? _intFmt.format(inp) : '—';
       },
       subtitleBuilder: (ref) {
         final inp = ref.watch(
           overviewProvider.select((a) => a.valueOrNull?.inputTokens),
         );
         final total = ref.watch(
           overviewProvider.select((a) => a.valueOrNull?.totalTokens),
         );
         if (inp == null || total == null || total == 0) {
           return 'Prompt context';
         }
         return '${((inp / total) * 100).toStringAsFixed(1)}% of total';
       },
     ), 
        _LiveKpiCard(
          title: 'Output Tokens',
          icon: Icons.output_rounded,
          accent: const Color(0xFF10B981),
          valueBuilder: (ref) {
            final out = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.outputTokens),
            );
            return out != null ? _intFmt.format(out) : '—';
          },
          subtitleBuilder: (ref) {
            final out = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.outputTokens),
            );
            final total = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.totalTokens),
            );
            if (out == null || total == null || total == 0) return 'Generated tokens';
            return '${((out / total) * 100).toStringAsFixed(1)}% of total';
          },
        ),
        _LiveKpiCard(
          title: 'Most Used Model',
          icon: Icons.memory_rounded,
          accent: const Color(0xFFF59E0B),
          valueBuilder: (ref) {
            final modelId = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.mostUsedModel?.modelId),
            );
            return modelId ?? 'None yet';
          },
          subtitleBuilder: (ref) {
            final tokens = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.mostUsedModel?.totalTokens),
            );
            final share = ref.watch(
              overviewProvider.select((a) => a.valueOrNull?.mostUsedModel?.sharePct),
            );
            if (tokens == null) return 'No data in range';
            return '${_compactFmt.format(tokens)} tokens (${share ?? 0}%)';
          },
        ),
      ],
    );
  }


  Widget _buildTimeseriesCard(
    AsyncValue<List<TimeseriesBucket>> seriesAsync,
    TimeRange range,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'Token Usage Over Time (${range.label})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Row(
                  children: const <Widget>[
                    _LegendDot(color: Color(0xFF6366F1), label: 'Input'),
                    SizedBox(width: 12),
                    _LegendDot(color: Color(0xFF10B981), label: 'Output'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 260,
              child: seriesAsync.when(
                data: (series) {
                  if (series.isEmpty) {
                    return const Center(child: Text('No token events in this range.'));
                  }
                  final maxVal = series
                      .map((e) => e.totalTokens.toDouble())
                      .reduce((a, b) => a > b ? a : b);

                  return BarChart(
                    BarChartData(
                      maxY: maxVal * 1.15,
                      gridData: const FlGridData(show: true, drawVerticalLine: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 48,
                            getTitlesWidget: (val, _) => Text(
                              _compactFmt.format(val),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= series.length) {
                                return const SizedBox.shrink();
                              }
                              final step = (series.length / 6).ceil().clamp(1, 99);
                              if (idx % step != 0) return const SizedBox.shrink();
                              final raw = series[idx].bucket;
                              final shortLabel =
                                  raw.length > 10 ? raw.substring(11, 16) : raw.substring(5);
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(shortLabel, style: const TextStyle(fontSize: 10)),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List<BarChartGroupData>.generate(series.length, (i) {
                        final item = series[i];
                        final inp = item.inputTokens.toDouble();
                        final out = item.outputTokens.toDouble();
                        return BarChartGroupData(
                          x: i,
                          barRods: <BarChartRodData>[
                            BarChartRodData(
                              toY: inp + out,
                              width: series.length > 24 ? 6 : 14,
                              borderRadius: BorderRadius.circular(3),
                              rodStackItems: <BarChartRodStackItem>[
                                BarChartRodStackItem(0, inp, const Color(0xFF6366F1)),
                                BarChartRodStackItem(
                                    inp, inp + out, const Color(0xFF10B981)),
                              ],
                            ),
                          ],
                        );
                      }),
                    ),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgentBreakdownCard(
    WidgetRef ref,
    AsyncValue<List<AgentStat>> agentsAsync,
    String? selectedAgent,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Usage by Agent / Source',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 264,
              child: agentsAsync.when(
                data: (agents) {
                  if (agents.isEmpty) {
                    return const Center(child: Text('No agent activity yet.'));
                  }
                  return Column(
                    children: <Widget>[
                      SizedBox(
                        height: 150,
                        child: PieChart(
                          PieChartData(
                            centerSpaceRadius: 36,
                            sectionsSpace: 2,
                            sections: List<PieChartSectionData>.generate(
                              agents.length,
                              (i) {
                                final a = agents[i];
                                final color = _palette[i % _palette.length];
                                return PieChartSectionData(
                                  value: a.totalTokens.toDouble(),
                                  color: color,
                                  radius: 42,
                                  title: '${a.sharePct.toStringAsFixed(0)}%',
                                  titleStyle: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.builder(
                          itemCount: agents.length,
                          itemBuilder: (_, i) {
                            final a = agents[i];
                            final color = _palette[i % _palette.length];
                            final isSelected = selectedAgent == a.agentName;
                            return InkWell(
                              onTap: () {
                                ref.read(selectedAgentProvider.notifier).state =
                                    isSelected ? null : a.agentName;
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: <Widget>[
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: color,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        a.agentName,
                                        style: TextStyle(
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${_compactFmt.format(a.totalTokens)} (${a.sharePct}%)',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModelsLeaderboardCard(
    WidgetRef ref,
    AsyncValue<List<ModelStat>> modelsAsync,
    String? selectedModel,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Most Used Models (Click to Filter)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            modelsAsync.when(
              data: (models) {
                if (models.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: Text('No model usage recorded.')),
                  );
                }
                return Column(
                  children: List<Widget>.generate(models.length, (i) {
                    final m = models[i];
                    final color = _palette[i % _palette.length];
                    final isSelected = selectedModel == m.modelId;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        ref.read(selectedModelProvider.notifier).state =
                            isSelected ? null : m.modelId;
                      },
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: isSelected
                              ? color.withValues(alpha: 0.14)
                              : Colors.transparent,
                          border: Border.all(
                            color: isSelected
                                ? color
                                : Colors.grey.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    m.modelId,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                Text(
                                  '${_intFmt.format(m.totalTokens)} tok (${m.sharePct}%)',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: (m.sharePct / 100.0).clamp(0.0, 1.0),
                              color: color,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${m.requestCount} requests • ${m.avgTokensPerSecond} tok/s • TTFT ${m.avgTtftMs} ms',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e'),
            ),
          ],
        ),
      ),
    );
  }

Widget _buildRecentLogsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Recent Token Activity (Metadata Only)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 340,
              child: Consumer(
                builder: (context, ref, _) {
                  final logsAsync = ref.watch(recentLogsProvider);
                  final items = logsAsync.valueOrNull;

                  if (items == null) {
                    if (logsAsync.hasError) {
                      return Center(child: Text('Error: ${logsAsync.error}'));
                    }
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (items.isEmpty) {
                    return const Center(child: Text('No recent activity.'));
                  }

                  return DataTable2(
                    columnSpacing: 12,
                    horizontalMargin: 8,
                    minWidth: 560,
                    columns: const <DataColumn2>[
                      DataColumn2(label: Text('Time (UTC)'), size: ColumnSize.M),
                      DataColumn2(label: Text('Agent'), size: ColumnSize.S),
                      DataColumn2(label: Text('Model'), size: ColumnSize.L),
                      DataColumn2(label: Text('In'), numeric: true, size: ColumnSize.S),
                      DataColumn2(label: Text('Out'), numeric: true, size: ColumnSize.S),
                      DataColumn2(label: Text('Tok/s'), numeric: true, size: ColumnSize.S),
                    ],
                    rows: items.map((log) {
                      final shortTs = log.timestamp.length >= 16
                          ? log.timestamp.substring(5, 16).replaceFirst('T', ' ')
                          : log.timestamp;
                      return DataRow2(
                        cells: <DataCell>[
                          DataCell(Text(shortTs, style: const TextStyle(fontSize: 12))),
                          DataCell(Text(log.agentName, style: const TextStyle(fontSize: 12))),
                          DataCell(
                            Text(
                              log.modelId,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          DataCell(Text(_intFmt.format(log.inputTokens))),
                          DataCell(Text(_intFmt.format(log.outputTokens))),
                          DataCell(
                            Text(log.tokensPerSecond?.toStringAsFixed(1) ?? '-'),
                          ),
                        ],
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }



  void _showPrivacyAndSetupDialog(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<HealthStatus> healthAsync,
  ) {
    const proxySnippet = 'http://127.0.0.1:8080/agent/vscode/v1';
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final health = healthAsync.valueOrNull;
        return AlertDialog(
          title: const Text('Privacy & Agent Setup'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '100% Local • Zero Prompts Stored • Loopback Only (127.0.0.1)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Text('LM Studio CLI (`lms`): ${health?.lmsCliAvailable == true ? "Detected" : "Not found in PATH"}'),
                Text('LM Studio Server: ${health?.lmStudioReachable == true ? "Reachable" : "Not running on :1234"}'),
                if (health != null) Text('SQLite DB: ${health.dbPath}', style: const TextStyle(fontSize: 12)),
                const Divider(height: 24),
                const Text(
                  'Track VS Code or Custom Local Projects (Optional):',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Expanded(
                        child: SelectableText(
                          proxySnippet,
                          style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(const ClipboardData(text: proxySnippet));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Copied Base URL to clipboard')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              icon: const Icon(Icons.delete_forever_rounded),
              label: const Text('Wipe All Telemetry Data'),
              onPressed: () async {
                final deleted = await ref.read(apiClientProvider).wipeAllData();
                ref.read(fullRefreshTickProvider.notifier).state++;
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Deleted $deleted token events.')),
                  );
                }
              },
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}

class _LiveKpiCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final String Function(WidgetRef ref) valueBuilder;
  final String Function(WidgetRef ref) subtitleBuilder;
  final String? tooltipMessage;
  final String? tooltipStatus;

  const _LiveKpiCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.valueBuilder,
    required this.subtitleBuilder,
    this.tooltipMessage,
    this.tooltipStatus,
  });

  @override
  Widget build(BuildContext context) {
    final card = SizedBox(
      width: 265,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 18, color: accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.72),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (tooltipMessage != null)
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.amber.withValues(alpha: 0.12),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.45),
                          width: 1,
                        ),
                      ),
                      child: const Icon(
                        Icons.question_mark_rounded,
                        size: 12,
                        color: Color(0xFFFFE082),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Consumer(
                builder: (context, ref, _) {
                  return Text(
                    valueBuilder(ref),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                },
              ),
              const SizedBox(height: 4),
              Consumer(
                builder: (context, ref, _) {
                  return Text(
                    subtitleBuilder(ref),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );

    if (tooltipMessage != null) {
      return SideTooltip(
        message: tooltipMessage!,
        messageStatus: tooltipStatus,
        direction: TooltipDirection.bottom,
        child: card,
      );
    }

    return card;
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}