import os
import sys
from pathlib import Path


def get_default_db_path() -> Path:
    """Choose the database location based on how the backend is running."""

    # Packaged application (PyInstaller .exe)
    if getattr(sys, "frozen", False):
        if sys.platform == "win32":
            base = Path(
                os.getenv(
                    "LOCALAPPDATA",
                    Path.home() / "AppData" / "Local"
                )
            )
            data_dir = base / "TokenCounter"

        elif sys.platform == "darwin":
            data_dir = (
                Path.home()
                / "Library"
                / "Application Support"
                / "TokenCounter"
            )

        else:
            data_dir = (
                Path.home()
                / ".local"
                / "share"
                / "TokenCounter"
            )

    # Running Python source code (development)
    else:
        project_root = Path(__file__).resolve().parents[2]
        data_dir = project_root / "test-data"

    data_dir.mkdir(parents=True, exist_ok=True)

    return data_dir / "telemetry.db"


class Config:
    HOST = "127.0.0.1"
    PORT = int(os.getenv("TOKEN_COUNTER_PORT", "8080"))
    LM_STUDIO_URL = os.getenv(
        "LM_STUDIO_URL",
        "http://127.0.0.1:1234"
    )
    DB_PATH = get_default_db_path()
    CORS_ORIGINS = ["*"]