"""Offline HTTP and public-key allowlist tests; all credentials are synthetic."""

import base64
import io
import json
import tempfile
import unittest
from http.client import HTTPResponse
from pathlib import Path

from serve import ConfigError, DashboardHandler, read_local_config


def jwt(role):
    payload = base64.urlsafe_b64encode(json.dumps({"role": role}).encode())
    return "header." + payload.decode().rstrip("=") + ".signature"


class LocalConfigTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parent)
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "telemetry.cfg"

    def write(self, key, url="https://example.supabase.co/"):
        self.path.write_text(f'[supabase]\nurl="{url}"\nanon_key="{key}"\n'
                             '[telemetry]\nenabled=true\n', encoding="utf-8")

    def test_missing_file(self):
        with self.assertRaisesRegex(ConfigError, "não encontrado"):
            read_local_config(self.path)

    def test_publishable_returns_only_public_connection(self):
        self.write("sb_publishable_test-only")
        self.assertEqual(read_local_config(self.path), {
            "url": "https://example.supabase.co", "key": "sb_publishable_test-only"})

    def test_legacy_anon(self):
        key = jwt("anon")
        self.write(key)
        self.assertEqual(read_local_config(self.path)["key"], key)

    def test_privileged_and_malformed_keys_never_escape(self):
        for key in ("sb_secret_private-test", jwt("service_role"), jwt("authenticated"),
                    "sb_publishable_", "", "not-a-key", "a.!!!.b"):
            with self.subTest(key_type=key.split("_")[0]):
                self.write(key)
                with self.assertRaises(ConfigError) as caught:
                    read_local_config(self.path)
                if key:
                    self.assertNotIn(key, str(caught.exception))

    def test_invalid_config(self):
        for text in ("not an ini", "[supabase]\nurl=https://example.supabase.co",
                     "[supabase]\nurl=x\nurl=y\nanon_key=sb_publishable_test"):
            with self.subTest(config_type=text.splitlines()[0]):
                self.path.write_text(text, encoding="utf-8")
                with self.assertRaises(ConfigError):
                    read_local_config(self.path)

    def test_invalid_url(self):
        for url in ("", "invalid", "file:///tmp", "https://user:pass@example.com",
                    "https://example.com/path", "https://example.com?key=x",
                    "https://example.com:bad", "https://[invalid"):
            with self.subTest(url=url):
                self.write("sb_publishable_test", url)
                with self.assertRaises(ConfigError):
                    read_local_config(self.path)


class MemoryConnection:
    """Carry raw HTTP bytes through the real handler without opening a socket."""

    def __init__(self, request):
        self.request = request
        self.response = io.BytesIO()

    def makefile(self, *args, **kwargs):
        return io.BytesIO(self.request)

    def sendall(self, data):
        self.response.write(data)


class QuietDashboardHandler(DashboardHandler):
    def log_message(self, *args):
        pass


class DashboardHTTPTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parent)
        self.addCleanup(self.directory.cleanup)
        self.project = Path(self.directory.name)
        self.dashboard = self.project / "tools" / "dashboard"
        self.dashboard.mkdir(parents=True)
        self.assets = {"/": "<h1>Current dashboard</h1>",
                       "/app.js": "window.currentDashboard = true;",
                       "/style.css": "body { color: teal; }"}
        for route, body in self.assets.items():
            name = "index.html" if route == "/" else route.lstrip("/")
            (self.dashboard / name).write_text(body, encoding="utf-8")

    def request(self, route, headers=None, method="GET"):
        lines = [f"{method} {route} HTTP/1.1", "Host: localhost", "Connection: close"]
        lines.extend(f"{name}: {value}" for name, value in (headers or {}).items())
        connection = MemoryConnection(("\r\n".join(lines) + "\r\n\r\n").encode())
        QuietDashboardHandler(connection, ("127.0.0.1", 12345), None,
                              directory=self.dashboard)
        response = HTTPResponse(MemoryConnection(connection.response.getvalue()),
                                method=method)
        response.begin()
        return response, response.read()

    def write_config(self, key):
        (self.project / "telemetry.cfg").write_text(
            '[supabase]\nurl="https://example.supabase.co"\n'
            f'anon_key="{key}"\n', encoding="utf-8")

    def test_static_assets_disable_storage(self):
        for route, expected in self.assets.items():
            with self.subTest(route=route):
                response, body = self.request(route)
                self.assertEqual(response.status, 200)
                self.assertEqual(body.decode(), expected)
                self.assertEqual(response.getheader("Cache-Control"), "no-store")

    def test_conditional_requests_return_current_assets(self):
        for route, expected in self.assets.items():
            first, _ = self.request(route)
            modified = first.getheader("Last-Modified")
            self.assertIsNotNone(modified)
            for headers in ({"If-Modified-Since": modified},
                            {"If-None-Match": '"old-dashboard"'},
                            {"If-Modified-Since": modified,
                             "If-None-Match": '"old-dashboard"'}):
                with self.subTest(route=route, headers=headers):
                    response, body = self.request(route, headers)
                    self.assertEqual(response.status, 200)
                    self.assertEqual(body.decode(), expected)
                    self.assertEqual(response.getheader("Cache-Control"), "no-store")

    def test_head_also_ignores_cached_timestamp(self):
        first, _ = self.request("/app.js")
        response, body = self.request("/app.js", {
            "If-Modified-Since": first.getheader("Last-Modified")}, method="HEAD")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Cache-Control"), "no-store")
        self.assertEqual(body, b"")

    def test_public_config_is_fresh_and_has_one_cache_header(self):
        self.write_config("sb_publishable_test-only")
        response, body = self.request("/local-config.json")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.getheader("Cache-Control"), "no-store")
        self.assertEqual(json.loads(body), {
            "url": "https://example.supabase.co", "key": "sb_publishable_test-only"})

    def test_privileged_config_is_rejected_without_leaking_key(self):
        key = "sb_secret_private-test"
        self.write_config(key)
        response, body = self.request("/local-config.json")
        self.assertEqual(response.status, 400)
        self.assertEqual(response.getheader("Cache-Control"), "no-store")
        self.assertNotIn(key, body.decode())
        self.assertIn("error", json.loads(body))

    def test_missing_assets_are_not_cached(self):
        response, _ = self.request("/missing.js")
        self.assertEqual(response.status, 404)
        self.assertEqual(response.getheader("Cache-Control"), "no-store")


if __name__ == "__main__":
    unittest.main()
