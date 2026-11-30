import os
import sys
from pathlib import Path


def get_default_db_path() -> Path:
    """Return dev DB path by default, or OS AppData path when TOKEN_COUNTER_ENV=prod."""
    env = os.getenv("TOKEN_COUNTER_ENV", "dev").lower()
    if env == "prod":
        if sys.platform == "win32":
            base = Path(os.getenv("LOCALAPPDATA", Path.home() / "AppData" / "Local"))
            data_dir = base / "LMTokenDashboard"
        elif sys.platform == "darwin":
            data_dir = Path.home() / "Library" / "Application Support" / "LMTokenDashboard"
        else:
            data_dir = Path.home() / ".local" / "share" / "LMTokenDashboard"
    else:
        # Development: token_counter/backend/data/telemetry.db
        data_dir = Path(__file__).resolve().parent.parent / "data"

    data_dir.mkdir(parents=True, exist_ok=True)
    return data_dir / "telemetry.db"


class Config:
    HOST: str = "127.0.0.1"  # Strictly loopback — never 0.0.0.0
    PORT: int = int(os.getenv("TOKEN_COUNTER_PORT", "8080"))
    LM_STUDIO_URL: str = os.getenv("LM_STUDIO_URL", "http://127.0.0.1:1234")
    DB_PATH: Path = Path(os.getenv("TOKEN_COUNTER_DB_PATH", str(get_default_db_path())))
    CORS_ORIGINS: list[str] = ["*"]  # Safe because server binds strictly to 127.0.0.1