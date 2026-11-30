import json
import re
import time
from typing import Any

import httpx
from flask import Blueprint, Response, current_app, jsonify, request, stream_with_context

from app.db.repository import TelemetryRepository, utc_now_iso
from app.services.broadcaster import EventBroadcaster
from app.services.dedup import ProxyDeduplicator

proxy_bp = Blueprint("proxy", __name__)

SAFE_AGENT_RE = re.compile(r"[^a-zA-Z0-9._-]")


def sanitize_agent_name(raw: str) -> str:
    cleaned = SAFE_AGENT_RE.sub("_", raw.strip())[:64]
    return cleaned or "external_agent"


def _record_completion(
    agent_name: str,
    model_id: str,
    usage: dict[str, Any],
    stats: dict[str, Any] | None = None,
    elapsed_sec: float | None = None,
) -> None:
    input_tokens = int(usage.get("prompt_tokens") or 0)
    output_tokens = int(usage.get("completion_tokens") or 0)
    total_tokens = int(usage.get("total_tokens") or (input_tokens + output_tokens))

    if input_tokens == 0 and output_tokens == 0:
        return

    stats = stats or {}
    tps = stats.get("tokens_per_second")
    if tps is None and elapsed_sec and elapsed_sec > 0 and output_tokens > 0:
        tps = round(output_tokens / elapsed_sec, 2)

    ttft_sec = stats.get("time_to_first_token")
    ttft_ms = round(float(ttft_sec) * 1000, 1) if ttft_sec is not None else None
    stop_reason = stats.get("stop_reason")

    repo: TelemetryRepository = current_app.extensions["repo"]
    dedup: ProxyDeduplicator = current_app.extensions["dedup"]
    broadcaster: EventBroadcaster = current_app.extensions["broadcaster"]

    dedup.register_proxied_event(model_id=model_id, output_tokens=output_tokens)
    ts = utc_now_iso()
    row_id = repo.insert_event(
        model_id=model_id,
        input_tokens=input_tokens,
        output_tokens=output_tokens,
        agent_name=agent_name,
        total_tokens=total_tokens,
        tokens_per_second=round(float(tps), 2) if tps is not None else None,
        ttft_ms=ttft_ms,
        stop_reason=str(stop_reason) if stop_reason else None,
        timestamp=ts,
    )

    if row_id:
        broadcaster.publish(
            "token_logged",
            {
                "id": row_id,
                "timestamp": ts,
                "agent_name": agent_name,
                "model_id": model_id,
                "input_tokens": input_tokens,
                "output_tokens": output_tokens,
                "total_tokens": total_tokens,
            },
        )


@proxy_bp.get("/agent/<agent_name>/v1/models")
def proxy_models(agent_name: str):
    lm_url = current_app.config["LM_STUDIO_URL"]
    try:
        resp = httpx.get(f"{lm_url}/v1/models", timeout=5.0)
        return Response(resp.content, status=resp.status_code, content_type=resp.headers.get("content-type", "application/json"))
    except httpx.RequestError as exc:
        return jsonify({"error": f"LM Studio unreachable at {lm_url}: {exc}"}), 502


@proxy_bp.post("/agent/<agent_name>/v1/chat/completions")
def proxy_chat_completions(agent_name: str):
    safe_agent = sanitize_agent_name(agent_name)
    lm_url = current_app.config["LM_STUDIO_URL"]
    target_url = f"{lm_url}/v1/chat/completions"

    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "Invalid JSON body"}), 400

    # Privacy opt-out header if user wants to run an untracked test
    track_usage = request.headers.get("X-Track-Usage", "true").lower() != "false"
    is_streaming = bool(payload.get("stream", False))

    if is_streaming:
        stream_opts = payload.get("stream_options")
        if not isinstance(stream_opts, dict):
            stream_opts = {}
        stream_opts["include_usage"] = True
        payload["stream_options"] = stream_opts

    forward_headers = {"Content-Type": "application/json"}
    if "Authorization" in request.headers:
        forward_headers["Authorization"] = request.headers["Authorization"]

    start_time = time.monotonic()

    # ── Non-Streaming Forward ─────────────────────────────────────────────
    if not is_streaming:
        try:
            resp = httpx.post(
                target_url,
                json=payload,
                headers=forward_headers,
                timeout=300.0,
            )
        except httpx.RequestError as exc:
            return jsonify({"error": f"LM Studio unreachable: {exc}"}), 502

        if resp.status_code == 200 and track_usage:
            try:
                body = resp.json()
                usage = body.get("usage")
                if isinstance(usage, dict):
                    _record_completion(
                        agent_name=safe_agent,
                        model_id=body.get("model") or payload.get("model") or "unknown-model",
                        usage=usage,
                        stats=body.get("stats"),
                        elapsed_sec=time.monotonic() - start_time,
                    )
            except Exception:
                pass

        return Response(
            resp.content,
            status=resp.status_code,
            content_type=resp.headers.get("content-type", "application/json"),
        )

    # ── Streaming Forward (SSE) ───────────────────────────────────────────
    @stream_with_context
    def stream_generator():
        captured_model = str(payload.get("model") or "unknown-model")
        captured_usage: dict[str, Any] | None = None
        captured_stats: dict[str, Any] | None = None
        buffer = ""

        try:
            with httpx.Client(timeout=300.0) as client:
                with client.stream("POST", target_url, json=payload, headers=forward_headers) as upstream:
                    for chunk in upstream.iter_bytes():
                        yield chunk

                        if not track_usage:
                            continue

                        buffer += chunk.decode("utf-8", errors="ignore")
                        while "\n" in buffer:
                            line, buffer = buffer.split("\n", 1)
                            line = line.strip()
                            if not line.startswith("data:"):
                                continue
                            data_str = line[5:].strip()
                            if data_str == "[DONE]":
                                continue
                            try:
                                frame = json.loads(data_str)
                                if frame.get("model"):
                                    captured_model = str(frame["model"])
                                if isinstance(frame.get("usage"), dict):
                                    captured_usage = frame["usage"]
                                if isinstance(frame.get("stats"), dict):
                                    captured_stats = frame["stats"]
                            except json.JSONDecodeError:
                                pass
        except httpx.RequestError as exc:
            err = json.dumps({"error": f"LM Studio stream error: {exc}"})
            yield f"data: {err}\n\n".encode("utf-8")
        finally:
            if track_usage and captured_usage:
                try:
                    _record_completion(
                        agent_name=safe_agent,
                        model_id=captured_model,
                        usage=captured_usage,
                        stats=captured_stats,
                        elapsed_sec=time.monotonic() - start_time,
                    )
                except Exception:
                    pass

    return Response(stream_generator(), mimetype="text/event-stream")