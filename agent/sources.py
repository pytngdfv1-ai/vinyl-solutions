"""Fuentes gratuitas: MusicBrainz, Cover Art Archive, iTunes, Deezer, Discogs."""
import difflib
import os
import re
import time

import requests

UA = "MiBibliotecaAgente/1.0 (https://github.com/pytngdfv1-ai/vinyl-solutions)"
S = requests.Session()
S.headers["User-Agent"] = UA
_last_mb = [0.0]


def norm(s):
    s = re.sub(r"[\(\[].*?[\)\]]", " ", (s or "").lower())
    s = re.sub(r"[^\w ]", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def similar(a, b):
    a, b = norm(a), norm(b)
    if not a or not b:
        return False
    return a == b or a in b or b in a or difflib.SequenceMatcher(None, a, b).ratio() >= 0.82


def _json(url, params=None, headers=None, mb=False):
    if mb:
        wait = 1.1 - (time.time() - _last_mb[0])
        if wait > 0:
            time.sleep(wait)
    try:
        r = S.get(url, params=params, headers=headers, timeout=20)
        if mb:
            _last_mb[0] = time.time()
        return r.json() if r.status_code == 200 else None
    except Exception:
        return None


def year_of(s):
    m = re.search(r"(19|20)\d{2}", s or "")
    return int(m.group(0)) if m else 0


def musicbrainz(artist, album):
    """Datos del lanzamiento: mbid, año, sello, géneros, pistas."""
    q = f'release:"{album}" AND artist:"{artist}"'
    d = _json("https://musicbrainz.org/ws/2/release", {"query": q, "fmt": "json", "limit": 5}, mb=True)
    for r in (d or {}).get("releases", []):
        credit = " ".join(c.get("name", "") for c in r.get("artist-credit", []))
        if similar(r.get("title"), album) and similar(credit, artist):
            full = _json(
                f"https://musicbrainz.org/ws/2/release/{r['id']}",
                {"inc": "labels+recordings+genres+release-groups", "fmt": "json"},
                mb=True,
            ) or r
            labels = [l["label"]["name"] for l in full.get("label-info", []) if l.get("label")]
            genres = [g["name"] for g in full.get("genres", [])]
            rg = full.get("release-group") or {}
            if not genres:
                genres = [g["name"] for g in rg.get("genres", [])]
            tracks = []
            for m in full.get("media", []):
                for t in m.get("tracks", []):
                    tracks.append(t.get("title"))
            return {
                "mbid": r["id"],
                "rgid": rg.get("id"),
                "titulo": full.get("title"),
                "artista": credit,
                "año": year_of(full.get("date")),
                "sello": labels[0] if labels else None,
                "generos": genres,
                "pistas": tracks,
            }
    return None


def caa(mbid, rgid=None):
    """Portada y contraportada desde Cover Art Archive: {'front': url, 'back': url}."""
    out = {}
    for kind, ident in (("release", mbid), ("release-group", rgid)):
        if not ident:
            continue
        d = _json(f"https://coverartarchive.org/{kind}/{ident}")
        for im in (d or {}).get("images", []):
            types = [t.lower() for t in im.get("types", [])]
            url = (im.get("thumbnails") or {}).get("1200") or im.get("image")
            if "front" in types and "front" not in out:
                out["front"] = im.get("image") or url
            if "back" in types and "back" not in out:
                out["back"] = im.get("image") or url
        if "front" in out:
            break
    return out


def itunes(artist, album):
    d = _json("https://itunes.apple.com/search", {"term": f"{artist} {album}", "entity": "album", "limit": 5})
    for r in (d or {}).get("results", []):
        if similar(r.get("artistName"), artist) and similar(r.get("collectionName"), album):
            u = r.get("artworkUrl100", "")
            return re.sub(r"\d+x\d+bb", "1200x1200bb", u)
    return None


def deezer(artist, album):
    d = _json("https://api.deezer.com/search/album", {"q": f'artist:"{artist}" album:"{album}"'})
    for r in (d or {}).get("data", []):
        if similar((r.get("artist") or {}).get("name"), artist) and similar(r.get("title"), album):
            return r.get("cover_xl") or r.get("cover_big")
    return None


def discogs(artist, album):
    """Con DISCOGS_TOKEN: {'page': url, 'front': url, 'extra': [urls]}."""
    tok = os.environ.get("DISCOGS_TOKEN", "")
    if not tok:
        return None
    h = {"Authorization": f"Discogs token={tok}"}
    d = _json("https://api.discogs.com/database/search",
              {"artist": artist, "release_title": album, "type": "release", "per_page": 3}, headers=h)
    for r in (d or {}).get("results", []):
        title = r.get("title", "")
        if " - " in title:
            a, t = title.split(" - ", 1)
            if not (similar(a, artist) and similar(t, album)):
                continue
        rel = _json(f"https://api.discogs.com/releases/{r['id']}", headers=h)
        imgs = (rel or {}).get("images", [])
        prim = [i["uri"] for i in imgs if i.get("type") == "primary" and i.get("uri")]
        sec = [i["uri"] for i in imgs if i.get("type") == "secondary" and i.get("uri")]
        return {
            "page": (rel or {}).get("uri") or f"https://www.discogs.com/release/{r['id']}",
            "front": prim[0] if prim else None,
            "extra": sec[:4],
        }
    return None


def download(url):
    """Descarga una imagen; None si falla o no parece imagen."""
    try:
        r = S.get(url, timeout=40)
        if r.status_code == 200 and len(r.content) > 4000 and r.headers.get("content-type", "").startswith("image"):
            return r.content, r.headers["content-type"]
    except Exception:
        pass
    return None


def ext_of(ctype):
    return "png" if "png" in ctype else "jpg"
