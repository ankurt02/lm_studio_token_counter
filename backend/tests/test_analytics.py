from datetime import datetime, timedelta, timezone
import pytest

from app import create_app
from app.db.repository import TelemetryRepository


@pytest.fixture()
def client(tmp_path):
    db_file = tmp_path / "test_telemetry.db"
    app = create_app({"TESTING": True, "DB_PATH": str(db_file)})
    repo: TelemetryRepository = app.extensions["repo"]

    now = datetime.now(timezone.utc)
    sample_events = [
        # 2 hours ago (inside 1d, 7d, 30d, 1y, all)
        (
            "qwen2.5-coder-14b-instruct",
            1000,
            500,
            "vscode",
            35.0,
            210.0,
            (now - timedelta(hours=2)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        ),
        # 3 days ago (outside 1d; inside 7d, 30d, 1y, all)
        (
            "gemma-3-12b-it",
            400,
            300,
            "lm_studio",
            42.0,
            180.0,
            (now - timedelta(days=3)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        ),
        # 20 days ago (outside 1d, 7d; inside 30d, 1y, all)
        (
            "qwen2.5-coder-14b-instruct",
            800,
            400,
            "anime-recommender",
            33.5,
            240.0,
            (now - timedelta(days=20)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        ),
        # 120 days ago (outside 1d, 7d, 30d; inside 1y, all)
        (
            "llama-3.2-3b-instruct",
            200,
            100,
            "lm_studio",
            80.0,
            95.0,
            (now - timedelta(days=120)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        ),
    ]

    for model_id, inp, out, agent, tps, ttft, ts in sample_events:
        repo.insert_event(
            model_id=model_id,
            input_tokens=inp,
            output_tokens=out,
            agent_name=agent,
            tokens_per_second=tps,
            ttft_ms=ttft,
            timestamp=ts,
        )

    with app.test_client() as test_client:
        yield test_client


def test_health_endpoint(client):
    res = client.get("/api/health")
    assert res.status_code == 200
    body = res.get_json()
    assert body["status"] == "ok"
    assert body["host"] == "127.0.0.1"


def test_overview_time_ranges(client):
    r_1d = client.get("/api/stats/overview?range=1d").get_json()
    assert r_1d["total_tokens"] == 1500
    assert r_1d["request_count"] == 1

    r_7d = client.get("/api/stats/overview?range=7d").get_json()
    assert r_7d["total_tokens"] == 2200
    assert r_7d["request_count"] == 2

    r_30d = client.get("/api/stats/overview?range=30d").get_json()
    assert r_30d["total_tokens"] == 3400
    assert r_30d["most_used_model"]["model_id"] == "qwen2.5-coder-14b-instruct"
    assert r_30d["most_used_model"]["total_tokens"] == 2700

    r_1y = client.get("/api/stats/overview?range=1y").get_json()
    assert r_1y["total_tokens"] == 3700
    assert r_1y["request_count"] == 4


def test_by_agent_and_by_model(client):
    agents = client.get("/api/stats/by-agent?range=1y").get_json()["agents"]
    assert len(agents) == 3
    assert agents[0]["agent_name"] == "vscode"
    assert agents[0]["total_tokens"] == 1500

    models = client.get("/api/stats/by-model?range=1y").get_json()["models"]
    assert models[0]["model_id"] == "qwen2.5-coder-14b-instruct"
    assert models[0]["total_tokens"] == 2700
    assert models[0]["share_pct"] == 73.0


def test_timeseries_and_agent_filter(client):
    ts_data = client.get("/api/stats/timeseries?range=30d&agent=vscode").get_json()
    assert len(ts_data["series"]) == 1
    assert ts_data["series"][0]["total_tokens"] == 1500


def test_logs_and_wipe(client):
    logs = client.get("/api/stats/logs?range=all&limit=2&offset=0").get_json()
    assert logs["total"] == 4
    assert len(logs["items"]) == 2

    wipe = client.delete("/api/data/wipe").get_json()
    assert wipe["deleted_rows"] == 4

    after = client.get("/api/stats/overview?range=all").get_json()
    assert after["total_tokens"] == 0