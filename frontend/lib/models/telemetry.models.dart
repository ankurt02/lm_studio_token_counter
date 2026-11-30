enum TimeRange {
  oneDay('1d', 'Today'),
  oneWeek('7d', 'Week'),
  oneMonth('30d', 'Month'),
  oneYear('1y', 'Year'),
  allTime('all', 'All');

  final String apiValue;
  final String label;
  const TimeRange(this.apiValue, this.label);
}

class HealthStatus {
  final String status;
  final bool lmsCliAvailable;
  final bool lmStudioReachable;
  final String lmStudioUrl;
  final String dbPath;

  const HealthStatus({
    required this.status,
    required this.lmsCliAvailable,
    required this.lmStudioReachable,
    required this.lmStudioUrl,
    required this.dbPath,
  });

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    return HealthStatus(
      status: json['status'] as String? ?? 'unknown',
      lmsCliAvailable: json['lms_cli_available'] as bool? ?? false,
      lmStudioReachable: json['lm_studio_reachable'] as bool? ?? false,
      lmStudioUrl: json['lm_studio_url'] as String? ?? 'http://127.0.0.1:1234',
      dbPath: json['db_path'] as String? ?? '',
    );
  }
}

class ActiveModelInfo {
  final String id;
  final String? architecture;
  final String? quantization;

  const ActiveModelInfo({
    required this.id,
    this.architecture,
    this.quantization,
  });

  factory ActiveModelInfo.fromJson(Map<String, dynamic> json) {
    final id = (json['identifier'] ??
            json['modelKey'] ??
            json['id'] ??
            json['path'] ??
            'Loaded Model')
        .toString();
    return ActiveModelInfo(
      id: id,
      architecture: json['architecture']?.toString(),
      quantization: json['quantization']?.toString(),
    );
  }
}

class MostUsedModelSummary {
  final String modelId;
  final int totalTokens;
  final double sharePct;

  const MostUsedModelSummary({
    required this.modelId,
    required this.totalTokens,
    required this.sharePct,
  });

  factory MostUsedModelSummary.fromJson(Map<String, dynamic> json) {
    return MostUsedModelSummary(
      modelId: json['model_id'] as String? ?? 'N/A',
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      sharePct: (json['share_pct'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class OverviewStats {
  final String range;
  final int requestCount;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double avgTokensPerSecond;
  final double avgTtftMs;
  final MostUsedModelSummary? mostUsedModel;

  const OverviewStats({
    required this.range,
    required this.requestCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
    required this.avgTokensPerSecond,
    required this.avgTtftMs,
    this.mostUsedModel,
  });

  factory OverviewStats.fromJson(Map<String, dynamic> json) {
    final topModel = json['most_used_model'];
    return OverviewStats(
      range: json['range'] as String? ?? '7d',
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      avgTokensPerSecond:
          (json['avg_tokens_per_second'] as num?)?.toDouble() ?? 0.0,
      avgTtftMs: (json['avg_ttft_ms'] as num?)?.toDouble() ?? 0.0,
      mostUsedModel: topModel is Map<String, dynamic>
          ? MostUsedModelSummary.fromJson(topModel)
          : null,
    );
  }
}

class TimeseriesBucket {
  final String bucket;
  final int requestCount;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;

  const TimeseriesBucket({
    required this.bucket,
    required this.requestCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
  });

  factory TimeseriesBucket.fromJson(Map<String, dynamic> json) {
    return TimeseriesBucket(
      bucket: json['bucket'] as String? ?? '',
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}

class AgentStat {
  final String agentName;
  final int requestCount;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double avgTokensPerSecond;
  final double sharePct;

  const AgentStat({
    required this.agentName,
    required this.requestCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
    required this.avgTokensPerSecond,
    required this.sharePct,
  });

  factory AgentStat.fromJson(Map<String, dynamic> json) {
    return AgentStat(
      agentName: json['agent_name'] as String? ?? 'unknown',
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      avgTokensPerSecond:
          (json['avg_tokens_per_second'] as num?)?.toDouble() ?? 0.0,
      sharePct: (json['share_pct'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ModelStat {
  final String modelId;
  final int requestCount;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double avgTokensPerSecond;
  final double avgTtftMs;
  final double sharePct;

  const ModelStat({
    required this.modelId,
    required this.requestCount,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
    required this.avgTokensPerSecond,
    required this.avgTtftMs,
    required this.sharePct,
  });

  factory ModelStat.fromJson(Map<String, dynamic> json) {
    return ModelStat(
      modelId: json['model_id'] as String? ?? 'unknown',
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      avgTokensPerSecond:
          (json['avg_tokens_per_second'] as num?)?.toDouble() ?? 0.0,
      avgTtftMs: (json['avg_ttft_ms'] as num?)?.toDouble() ?? 0.0,
      sharePct: (json['share_pct'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class TokenLogItem {
  final int id;
  final String timestamp;
  final String agentName;
  final String modelId;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double? tokensPerSecond;
  final double? ttftMs;
  final String? stopReason;

  const TokenLogItem({
    required this.id,
    required this.timestamp,
    required this.agentName,
    required this.modelId,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
    this.tokensPerSecond,
    this.ttftMs,
    this.stopReason,
  });

  factory TokenLogItem.fromJson(Map<String, dynamic> json) {
    return TokenLogItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      timestamp: json['timestamp'] as String? ?? '',
      agentName: json['agent_name'] as String? ?? 'lm_studio',
      modelId: json['model_id'] as String? ?? 'unknown',
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      tokensPerSecond: (json['tokens_per_second'] as num?)?.toDouble(),
      ttftMs: (json['ttft_ms'] as num?)?.toDouble(),
      stopReason: json['stop_reason'] as String?,
    );
  }
}