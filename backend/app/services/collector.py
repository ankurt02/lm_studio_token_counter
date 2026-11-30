import json
import shutil
import subprocess
import sys
import threading
import time
from typing import Any

import httpx

from app.db.repository import TelemetryRepository, utc_now_iso
from app.services.broadcaster import EventBroadcaster
from app.services.dedup import ProxyDeduplicator


def _safe_int(value: Any, default: int = 0) -> int:
    try:
        return int(value) if value is not None else default
    except (TypeError, ValueError):
        return default


def _safe_float(value: Any, default: float = 0.0) -> float:
    try:
        return float(value) if value is not None else default
    except (TypeError, ValueError):
        return default


def parse_lms_log_line(line: str) -> dict[str, Any] | None:
    """Extract metadata-only token telemetry from an lms JSON log event."""

    try:
        root = json.loads(line)
    except (json.JSONDecodeError, TypeError):
        return None

    if not isinstance(root, dict):
        return None

    inner = (
        root.get("data")
        if isinstance(root.get("data"), dict)
        else root
    )

    # Only accept completed prediction output events.
    event_type = inner.get("type") or root.get("type")

    if event_type != "llm.prediction.output":
        return None

    model_id = (
        inner.get("modelIdentifier")
        or inner.get("model")
        or root.get("modelIdentifier")
        or "unknown-model"
    )

    stats = (
        inner.get("stats")
        if isinstance(inner.get("stats"), dict)
        else {}
    )

    usage = (
        inner.get("usage")
        if isinstance(inner.get("usage"), dict)
        else {}
    )

    input_tokens = _safe_int(
        usage.get("prompt_tokens")
        or stats.get("promptTokensCount")
        or stats.get("prompt_tokens")
    )

    output_tokens = _safe_int(
        usage.get("completion_tokens")
        or stats.get("predictedTokensCount")
        or usage.get("output_tokens")
        or stats.get("completion_tokens")
    )

    total_tokens = _safe_int(
        usage.get("total_tokens")
        or stats.get("totalTokensCount"),
        input_tokens + output_tokens,
    )

    if input_tokens == 0 and output_tokens == 0:
        return None

    ttft_sec = _safe_float(
        stats.get("timeToFirstTokenSec")
        or stats.get("time_to_first_token")
    )
    
    event_timestamp = root.get("timestamp")

    external_ref = (
        f"lmstudio:{event_timestamp}:{model_id}"
        if event_timestamp is not None
        else None
    )

    return {
        "model_id": str(model_id),
        "input_tokens": input_tokens,
        "output_tokens": output_tokens,
        "total_tokens": total_tokens,
        "tokens_per_second": _safe_float(
            stats.get("tokensPerSecond")
            or stats.get("tokens_per_second")
        ),
        "ttft_ms": round(ttft_sec * 1000.0, 1),
        "stop_reason": str(
            stats.get("stopReason")
            or stats.get("stop_reason")
            or "eosFound"
        ),
        "external_ref": external_ref,
    }


def get_active_models(lm_studio_url: str) -> list[dict[str, Any]]:
    """Query loaded models using LMS CLI, falling back to REST."""

    lms_bin = shutil.which("lms")

    if lms_bin:
        try:
            creation_flags = (
                subprocess.CREATE_NO_WINDOW
                if sys.platform == "win32"
                else 0
            )

            proc = subprocess.run(
                [lms_bin, "ps", "--json"],
                capture_output=True,
                text=True,
                timeout=3.0,
                check=False,
                creationflags=creation_flags,
            )

            if proc.returncode == 0 and proc.stdout.strip():
                parsed = json.loads(proc.stdout)

                if isinstance(parsed, list):
                    return parsed

                if isinstance(parsed, dict) and "models" in parsed:
                    return parsed["models"]

        except Exception:
            pass

    try:
        response = httpx.get(
            f"{lm_studio_url}/api/v0/models",
            timeout=1.5,
        )

        if response.status_code == 200:
            items = response.json().get("data", [])

            return [
                model
                for model in items
                if model.get("state") == "loaded"
            ]

    except Exception:
        pass

    return []


