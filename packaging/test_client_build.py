"""Run with python packaging/test_client_build.py (no editor, network or real credentials)."""
import json
from pathlib import Path
import tempfile
import unittest

from client_build import server_url, stage_project


class ClientBuildTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.cfg = Path(tmp.name) / "override.cfg"

    def test_valid_addresses(self):
        for value in ["http://192.168.1.2:8080", "https://example.org", "https://[2001:db8::1]:65535"]:
            with self.subTest(value=value):
                self.cfg.write_text(f'[online]\nserver_url="{value}/" ; 测试\n', encoding="utf-8-sig")
                self.assertEqual(server_url(self.cfg), value)

    def test_rejects_missing_or_ambiguous_address(self):
        with self.assertRaisesRegex(RuntimeError, "override.cfg"):
            server_url(self.cfg)
        for value in ["", "http://", "server:8080", "ftp://example.org", "http://user:p@server",
                      "http://999.0.0.1", "http://example.org:0", "http://example.org:65536",
                      "https://example.org/api", "https://example.org/?x=1", "http://a b", 123]:
            with self.subTest(value=value):
                self.cfg.write_text(f'[online]\nserver_url={json.dumps(value)}\n', encoding="utf-8")
                with self.assertRaisesRegex(RuntimeError, "server_url"):
                    server_url(self.cfg)
        for config in ["[other]\nserver_url=\"https://example.org\"", "[online]\nserver_url=invalid",
                       "[online]\nserver_url=\"https://foo\"\nserver_url=\"https://bar\""]:
            self.cfg.write_text(config, encoding="utf-8")
            with self.assertRaisesRegex(RuntimeError, "server_url"):
                server_url(self.cfg)

    def test_only_address_is_embedded(self):
        self.cfg.write_text('[online]\nserver_url="https://example.org:443/"\n[private]\nother="secret"',
                            encoding="utf-8")
        project = self.cfg.parent / "game"
        stage_project(project, server_url(self.cfg), [])
        settings = (project / "project.godot").read_text(encoding="utf-8")
        self.assertIn('[online]\nserver_url="https://example.org:443"', settings)
        self.assertNotIn("secret", settings)
        self.assertFalse((project / "override.cfg").exists())


if __name__ == "__main__":
    unittest.main()
