from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / ".tools" / "guardrails.py"
SPEC = importlib.util.spec_from_file_location("hearthlight_guardrails", SCRIPT)
assert SPEC and SPEC.loader
GUARDRAILS = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GUARDRAILS)


class GuardrailTests(unittest.TestCase):
    def write_lua(self, directory: Path, name: str, source: str) -> Path:
        path = directory / name
        path.write_text(source, encoding="utf-8")
        return path

    def test_compile_accepts_lua_51_and_rejects_invalid_syntax(self) -> None:
        luac, problem = GUARDRAILS.find_luac()
        if problem:
            self.skipTest(problem)
        with tempfile.TemporaryDirectory() as temp:
            valid = self.write_lua(Path(temp), "valid.lua", "local x = 1\n")
            invalid = self.write_lua(Path(temp), "invalid.lua", "local x =\n")
            self.assertEqual(GUARDRAILS.check_compile([valid], luac), [])
            self.assertTrue(GUARDRAILS.check_compile([invalid], luac))

    def test_deprecated_globals_allow_c_api_and_documented_exception(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            path = self.write_lua(
                Path(temp),
                "deprecated.lua",
                "\n".join(
                    [
                        "local a = C_Item.GetItemInfo(1)",
                        "local b = GetItemInfo(1)",
                        "local c = _G.GetItemCount(1) -- guardrails-allow: deprecated-global by Hearthlight: 1.60.1 fallback",
                    ]
                ),
            )
            errors = GUARDRAILS.check_deprecated_globals([path])
            self.assertEqual(len(errors), 1)
            self.assertIn("GetItemInfo", errors[0])

    def test_combat_deferral_detects_direct_and_local_event_registration(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            path = self.write_lua(
                Path(temp),
                "combat.lua",
                "\n".join(
                    [
                        'local f = CreateFrame("Frame")',
                        'f:RegisterEvent("PLAYER_REGEN_ENABLED")',
                        'f.RegisterEvent(f, "PLAYER_REGEN_ENABLED")',
                        'local event = "PLAYER_REGEN_ENABLED"',
                        "f:RegisterEvent(event)",
                    ]
                ),
            )
            errors = GUARDRAILS.check_combat_deferral([path])
            self.assertEqual(len(errors), 3)

    def test_combat_deferral_allows_central_bus_and_documented_exception(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            path = self.write_lua(
                Path(temp),
                "combat.lua",
                "\n".join(
                    [
                        'HL.Events:Register("PLAYER_REGEN_ENABLED", "Key", fn)',
                        'f:RegisterEvent("PLAYER_REGEN_ENABLED") -- guardrails-allow: combat-deferral by Hearthlight: tested exception',
                    ]
                ),
            )
            self.assertEqual(GUARDRAILS.check_combat_deferral([path]), [])


if __name__ == "__main__":
    unittest.main()
