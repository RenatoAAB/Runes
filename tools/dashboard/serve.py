"""Serve the local dashboard and its public telemetry connection settings."""

import argparse
import base64
import configparser
import json
import re
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


class ConfigError(ValueError):
    """A configuration error safe to show in the browser."""


def read_local_config(path):
    """Read only a Supabase URL and public key; never return privileged keys."""
    parser = configparser.ConfigParser(interpolation=None)
    try:
        with Path(path).open(encoding="utf-8-sig") as source:
            parser.read_file(source)
        url = parser.get("supabase", "url").strip().strip('"').rstrip("/")
        key = parser.get("supabase", "anon_key").strip().strip('"')
    except FileNotFoundError:
        raise ConfigError("telemetry.cfg não encontrado na raiz do projeto.") from None
    except (OSError, UnicodeError, configparser.Error):
        raise ConfigError("telemetry.cfg inválido: confira a seção [supabase].") from None

    try:
        parts = urlsplit(url)
        valid_url = (parts.scheme in ("http", "https") and parts.hostname
                     and not parts.username and not parts.password
                     and not parts.query and not parts.fragment and not parts.path)
        _ = parts.port
    except ValueError:
        valid_url = False
    if not valid_url:
        raise ConfigError("Configure uma URL Supabase válida em telemetry.cfg.")

    public = bool(re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key))
    if not public and key.count(".") == 2:
        try:
            header, payload, signature = key.split(".")
            decoded = base64.b64decode(payload + "=" * (-len(payload) % 4),
                                       altchars=b"-_", validate=True)
            claims = json.loads(decoded)
            public = bool(header and signature and isinstance(claims, dict)
                          and claims.get("role") == "anon")
        except (ValueError, UnicodeError):
            pass
    if not public:
        raise ConfigError("Use uma chave anon ou publishable em telemetry.cfg; "
                          "chaves secret/service_role não são permitidas no painel.")
    return {"url": url, "key": key}


class DashboardHandler(SimpleHTTPRequestHandler):
    def __init__(self, *args, directory, **kwargs):
        self.dashboard_root = Path(directory).resolve()
        super().__init__(*args, directory=str(self.dashboard_root), **kwargs)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def send_head(self):
        # Existing browser caches must receive updated HTML and scripts together.
        for header in ("If-Modified-Since", "If-None-Match"):
            if header in self.headers:
                del self.headers[header]
        return super().send_head()

    def do_GET(self):
        if urlsplit(self.path).path != "/local-config.json":
            return super().do_GET()
        cfg = self.dashboard_root.parent.parent / "telemetry.cfg"
        try:
            body, status = read_local_config(cfg), 200
        except ConfigError as error:
            body, status = {"error": str(error)}, 400 if cfg.exists() else 404
        encoded = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        self.wfile.write(encoded)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8000)
    args = parser.parse_args()
    handler = partial(DashboardHandler, directory=Path(__file__).resolve().parent)
    with ThreadingHTTPServer(("127.0.0.1", args.port), handler) as server:
        print(f"Painel disponível em http://localhost:{args.port}/", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
