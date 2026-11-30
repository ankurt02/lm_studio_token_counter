import shutil
import httpx
from flask import Blueprint, current_app, jsonify, request

from app.db.repository import VALID_RANGES, TelemetryRepository
# Add this import near the top of backend/app/routes/analytics.py:
from app.services.collector import get_active_models

analytics_bp = Blueprint("analytics", __name__, url_prefix="/api")
# Add this endpoint inside backend/app/routes/analytics.py:
@analytics_bp.get("/lm/active")
def active_models():
    lm_url = current_app.config["LM_STUDIO_URL"]
    models = get_active_models(lm_url)
    return jsonify({"models": models, "count": len(models)})



def get_repo() -> TelemetryRepository:
    return current_app.extensions["repo"]


def parse_range() -> str:
    raw = request.args.get("range", "7d").lower().strip()
    return raw if raw in VALID_RANGES else "7d"


@analytics_bp.get("/health")
def health_check():
    lms_path = shutil.which("lms")
    lm_url = current_app.config["LM_STUDIO_URL"]
    lm_reachable = False

    try:
        resp = httpx.get(f"{lm_url}/v1/models", timeout=1.5)
        lm_reachable = resp.status_code == 200
    except Exception:
        lm_reachable = False

    return jsonify(
        {
            "status": "ok",
            "host": current_app.config["HOST"],
            "port": current_app.config["PORT"],
            "lms_cli_available": lms_path is not None,
            "lms_cli_path": lms_path,
            "lm_studio_reachable": lm_reachable,
            "lm_studio_url": lm_url,
            "db_path": str(current_app.config["DB_PATH"]),
        }
    )


@analytics_bp.get("/stats/overview")
def stats_overview():
    repo = get_repo()
    range_key = parse_range()
    agent = request.args.get("agent")
    model = request.args.get("model")

    data = repo.get_overview(range_key=range_key, agent=agent, model=model)
    return jsonify(data)


@analytics_bp.get("/stats/timeseries")
def stats_timeseries():
    repo = get_repo()
    range_key = parse_range()
    agent = request.args.get("agent")
    model = request.args.get("model")

    series = repo.get_timeseries(range_key=range_key, agent=agent, model=model)
    return jsonify({"range": range_key, "series": series})


@analytics_bp.get("/stats/by-agent")
def stats_by_agent():
    repo = get_repo()
    range_key = parse_range()
    model = request.args.get("model")

    agents = repo.get_by_agent(range_key=range_key, model=model)
    return jsonify({"range": range_key, "agents": agents})


@analytics_bp.get("/stats/by-model")
def stats_by_model():
    repo = get_repo()
    range_key = parse_range()
    agent = request.args.get("agent")

    models = repo.get_by_model(range_key=range_key, agent=agent)
    return jsonify({"range": range_key, "models": models})


@analytics_bp.get("/stats/logs")
def stats_logs():
    repo = get_repo()
    range_key = parse_range()
    agent = request.args.get("agent")
    model = request.args.get("model")
    limit = request.args.get("limit", default=50, type=int)
    offset = request.args.get("offset", default=0, type=int)

    payload = repo.get_logs(
        range_key=range_key,
        agent=agent,
        model=model,
        limit=limit,
        offset=offset,
    )
    return jsonify(payload)


@analytics_bp.get("/settings")
def get_settings():
    repo = get_repo()
    return jsonify({"settings": repo.get_all_settings()})


@analytics_bp.post("/settings")
def update_settings():
    repo = get_repo()
    body = request.get_json(silent=True) or {}
    if not isinstance(body, dict) or not body:
        return jsonify({"error": "Expected a non-empty JSON object of key/value pairs"}), 400

    for key, value in body.items():
        repo.set_setting(str(key), str(value))

    return jsonify({"status": "updated", "settings": repo.get_all_settings()})


@analytics_bp.delete("/data/wipe")
def wipe_data():
    repo = get_repo()
    deleted_rows = repo.wipe_all_events()
    return jsonify({"status": "wiped", "deleted_rows": deleted_rows})