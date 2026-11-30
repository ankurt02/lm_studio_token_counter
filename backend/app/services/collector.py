import json
import shutil
import subprocess
import threading
import time
from typing import Any

import httpx

from app.db.repository import TelemetryRepository, utc_now_iso
from app.services.broadcaster import EventBroadcaster
from app.services.dedup import ProxyDeduplicator

import subprocess
import shutil
import time
import json
from datetime import datetime, timezone

def utc_now_iso():
    return datetime.now(timezone.utc).isoformat()

def parse_lms_log_line(line: str) -> dict | None:
    try:
        root = json.loads(line)
    except Exception:
        return None

    if not isinstance(root, dict):
        return None

    # LM Studio wraps its prediction telemetry inside a "data" envelope
    inner = root.get("data") if isinstance(root.get("data"), dict) else root
    
    # We only care about completed prediction output events
    event_type = inner.get("type") or root.get("type")
    if event_type and event_type != "llm.prediction.output":
        return None

    model_id = (
        inner.get("modelIdentifier")
        or inner.get("model")
        or root.get("modelIdentifier")
        or "qwen2.5-coder-3b-instruct"
    )

    stats = inner.get("stats") if isinstance(inner.get("stats"), dict) else {}
    usage = inner.get("usage") if isinstance(inner.get("usage"), dict) else {}

    in_tok = int(
        usage.get("prompt_tokens")
        or stats.get("promptTokensCount")
        or stats.get("prompt_tokens")
        or 0
    )
    out_tok = int(
        usage.get("completion_tokens")
        or stats.get("predictedTokensCount")
        or usage.get("output_tokens")
        or stats.get("completion_tokens")
        or 0
    )
    total_tok = int(
        usage.get("total_tokens")
        or stats.get("totalTokensCount")
        or (in_tok + out_tok)
    )

    if in_tok == 0 and out_tok == 0:
        return None

    # Convert timeToFirstTokenSec to milliseconds if present
    ttft_sec = float(stats.get("timeToFirstTokenSec") or stats.get("time_to_first_token") or 0.0)

    return {
        "model_id": str(model_id),
        "input_tokens": in_tok,
        "output_tokens": out_tok,
        "total_tokens": total_tok,
        "tokens_per_second": float(stats.get("tokensPerSecond") or stats.get("tokens_per_second") or 0.0),
        "ttft_ms": ttft_sec * 1000.0,
        "stop_reason": str(stats.get("stopReason") or stats.get("stop_reason") or "eosFound"),
    }
    
    
def get_active_models(lm_studio_url: str) -> list[dict[str, Any]]:
    """Query currently loaded models via `lms ps --json`, falling back to REST /api/v0/models."""
    lms_bin = shutil.which("lms")
    if lms_bin:
        try:
            proc = subprocess.run(
                [lms_bin, "ps", "--json"],
                capture_output=True,
                text=True,
                timeout=3.0,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                parsed = json.loads(proc.stdout)
                if isinstance(parsed, list):
                    return parsed
                if isinstance(parsed, dict) and "models" in parsed:
                    return parsed["models"]
        except Exception:
            pass

    # Fallback: LM Studio native REST endpoint
    try:
        resp = httpx.get(f"{lm_studio_url}/api/v0/models", timeout=1.5)
        if resp.status_code == 200:
            items = resp.json().get("data", [])
            return [m for m in items if m.get("state") == "loaded"]
    except Exception:
        pass

    return []


class LmsLogCollector:
    """Background daemon thread reading `lms log stream` for direct LM Studio GUI usage."""

    def __init__(
        self,
        repo: TelemetryRepository,
        dedup: ProxyDeduplicator,
        broadcaster: EventBroadcaster,
    ):
        self.repo = repo
        self.dedup = dedup
        self.broadcaster = broadcaster
        self._stop_event = threading.Event()
        self._thread: threading.Thread | None = None

    def start(self) -> None:
        if self._thread and self._thread.is_alive():
            return
        self._thread = threading.Thread(
            target=self._run_loop,
            name="lms-log-collector",
            daemon=True,
        )
        self._thread.start()

    def stop(self) -> None:
        self._stop_event.set()
        
    def _run_loop(self) -> None:
        while not self._stop_event.is_set():
            lms_bin = shutil.which("lms")
            if not lms_bin:
                time.sleep(10.0)
                continue

            proc: subprocess.Popen | None = None
            try:
                proc = subprocess.Popen(
                    [lms_bin, "log", "stream", "--json"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    bufsize=1,
                )

                assert proc.stdout is not None
                for line in proc.stdout:
                    if self._stop_event.is_set():
                        break
                    
                    raw_line = line.strip()
                    if not raw_line:
                        continue

                    # 🔍 DEBUG: Print every raw line from LM Studio CLI
                    print(f"[collector DEBUG] Raw: {raw_line}")

                    event = parse_lms_log_line(raw_line)
                    if not event:
                        continue

                    if self.dedup.consume_if_duplicate(
                        event["model_id"], event["output_tokens"]
                    ):
                        continue

                    ts = utc_now_iso()
                    row_id = self.repo.insert_event(
                        model_id=event["model_id"],
                        input_tokens=event["input_tokens"],
                        output_tokens=event["output_tokens"],
                        agent_name="lm_studio",
                        total_tokens=event["total_tokens"],
                        tokens_per_second=event["tokens_per_second"],
                        ttft_ms=event["ttft_ms"],
                        stop_reason=event["stop_reason"],
                        timestamp=ts,
                    )
                    if row_id:
                        print(f"[collector] Logged {event['total_tokens']} tokens ({event['model_id']})")
                        self.broadcaster.publish(
                            "token_logged",
                            {
                                "id": row_id,
                                "timestamp": ts,
                                "agent_name": "lm_studio",
                                **event,
                            },
                        )

                if proc.stderr:
                    err_out = proc.stderr.read().strip()
                    if err_out:
                        print(f"[collector] lms log stream stderr: {err_out}")
            except Exception as exc:
                print(f"[collector] error: {exc}")
            finally:
                if proc and proc.poll() is None:
                    proc.terminate()

            if not self._stop_event.is_set():
                time.sleep(5.0)