class LmsLogCollector:
    """Background collector for direct LM Studio GUI generations."""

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

        self._skip_next_output = False

        # Diagnostic tracking.
        self._last_event_signature: tuple | None = None
        self._last_event_time = 0.0

    def start(self) -> None:
        if self._thread and self._thread.is_alive():
            return

        self._stop_event.clear()

        self._thread = threading.Thread(
            target=self._run_loop,
            name="lms-log-collector",
            daemon=True,
        )

        self._thread.start()

    def stop(self) -> None:
        self._stop_event.set()

    def _run_loop(self) -> None:
        creation_flags = (
            subprocess.CREATE_NO_WINDOW
            if sys.platform == "win32"
            else 0
        )

        while not self._stop_event.is_set():

            lms_bin = shutil.which("lms")

            if not lms_bin:
                self._stop_event.wait(10.0)
                continue

            proc = None

            try:
                proc = subprocess.Popen(
                    [lms_bin, "log", "stream", "--json"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    bufsize=1,
                    creationflags=creation_flags,
                )

                assert proc.stdout is not None

                for line in proc.stdout:

                    if self._stop_event.is_set():
                        break

                    raw_line = line.strip()

                    if not raw_line:
                        continue

                    # -----------------------------------------
                    # 1. Detect internal LM Studio auto-title calls
                    # -----------------------------------------

                    try:
                        peek = json.loads(raw_line)

                        inner = (
                            peek.get("data")
                            if isinstance(peek.get("data"), dict)
                            else peek
                        )

                        if inner.get("type") == "llm.prediction.input":

                            prompt_text = str(
                                inner.get("input") or ""
                            ).lower()

                            is_title_call = (
                                "title" in prompt_text
                                and (
                                    "conversation" in prompt_text
                                    or "chat" in prompt_text
                                    or "summarize" in prompt_text
                                )
                            )

                            self._skip_next_output = is_title_call

                            continue

                    except (json.JSONDecodeError, AttributeError):
                        pass

                    # -----------------------------------------
                    # 2. Parse completed generation
                    # -----------------------------------------

                    event = parse_lms_log_line(raw_line)

                    if not event:
                        continue

                    # -----------------------------------------
                    # 3. Skip hidden auto-title generation
                    # -----------------------------------------

                    if self._skip_next_output:
                        self._skip_next_output = False

                        print(
                            "[LMS TELEMETRY] Skipped internal "
                            "auto-title generation."
                        )

                        continue

                    # -----------------------------------------
                    # 4. Diagnostic logging
                    # -----------------------------------------

                    print(
                        "[LMS TELEMETRY] "
                        f"Model={event['model_id']} | "
                        f"Input={event['input_tokens']} | "
                        f"Output={event['output_tokens']} | "
                        f"Total={event['total_tokens']}"
                    )

                    # -----------------------------------------
                    # 5. Proxy deduplication
                    # -----------------------------------------

                    if self.dedup.consume_if_duplicate(
                        event["model_id"],
                        event["output_tokens"],
                    ):
                        print(
                            "[LMS TELEMETRY] "
                            "Duplicate proxy event skipped."
                        )

                        continue

                    # -----------------------------------------
                    # 6. Insert telemetry
                    # -----------------------------------------

                    timestamp = utc_now_iso()

                    row_id = self.repo.insert_event(
                        model_id=event["model_id"],
                        input_tokens=event["input_tokens"],
                        output_tokens=event["output_tokens"],
                        agent_name="lm_studio",
                        total_tokens=event["total_tokens"],
                        tokens_per_second=event["tokens_per_second"],
                        ttft_ms=event["ttft_ms"],
                        stop_reason=event["stop_reason"],
                        timestamp=timestamp,
                        external_ref=event["external_ref"],
                    )

                    # -----------------------------------------
                    # 7. Broadcast dashboard update
                    # -----------------------------------------

                    if row_id:
                        self.broadcaster.publish(
                            "token_logged",
                            {
                                "id": row_id,
                                "timestamp": timestamp,
                                "agent_name": "lm_studio",
                                **event,
                            },
                        )

            except Exception as exc:
                print(
                    f"[LMS TELEMETRY] Collector error: {exc}"
                )

            finally:
                if proc and proc.poll() is None:
                    proc.terminate()

                    try:
                        proc.wait(timeout=2.0)
                    except subprocess.TimeoutExpired:
                        proc.kill()

            if not self._stop_event.is_set():
                self._stop_event.wait(5.0)
