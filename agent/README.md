# Agente de la nube (gratis)
Corre cada día en GitHub Actions (`.github/workflows/agent.yml`) y también a mano.
Por cada álbum (`Artista/Álbum/audio`): completa metadatos (`album.json`), descarga `Portada` y `Contraportada`
si faltan y deja en `_agente/pendientes.md` los enlaces que no pudo descargar. Nunca borra ni sobrescribe.
También escribe `_agente/informe.md` y `_agente/estado.json`.

Secrets del repo: `KOOFR_EMAIL`, `KOOFR_APP_PASSWORD`, `KOOFR_FOLDER` (opcional, por defecto `Música`), `DISCOGS_TOKEN` (opcional).
Varias nubes: secret `CLOUDS` con una lista JSON, p. ej.
`[{"name":"koofr","type":"webdav","url":"https://app.koofr.net/dav/Koofr","user":"...","password":"...","folder":"Música"}]`.
Para sumar otro tipo de nube: nueva clase en `clouds.py`.
