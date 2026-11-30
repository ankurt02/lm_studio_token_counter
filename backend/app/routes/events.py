import queue
from flask import Blueprint, Response, current_app, stream_with_context

from app.services.broadcaster import EventBroadcaster

events_bp = Blueprint("events", __name__, url_prefix="/api")


@events_bp.get("/events")
def sse_stream():
    broadcaster: EventBroadcaster = current_app.extensions["broadcaster"]
    sub_queue = broadcaster.subscribe()

    @stream_with_context
    def generate():
        try:
            yield 'event: connected\ndata: {"status":"listening"}\n\n'
            while True:
                try:
                    msg = sub_queue.get(timeout=15.0)
                    yield msg
                except queue.Empty:
                    # Keep-alive comment so proxies/sockets stay open
                    yield ": keep-alive\n\n"
        finally:
            broadcaster.unsubscribe(sub_queue)

    return Response(
        generate(),
        mimetype="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
        },
    )
    