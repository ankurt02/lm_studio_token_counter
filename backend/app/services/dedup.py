import threading
import time


class ProxyDeduplicator:
    """Thread-safe short-TTL fingerprint cache to prevent double-counting proxied calls."""

    def __init__(self, ttl_seconds: float = 4.0):
        self.ttl_seconds = ttl_seconds
        self._lock = threading.Lock()
        # list of (expires_at_monotonic, model_id_lower, output_tokens)
        self._entries: list[tuple[float, str, int]] = []

    def _prune(self, now: float) -> None:
        self._entries = [item for item in self._entries if item[0] > now]

    def register_proxied_event(self, model_id: str, output_tokens: int) -> None:
        now = time.monotonic()
        norm_model = (model_id or "").strip().lower()
        with self._lock:
            self._prune(now)
            self._entries.append((now + self.ttl_seconds, norm_model, int(output_tokens)))

    def consume_if_duplicate(self, model_id: str, output_tokens: int) -> bool:
        """Return True (and remove entry) if a matching proxied event was just recorded."""
        now = time.monotonic()
        norm_model = (model_id or "").strip().lower()
        target_tokens = int(output_tokens)

        with self._lock:
            self._prune(now)
            for idx, (_, entry_model, entry_tokens) in enumerate(self._entries):
                # Allow +/- 1 token tolerance for minor tokenizer framing differences
                if abs(entry_tokens - target_tokens) <= 1 and (
                    entry_model == norm_model
                    or entry_model in norm_model
                    or norm_model in entry_model
                ):
                    self._entries.pop(idx)
                    return True
        return False