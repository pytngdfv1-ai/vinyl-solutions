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
    """Corre siempre (diario o manual). Si la app pidió una ejecución (orden.json), se honra su
    opción 'solo probar' y se marca como hecha al terminar."""
    event = os.environ.get("EVENT_NAME", "")
    dry = os.environ.get("INPUT_DRY", "false") if event == "workflow_dispatch" else "false"
    orden = "false"
    try:
        cfg = load_configs()[0]
        cloud = clouds.make(cfg)
        root = "/" + cfg.get("folder", "").strip("/") if cfg.get("folder") else ""
        path = f"{root}/_agente/orden.json"
        o = json.loads(cloud.get(path)) if cloud.exists(path) else {}
        if o.get("pendiente"):
            orden = "true"
            if event == "schedule" and o.get("dry"):
                dry = "true"
    except (Exception, SystemExit) as e:
        print("No se pudo leer orden.json:", e)
    out(run="true", dry=dry, orden=orden)


if __name__ == "__main__":
    main()
