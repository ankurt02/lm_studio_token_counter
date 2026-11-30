import sqlite3
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Iterator

SCHEMA_PATH = Path(__file__).resolve().parent / "schema.sql"

VALID_RANGES = {"1d", "7d", "30d", "1y", "all"}


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def get_range_cutoff(range_key: str) -> str | None:
    """Return UTC ISO-8601 cutoff timestamp for a range key, or None for 'all'."""
    now = datetime.now(timezone.utc)
    deltas = {
        "1d": timedelta(days=1),
        "7d": timedelta(days=7),
        "30d": timedelta(days=30),
        "1y": timedelta(days=365),
    }
    if range_key not in deltas:
        return None
    return (now - deltas[range_key]).strftime("%Y-%m-%dT%H:%M:%SZ")


def get_bucket_expr(range_key: str) -> str:
    """Return SQLite strftime expression for time-series bucketing."""
    if range_key == "1d":
        return "strftime('%Y-%m-%dT%H:00:00Z', timestamp)"
    if range_key in ("7d", "30d"):
        return "strftime('%Y-%m-%d', timestamp)"
    return "strftime('%Y-%m', timestamp)"


class TelemetryRepository:
    def __init__(self, db_path: Path | str):
        self.db_path = Path(db_path)
        self.db_path.parent.mkdir(parents=True, exist_ok=True)

    @contextmanager
    def _connect(self) -> Iterator[sqlite3.Connection]:
        conn = sqlite3.connect(str(self.db_path), timeout=5.0)
        conn.row_factory = sqlite3.Row
        try:
            conn.execute("PRAGMA journal_mode = WAL;")
            conn.execute("PRAGMA busy_timeout = 5000;")
            conn.execute("PRAGMA foreign_keys = ON;")
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

    def init_db(self) -> None:
        schema_sql = SCHEMA_PATH.read_text(encoding="utf-8")
        with self._connect() as conn:
            conn.executescript(schema_sql)

    def _build_where(
        self,
        range_key: str = "all",
        agent: str | None = None,
        model: str | None = None,
    ) -> tuple[str, list[Any]]:
        clauses: list[str] = []
        params: list[Any] = []

        cutoff = get_range_cutoff(range_key)
        if cutoff is not None:
            clauses.append("timestamp >= ?")
            params.append(cutoff)

        if agent and agent.lower() != "all":
            clauses.append("agent_name = ?")
            params.append(agent)

        if model and model.lower() != "all":
            clauses.append("model_id = ?")
            params.append(model)

        where_sql = f"WHERE {' AND '.join(clauses)}" if clauses else ""
        return where_sql, params

    # ── Writes ────────────────────────────────────────────────────────────

    def insert_event(
        self,
        model_id: str,
        input_tokens: int,
        output_tokens: int,
        agent_name: str = "lm_studio",
        total_tokens: int | None = None,
        tokens_per_second: float | None = None,
        ttft_ms: float | None = None,
        stop_reason: str | None = None,
        timestamp: str | None = None,
        external_ref: str | None = None,
    ) -> int | None:
        ts = timestamp or utc_now_iso()
        total = total_tokens if total_tokens is not None else (input_tokens + output_tokens)

        sql = """
            INSERT OR IGNORE INTO token_events (
                timestamp, agent_name, model_id,
                input_tokens, output_tokens, total_tokens,
                tokens_per_second, ttft_ms, stop_reason, external_ref
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """
        with self._connect() as conn:
            cursor = conn.execute(
                sql,
                (
                    ts,
                    agent_name,
                    model_id,
                    int(input_tokens),
                    int(output_tokens),
                    int(total),
                    tokens_per_second,
                    ttft_ms,
                    stop_reason,
                    external_ref,
                ),
            )
            return cursor.lastrowid if cursor.rowcount > 0 else None

    def wipe_all_events(self) -> int:
        with self._connect() as conn:
            cursor = conn.execute("DELETE FROM token_events")
            return cursor.rowcount

    # ── Analytics Reads ───────────────────────────────────────────────────

    def get_overview(
        self,
        range_key: str = "7d",
        agent: str | None = None,
        model: str | None = None,
    ) -> dict[str, Any]:
        where_sql, params = self._build_where(range_key, agent, model)

        with self._connect() as conn:
            totals_row = conn.execute(
                f"""
                SELECT
                    COUNT(*) AS request_count,
                    COALESCE(SUM(input_tokens), 0) AS input_tokens,
                    COALESCE(SUM(output_tokens), 0) AS output_tokens,
                    COALESCE(SUM(total_tokens), 0) AS total_tokens,
                    ROUND(AVG(tokens_per_second), 2) AS avg_tokens_per_second,
                    ROUND(AVG(ttft_ms), 2) AS avg_ttft_ms
                FROM token_events
                {where_sql}
                """,
                params,
            ).fetchone()

            top_model_row = conn.execute(
                f"""
                SELECT model_id, SUM(total_tokens) AS model_tokens
                FROM token_events
                {where_sql}
                GROUP BY model_id
                ORDER BY model_tokens DESC
                LIMIT 1
                """,
                params,
            ).fetchone()

            agent_rows = conn.execute(
                f"""
                SELECT agent_name, SUM(total_tokens) AS agent_tokens
                FROM token_events
                {where_sql}
                GROUP BY agent_name
                ORDER BY agent_tokens DESC
                """,
                params,
            ).fetchall()

        total_tokens = totals_row["total_tokens"]
        most_used_model = None
        if top_model_row and total_tokens > 0:
            most_used_model = {
                "model_id": top_model_row["model_id"],
                "total_tokens": top_model_row["model_tokens"],
                "share_pct": round((top_model_row["model_tokens"] / total_tokens) * 100, 1),
            }

        return {
            "range": range_key,
            "request_count": totals_row["request_count"],
            "input_tokens": totals_row["input_tokens"],
            "output_tokens": totals_row["output_tokens"],
            "total_tokens": total_tokens,
            "avg_tokens_per_second": totals_row["avg_tokens_per_second"] or 0.0,
            "avg_ttft_ms": totals_row["avg_ttft_ms"] or 0.0,
            "most_used_model": most_used_model,
            "agents": [
                {
                    "agent_name": r["agent_name"],
                    "total_tokens": r["agent_tokens"],
                    "share_pct": round((r["agent_tokens"] / total_tokens) * 100, 1)
                    if total_tokens > 0
                    else 0.0,
                }
                for r in agent_rows
            ],
        }

    def get_timeseries(
        self,
        range_key: str = "7d",
        agent: str | None = None,
        model: str | None = None,
    ) -> list[dict[str, Any]]:
        where_sql, params = self._build_where(range_key, agent, model)
        bucket_expr = get_bucket_expr(range_key)

        with self._connect() as conn:
            rows = conn.execute(
                f"""
                SELECT
                    {bucket_expr} AS bucket,
                    COUNT(*) AS request_count,
                    SUM(input_tokens) AS input_tokens,
                    SUM(output_tokens) AS output_tokens,
                    SUM(total_tokens) AS total_tokens
                FROM token_events
                {where_sql}
                GROUP BY bucket
                ORDER BY bucket ASC
                """,
                params,
            ).fetchall()

        return [dict(r) for r in rows]

    def get_by_agent(
        self,
        range_key: str = "7d",
        model: str | None = None,
    ) -> list[dict[str, Any]]:
        where_sql, params = self._build_where(range_key, agent=None, model=model)

        with self._connect() as conn:
            rows = conn.execute(
                f"""
                SELECT
                    agent_name,
                    COUNT(*) AS request_count,
                    SUM(input_tokens) AS input_tokens,
                    SUM(output_tokens) AS output_tokens,
                    SUM(total_tokens) AS total_tokens,
                    ROUND(AVG(tokens_per_second), 2) AS avg_tokens_per_second
                FROM token_events
                {where_sql}
                GROUP BY agent_name
                ORDER BY total_tokens DESC
                """,
                params,
            ).fetchall()

        grand_total = sum(r["total_tokens"] for r in rows)
        result = []
        for r in rows:
            item = dict(r)
            item["share_pct"] = (
                round((item["total_tokens"] / grand_total) * 100, 1) if grand_total > 0 else 0.0
            )
            result.append(item)
        return result

    def get_by_model(
        self,
        range_key: str = "7d",
        agent: str | None = None,
    ) -> list[dict[str, Any]]:
        where_sql, params = self._build_where(range_key, agent=agent, model=None)

        with self._connect() as conn:
            rows = conn.execute(
                f"""
                SELECT
                    model_id,
                    COUNT(*) AS request_count,
                    SUM(input_tokens) AS input_tokens,
                    SUM(output_tokens) AS output_tokens,
                    SUM(total_tokens) AS total_tokens,
                    ROUND(AVG(tokens_per_second), 2) AS avg_tokens_per_second,
                    ROUND(AVG(ttft_ms), 2) AS avg_ttft_ms
                FROM token_events
                {where_sql}
                GROUP BY model_id
                ORDER BY total_tokens DESC
                """,
                params,
            ).fetchall()

        grand_total = sum(r["total_tokens"] for r in rows)
        result = []
        for r in rows:
            item = dict(r)
            item["share_pct"] = (
                round((item["total_tokens"] / grand_total) * 100, 1) if grand_total > 0 else 0.0
            )
            result.append(item)
        return result

    def get_logs(
        self,
        range_key: str = "all",
        agent: str | None = None,
        model: str | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> dict[str, Any]:
        where_sql, params = self._build_where(range_key, agent, model)
        safe_limit = max(1, min(limit, 500))
        safe_offset = max(0, offset)

        with self._connect() as conn:
            total_count = conn.execute(
                f"SELECT COUNT(*) FROM token_events {where_sql}",
                params,
            ).fetchone()[0]

            rows = conn.execute(
                f"""
                SELECT
                    id, timestamp, agent_name, model_id,
                    input_tokens, output_tokens, total_tokens,
                    tokens_per_second, ttft_ms, stop_reason
                FROM token_events
                {where_sql}
                ORDER BY timestamp DESC, id DESC
                LIMIT ? OFFSET ?
                """,
                [*params, safe_limit, safe_offset],
            ).fetchall()

        return {
            "total": total_count,
            "limit": safe_limit,
            "offset": safe_offset,
            "items": [dict(r) for r in rows],
        }

    # ── Settings / Consent Flags ──────────────────────────────────────────

    def set_setting(self, key: str, value: str) -> None:
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO app_settings (key, value, updated_at)
                VALUES (?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET
                    value = excluded.value,
                    updated_at = excluded.updated_at
                """,
                (key, value, utc_now_iso()),
            )

    def get_all_settings(self) -> dict[str, str]:
        with self._connect() as conn:
            rows = conn.execute("SELECT key, value FROM app_settings").fetchall()
        return {r["key"]: r["value"] for r in rows}