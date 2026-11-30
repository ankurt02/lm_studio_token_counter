-- 1. Core telemetry table (metadata only — zero prompt/response text)
CREATE TABLE IF NOT EXISTS token_events (
    id                INTEGER PRIMARY KEY AUTOINCREMENT,
    timestamp         TEXT NOT NULL,                 -- UTC ISO-8601: '2026-11-30T08:45:00Z'
    agent_name        TEXT NOT NULL DEFAULT 'lm_studio',
    model_id          TEXT NOT NULL,
    input_tokens      INTEGER NOT NULL DEFAULT 0,
    output_tokens     INTEGER NOT NULL DEFAULT 0,
    total_tokens      INTEGER NOT NULL DEFAULT 0,
    tokens_per_second REAL,
    ttft_ms           REAL,
    stop_reason       TEXT,
    external_ref      TEXT UNIQUE                    -- Deduplication key for history imports
);

-- Indexes for fast 1D / 1W / 1M / 1Y / All-Time aggregations
CREATE INDEX IF NOT EXISTS idx_events_timestamp   ON token_events(timestamp);
CREATE INDEX IF NOT EXISTS idx_events_model_time  ON token_events(model_id, timestamp);
CREATE INDEX IF NOT EXISTS idx_events_agent_time  ON token_events(agent_name, timestamp);

-- 2. Local settings & user consent flags
CREATE TABLE IF NOT EXISTS app_settings (
    key        TEXT PRIMARY KEY,
    value      TEXT NOT NULL,
    updated_at TEXT NOT NULL
);