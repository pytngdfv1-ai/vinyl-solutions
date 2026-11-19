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
    import unicodedata
    s = re.sub(r"[\(\[].*?[\)\]]", " ", (s or "").lower())
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode()
    s = s.replace("&", " and ")
    s = re.sub(r"[^\w ]", " ", s)
    s = re.sub(r"^(the|los|las|el|la|a) ", "", re.sub(r"\s+", " ", s).strip())
    s = re.sub(r"\b(y)\b", "and", s)
    return s.strip()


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


NOISE = re.compile(r"\b(bonus tracks?|deluxe|remaster(ed)?( \d{4})?|edition|edicion|expanded|live|en vivo|special|anniversary|\d+th)\b", re.I)


def album_variants(album):
    """Variantes del nombre del álbum para reintentar la búsqueda."""
    out = [album]
    a = re.sub(r"[\(\[].*?[\)\]]", " ", album)
    for v in (a, NOISE.sub(" ", a), re.split(r"\s[-–:]\s", a)[0], re.sub(r"^\d+\s*[-.]\s*", "", a)):
        v = re.sub(r"\s+", " ", v).strip(" -–,.")
        if len(v) >= 2 and v not in out:
            out.append(v)
    return out


def musicbrainz(artist, album, alt_artists=()):
    """Datos del lanzamiento: mbid, año, sello, géneros, pistas. Prueba variantes y búsquedas más flexibles."""
    artists = [a for a in dict.fromkeys([artist, *alt_artists]) if a]
    for alb in album_variants(album)[:4]:
        for art in artists[:3]:
            for q in (f'release:"{alb}" AND artist:"{art}"', f'releasegroup:"{alb}" AND artist:"{art}"', f"release:{alb} AND artist:{art}"):
                r = _mb_try(q, alb, art)
                if r:
                    return r
        r = _mb_try(f'release:"{alb}"', alb, artists[0] if artists else "", limit=15)
        if r:
            return r
    return None


def _mb_try(q, album, artist, limit=5):
    d = _json("https://musicbrainz.org/ws/2/release", {"query": q, "fmt": "json", "limit": limit}, mb=True)
    for r in (d or {}).get("releases", []):
        credit = " ".join(c.get("name", "") for c in r.get("artist-credit", []))
        if similar(r.get("title"), album) and (similar(credit, artist) or not artist):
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
            detalle = []
            for m in full.get("media", []):
                for t in m.get("tracks", []):
                    tracks.append(t.get("title"))
                    detalle.append({"n": len(detalle) + 1, "titulo": t.get("title"), "duracion_ms": t.get("length") or (t.get("recording") or {}).get("length")})
            return {
                "fecha": full.get("date"),
                "pais": full.get("country"),
                "estado": full.get("status"),
                "codigo_barras": full.get("barcode") or None,
                "formato": ", ".join(sorted({m.get("format") for m in full.get("media", []) if m.get("format")})) or None,
                "temas_mb": detalle,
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


def caa_all(mbid, rgid=None):
    """Imágenes de Cover Art Archive por tipo: {'medium': url, 'spine': url, 'poster': url, ...}."""
    out = {}
    for kind, ident in (("release", mbid), ("release-group", rgid)):
        if not ident:
            continue
        d = _json(f"https://coverartarchive.org/{kind}/{ident}")
        for im in (d or {}).get("images", []):
            for t in im.get("types", []):
                out.setdefault(t.lower(), (im.get("thumbnails") or {}).get("1200") or im.get("image"))
        if out:
            break
    return out


def itunes(artist, album):
    d = _json("https://itunes.apple.com/search", {"term": f"{artist} {album}", "entity": "album", "limit": 5})
    for r in (d or {}).get("results", []):
        if similar(r.get("artistName"), artist) and similar(r.get("collectionName"), album):
            u = r.get("artworkUrl100", "")
            return re.sub(r"\d+x\d+bb", "1200x1200bb", u)
    return None


def itunes_meta(artist, album):
    """Respaldo de metadatos (año y género) desde iTunes."""
    for alb in album_variants(album)[:3]:
        d = _json("https://itunes.apple.com/search", {"term": f"{artist} {alb}", "entity": "album", "limit": 5})
        for r in (d or {}).get("results", []):
            if similar(r.get("artistName"), artist) and similar(r.get("collectionName"), alb):
                return {"titulo": r.get("collectionName"), "artista": r.get("artistName"),
                        "año": year_of(r.get("releaseDate")), "sello": None,
                        "generos": [r["primaryGenreName"]] if r.get("primaryGenreName") else [],
                        "pistas": [], "nota": f"{r.get('trackCount', 0)} temas"}
    return None


def deezer_meta(artist, album):
    d = _json("https://api.deezer.com/search/album", {"q": f'artist:"{artist}" album:"{album}"'})
    for r in (d or {}).get("data", []):
        if similar((r.get("artist") or {}).get("name"), artist) and similar(r.get("title"), album):
            full = _json(f"https://api.deezer.com/album/{r['id']}") or {}
            return {"titulo": r.get("title"), "artista": r["artist"]["name"], "año": year_of(full.get("release_date")),
                    "sello": full.get("label"), "generos": [g["name"] for g in (full.get("genres") or {}).get("data", [])],
                    "pistas": [t["title"] for t in (full.get("tracks") or {}).get("data", [])]}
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
