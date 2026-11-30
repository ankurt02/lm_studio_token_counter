from pathlib import Path
from flask import Flask
from flask_cors import CORS

from app.config import Config
from app.db.repository import TelemetryRepository
from app.routes.analytics import analytics_bp
from app.routes.events import events_bp
from app.routes.proxy import proxy_bp
from app.services.broadcaster import EventBroadcaster
from app.services.collector import LmsLogCollector
from app.services.dedup import ProxyDeduplicator


def create_app(test_config: dict | None = None) -> Flask:
    app = Flask(__name__)
    app.config.from_object(Config)

    if test_config:
        app.config.update(test_config)

    CORS(app, resources={r"/*": {"origins": app.config["CORS_ORIGINS"]}})

    db_path = Path(app.config["DB_PATH"])
    repo = TelemetryRepository(db_path)
    repo.init_db()

    dedup = ProxyDeduplicator(ttl_seconds=4.0)
    broadcaster = EventBroadcaster()

    app.extensions["repo"] = repo
    app.extensions["dedup"] = dedup
    app.extensions["broadcaster"] = broadcaster

    app.register_blueprint(analytics_bp)
    app.register_blueprint(proxy_bp)
    app.register_blueprint(events_bp)

    if not app.config.get("TESTING"):
        collector = LmsLogCollector(repo=repo, dedup=dedup, broadcaster=broadcaster)
        collector.start()
        app.extensions["collector"] = collector

    return app