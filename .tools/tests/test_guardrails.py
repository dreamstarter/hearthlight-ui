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

    def test_local_and_upvalue_limits_are_enforced(self) -> None:
        listing = "\n".join(
            [
                "main <limits.lua:0,0> (1 instruction, 4 bytes at 0)",
                "0+ params, 21 slots, 2 upvalues, 201 locals, 0 constants, 0 functions",
                "function <limits.lua:1,2> (1 instruction, 4 bytes at 0)",
                "1 param, 4 slots, 61 upvalues, 1 local, 0 constants, 0 functions",
            ]
        )
        errors = GUARDRAILS.check_limit_listing(Path("limits.lua"), listing)
        self.assertEqual(len(errors), 2)
        self.assertIn("201 locals", errors[0])
        self.assertIn("61 upvalues", errors[1])

    def test_check_limits_parses_real_luac_output(self) -> None:
        luac, problem = GUARDRAILS.find_luac()
        if problem:
            self.skipTest(problem)
        with tempfile.TemporaryDirectory() as temp:
            valid = self.write_lua(Path(temp), "valid.lua", "local x = 1\nreturn x\n")
            self.assertEqual(GUARDRAILS.check_limits([valid], luac), [])

    def test_toc_requires_existing_and_listed_runtime_files(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "Core").mkdir()
            (root / "Core" / "Init.lua").write_text("", encoding="utf-8")
            (root / "Core" / "Extra.lua").write_text("", encoding="utf-8")
            (root / "HearthlightUI.toc").write_text(
                "Core\\Init.lua\nCore\\Missing.lua\n",
                encoding="utf-8",
            )
            errors = GUARDRAILS.check_toc(root)
            self.assertEqual(len(errors), 2)
            self.assertTrue(any("Missing.lua" in error for error in errors))
            self.assertTrue(any("Extra.lua" in error for error in errors))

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

    def test_packaging_accepts_valid_toc_and_clean_files(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "Core").mkdir()
            (root / "Core" / "Init.lua").write_text("", encoding="utf-8")
            (root / "HearthlightUI.toc").write_text(
                "\n".join(
                    [
                        "## Interface: 16001",
                        "## Version: @project-version@",
                        "## X-License: MIT",
                        "## X-Curse-Project-ID: 1901116",
                        "Core\\Init.lua",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            self.assertEqual(GUARDRAILS.check_packaging(root), [])

    def test_packaging_rejects_forbidden_extensions_and_invalid_toc_metadata(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "install.ps1").write_text("", encoding="utf-8")
            (root / "HearthlightUI.toc").write_text(
                "\n".join(
                    [
                        "## Interface: 110000",
                        "## Version: @project-version@",
                        "## X-Curse-Project-ID: 000000",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            errors = GUARDRAILS.check_packaging(root)
            self.assertEqual(len(errors), 4)
            self.assertTrue(any(".ps1" in error for error in errors))
            self.assertTrue(any("Interface" in error for error in errors))
            self.assertTrue(any("X-Curse-Project-ID" in error for error in errors))
            self.assertTrue(any("X-License" in error for error in errors))


if __name__ == "__main__":
    unittest.main()
