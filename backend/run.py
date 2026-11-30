from waitress import serve
from app import create_app

app = create_app()

if __name__ == "__main__":
    host = app.config["HOST"]
    port = app.config["PORT"]
    print(f"Token-Counter Backend running on http://{host}:{port} (loopback only)")
    serve(app, host=host, port=port, threads=8)