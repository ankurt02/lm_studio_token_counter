import httpx
import pytest

from app import create_app
from app.services.collector import parse_lms_log_line


@pytest.fixture()
def app_ctx(tmp_path):
    db_file = tmp_path / "proxy_test.db"
    app = create_app({"TESTING": True, "DB_PATH": str(db_file)})
    yield app


def test_parse_lms_log_line():
    raw = '{"modelIdentifier":"qwen2.5-coder-14b-instruct","stats":{"promptTokensCount":120,"predictedTokensCount":80,"totalTokensCount":200,"tokensPerSecond":36.4,"timeToFirstTokenSec":0.22,"stopReason":"eosFound"}}'
    parsed = parse_lms_log_line(raw)
    assert parsed is not None
    assert parsed["model_id"] == "qwen2.5-coder-14b-instruct"
    assert parsed["input_tokens"] == 120
    assert parsed["output_tokens"] == 80
    assert parsed["tokens_per_second"] == 36.4
    assert parsed["ttft_ms"] == 220.0


def test_non_streaming_proxy_and_dedup(app_ctx, monkeypatch):
    def fake_post(url, json=None, headers=None, timeout=None):
        return httpx.Response(
            200,
            json={
                "id": "chatcmpl-1",
                "model": "qwen2.5-coder-14b-instruct",
                "choices": [{"message": {"role": "assistant", "content": "Hello!"}}],
                "usage": {
                    "prompt_tokens": 250,
                    "completion_tokens": 90,
                    "total_tokens": 340,
                },
                "stats": {
                    "tokens_per_second": 38.0,
                    "time_to_first_token": 0.19,
                    "stop_reason": "eosFound",
                },
            },
        )

    monkeypatch.setattr(httpx, "post", fake_post)

    client = app_ctx.test_client()
    res = client.post(
        "/agent/vscode/v1/chat/completions",
        json={"model": "qwen2.5-coder-14b-instruct", "messages": [{"role": "user", "content": "hi"}]},
    )
    assert res.status_code == 200

    # Verify event was recorded once under `vscode`
    overview = client.get("/api/stats/overview?range=1d").get_json()
    assert overview["total_tokens"] == 340
    assert overview["agents"][0]["agent_name"] == "vscode"

    # Simulate `lms log stream` firing 100ms later for the same completion -> must deduplicate!
    dedup = app_ctx.extensions["dedup"]
    assert dedup.consume_if_duplicate("qwen2.5-coder-14b-instruct", 90) is True
    # Second check returns False (already consumed)
    assert dedup.consume_if_duplicate("qwen2.5-coder-14b-instruct", 90) is False