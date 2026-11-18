"""Decide si hay que correr el agente: siempre en la corrida diaria o manual; en las demás
(cada 2 h) solo si la app pidió una ejecución en _agente/orden.json."""
import json
import os

import clouds
from agent import load_configs

DAILY = "17 6 * * *"


def out(**kw):
    with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as f:
        for k, v in kw.items():
            f.write(f"{k}={v}\n")
    print(kw)


def main():
    event = os.environ.get("EVENT_NAME", "")
    sched = os.environ.get("EVENT_SCHEDULE", "")
    if event != "schedule" or sched == DAILY:
        return out(run="true", dry=os.environ.get("INPUT_DRY", "false"), orden="false")
    cfg = load_configs()[0]
    cloud = clouds.make(cfg)
    root = "/" + cfg.get("folder", "").strip("/") if cfg.get("folder") else ""
    path = f"{root}/_agente/orden.json"
    try:
        o = json.loads(cloud.get(path)) if cloud.exists(path) else {}
    except Exception:
        o = {}
    if o.get("pendiente"):
        return out(run="true", dry="true" if o.get("dry") else "false", orden="true")
    out(run="false", dry="false", orden="false")


if __name__ == "__main__":
    main()
