from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from gatepass.config import resolve_launch_agent_label


class TestPortableWorkspaceConfig(unittest.TestCase):
    def test_launch_agent_label_precedence(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            cfg = Path(tmpdir) / "workspace.json"

            # 1. Generic default when neither env nor config exists
            self.assertEqual(
                resolve_launch_agent_label(env={}, config_path=cfg),
                "com.example.gatepass",
            )

            # 2. Local config overrides default
            cfg.write_text(
                json.dumps({"launch_agent_label": "com.custom.gatepass"}),
                encoding="utf-8",
            )
            self.assertEqual(
                resolve_launch_agent_label(env={}, config_path=cfg),
                "com.custom.gatepass",
            )

            # 3. Environment variable takes highest precedence
            self.assertEqual(
                resolve_launch_agent_label(
                    env={"GATEPASS_LAUNCH_AGENT_LABEL": "com.override.gatepass"},
                    config_path=cfg,
                ),
                "com.override.gatepass",
            )

    def test_invalid_workspace_config_falls_back_safely(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            cfg = Path(tmpdir) / "workspace.json"
            cfg.write_text("{not-json", encoding="utf-8")
            self.assertEqual(
                resolve_launch_agent_label(env={}, config_path=cfg),
                "com.example.gatepass",
            )


if __name__ == "__main__":
    unittest.main()
