import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
ANSI = re.compile(r"\x1b\[[0-9;]*m")


class AgyStatuslineTests(unittest.TestCase):
    def run_statusline(self, records, quota=None, args=None, model=None):
        with tempfile.TemporaryDirectory(prefix="agy statusline ") as directory:
            directory = Path(directory)
            transcript = directory / "transcript.jsonl"
            transcript.write_text("".join(json.dumps(record) + "\n" for record in records))
            payload = {
                "workspace": {"current_dir": str(directory)},
                "model": model or {"display_name": "Gemini 4 Neon (Medium)", "id": "gemini-4-neon"},
                "conversation_id": "agy-test",
                "transcript_path": str(transcript),
                "context_window": {"used_percentage": 42},
            }
            if quota is not None:
                payload["quota"] = quota
            return subprocess.run(
                ["/bin/bash", str(ROOT / "agy-statusline.sh"), *(args or [])],
                input=json.dumps(payload).encode(), cwd=directory,
                env={**os.environ, "LC_ALL": "C", "COLORTERM": ""},
                capture_output=True, check=True,
            ).stdout.decode()

    def test_quota_percentages_keep_two_decimals(self):
        output = self.run_statusline(
            [{"source": "MODEL", "model": "Gemini 4 Neon (Medium)"}],
            quota={
                "gemini-5h": {"remaining_fraction": 0.0212, "reset_in_seconds": 3600},
                "gemini-weekly": {"remaining_fraction": 0.5, "reset_in_seconds": 172800},
            },
        )
        self.assertIn("5h:", output)
        self.assertIn("2.12%", output)
        self.assertIn("W:", output)
        self.assertIn("50.00%", output)

    def test_unrecognized_tools_and_time_are_hidden(self):
        output = self.run_statusline([
            {"source": "MODEL", "model": "Gemini 4 Neon (Medium)"},
            {"source": "MODEL", "model": "Gemini 4 Neon (Medium)"},
        ])
        self.assertNotIn("Tools:", output)
        self.assertNotIn("0s", output)
        self.assertNotIn("\033[0;34m", output)

    def test_recognized_tools_and_time_are_shown(self):
        output = self.run_statusline([
            {"source": "MODEL", "model": "Gemini 4 Neon (Medium)",
             "created_at": "2026-12-01T10:00:00Z", "tool_calls": [{"name": "read_file"}]},
            {"source": "MODEL", "model": "Gemini 4 Neon (Medium)",
             "created_at": "2026-12-01T10:03:25Z", "tool_calls": [{"name": "run_command"}]},
        ])
        self.assertIn("Tools:", output)
        self.assertIn("2", output)
        self.assertIn("3m25s", output)

    def test_orchestrator_shows_full_planner_and_executor_names(self):
        output = self.run_statusline([
            {"source": "MODEL", "model": "gemini-4-neon-medium",
             "created_at": "2026-12-01T10:00:00Z", "tool_calls": [{"name": "read_file"}]},
            {"source": "MODEL", "model": "gemini-4-neon-medium",
             "created_at": "2026-12-01T10:00:10Z", "tool_calls": [{"name": "exit_plan_mode"}]},
            {"source": "MODEL", "model": "gemini-4-hydrogen-high",
             "created_at": "2026-12-01T10:00:20Z", "tool_calls": [{"name": "edit_file"}]},
        ], model={"display_name": "Orchestrator (Neon)", "id": "gemini-pro-orchestrator"})
        self.assertIn("Orchestrator · Planner Gemini 4 Neon (Medium)", output)
        self.assertIn("⚡Executor Gemini 4 Hydrogen (High)", output)
        self.assertNotIn("Orch·", output)
        model_line = next(
            line for line in ANSI.sub("", output).splitlines() if "Orchestrator ·" in line
        )
        self.assertIn("context", model_line)
        self.assertIn("In:", model_line)
        self.assertIn("Out:", model_line)

    def test_orchestrator_without_transcript_model_uses_full_display_name(self):
        output = self.run_statusline(
            [], model={"display_name": "Orchestrator (Neon)", "id": "gemini-pro-orchestrator"},
        )
        self.assertIn("Orchestrator (Neon)", output)
        self.assertNotIn("Orch·", output)

    def test_orchestrator_switches_back_to_planner(self):
        output = self.run_statusline([
            {"source": "MODEL", "model": "gemini-4-neon-medium",
             "tool_calls": [{"name": "exit_plan_mode"}]},
            {"source": "MODEL", "model": "gemini-4-hydrogen-high",
             "tool_calls": [{"name": "enter_plan_mode"}]},
            {"source": "MODEL", "model": "gemini-4-neon-medium", "tool_calls": []},
        ], model={"display_name": "Orchestrator (Neon)", "id": "gemini-pro-orchestrator"})
        self.assertIn("⚡Planner Gemini 4 Neon (Medium)", output)
        self.assertIn("Executor Gemini 4 Hydrogen (High)", output)

    def test_non_orchestrator_shows_thinking_effort(self):
        out_from_name = self.run_statusline(
            [{"source": "MODEL", "model": "gemini-4-hydrogen-medium"}],
            model={"display_name": "Gemini 4 Hydrogen (Medium)", "id": "gemini-4-hydrogen"},
        )
        self.assertIn("Gemini-4-Hydrogen(M) · Medium", out_from_name)

        out_from_field = self.run_statusline(
            [],
            model={"display_name": "Gemini 4 Hydrogen", "id": "gemini-4-hydrogen", "effort": "high"},
        )
        self.assertIn("Gemini-4-Hydrogen · High", out_from_field)

        out_from_transcript = self.run_statusline(
            [{"source": "MODEL", "model": "gemini-4-hydrogen-medium"}],
            model={"display_name": "Gemini 4 Hydrogen", "id": "gemini-4-hydrogen"},
        )
        self.assertIn("Gemini-4-Hydrogen · Medium", out_from_transcript)


if __name__ == "__main__":
    unittest.main()
