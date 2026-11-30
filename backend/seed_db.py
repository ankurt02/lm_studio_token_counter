import random
from datetime import datetime, timedelta, timezone

from app.config import Config
from app.db.repository import TelemetryRepository

MODELS = [
    ("qwen2.5-coder-14b-instruct", 0.42, 34.0, 260.0),
    ("gemma-3-12b-it", 0.28, 41.5, 210.0),
    ("deepseek-r1-distill-qwen-7b", 0.18, 56.0, 170.0),
    ("llama-3.2-3b-instruct", 0.12, 82.0, 110.0),
]

AGENTS = [
    ("lm_studio", 0.50),
    ("vscode", 0.35),
    ("anime-recommender", 0.15),
]


def weighted_choice(items: list[tuple]) -> tuple:
    weights = [item[1] for item in items]
    return random.choices(items, weights=weights, k=1)[0]


def seed_database(wipe_first: bool = True) -> None:
    repo = TelemetryRepository(Config.DB_PATH)
    repo.init_db()

    if wipe_first:
        deleted = repo.wipe_all_events()
        print(f"Cleared {deleted} existing rows.")

    now = datetime.now(timezone.utc)
    inserted = 0

    # 1. 40 events in the last 24 hours (for rich 1D hourly chart testing)
    # 2. 120 events in days 1..30 (for 1W / 1M daily chart testing)
    # 3. 440 events in days 31..365 (for 1Y / All-Time monthly chart testing)
    windows = [
        (40, 0, 24 * 60),
        (120, 24 * 60, 30 * 24 * 60),
        (440, 30 * 24 * 60, 365 * 24 * 60),
    ]

    for count, min_mins_ago, max_mins_ago in windows:
        for _ in range(count):
            offset_mins = random.randint(min_mins_ago, max_mins_ago)
            ts = (now - timedelta(minutes=offset_mins)).strftime("%Y-%m-%dT%H:%M:%SZ")

            model_id, _, base_tps, base_ttft = weighted_choice(MODELS)
            agent_name, _ = weighted_choice(AGENTS)

            # VS Code prompts tend to have larger input context
            if agent_name == "vscode":
                input_tokens = random.randint(400, 3500)
                output_tokens = random.randint(120, 1100)
            else:
                input_tokens = random.randint(60, 1200)
                output_tokens = random.randint(80, 950)

            tps = round(max(5.0, random.gauss(base_tps, base_tps * 0.12)), 2)
            ttft = round(max(40.0, random.gauss(base_ttft, base_ttft * 0.15)), 1)
            stop_reason = "length" if random.random() < 0.05 else "eosFound"

            row_id = repo.insert_event(
                model_id=model_id,
                input_tokens=input_tokens,
                output_tokens=output_tokens,
                agent_name=agent_name,
                tokens_per_second=tps,
                ttft_ms=ttft,
                stop_reason=stop_reason,
                timestamp=ts,
            )
            if row_id:
                inserted += 1

    repo.set_setting("proxy_enabled", "true")
    repo.set_setting("history_import_consented", "false")
    repo.set_setting("lm_studio_port", "1234")

    print(f"Seeded {inserted} events into {Config.DB_PATH}")
    overview = repo.get_overview(range_key="1y")
    print(f"1Y Total Tokens: {overview['total_tokens']:,} across {overview['request_count']} requests")
    print(f"Most Used Model: {overview['most_used_model']}")


if __name__ == "__main__":
    seed_database()