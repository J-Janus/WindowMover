#!/usr/bin/env python3
"""Compile and test without moving real windows or requesting permissions."""
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def run(command, expected=0):
    result = subprocess.run(command, capture_output=True, text=True, timeout=60)
    assert result.returncode == expected, (command, result.returncode, result.stdout, result.stderr)
    return result


with tempfile.TemporaryDirectory(prefix="terminator-tests-") as folder:
    temp = Path(folder)
    cache = temp / "module-cache"
    compiler = ["swiftc", "-module-cache-path", str(cache)]
    executable = temp / "windows"
    run(compiler + [str(ROOT / "windows.swift"), "-o", str(executable)])
    standalone = executable
    executable = temp / "windowmover"
    main = temp / "main.swift"
    main.write_text((ROOT / "windows.swift").read_text())
    run(compiler + ["-D", "WINDOW_MOVER_CLI", str(main),
                    str(ROOT / "app" / "WindowModel.swift"),
                    str(ROOT / "app" / "WindowActions.swift"), "-o", str(executable)])
    help_result = run([str(executable), "--help"])
    for command in ["list", "minimize", "restore", "move"]:
        assert command in help_result.stdout
        assert run([str(executable), command, "--help"]).stdout
    assert run([str(standalone), "--help"]).stdout
    assert "--move" in help_result.stdout and "--onscreen" in help_result.stdout
    assert not help_result.stderr
    invalid = [
        ["--move"], ["--move", "0", "--x", "0", "--y", "0"],
        ["--move", "-1", "--x", "0", "--y", "0"],
        ["--move", "4294967296", "--x", "0", "--y", "0"],
        ["--move", "1", "--x", "0"], ["--x", "0", "--y", "0"],
        ["--move", "1", "--x", "nan", "--y", "0"],
        ["--move", "1", "--x", "0", "--y", "inf"],
        ["--move", "1", "--x", "0", "--y", "0", "--onscreen"],
        ["--move", "1", "--x", "0", "--y", "0", "--x", "1"],
        ["--json", "--json"], ["--unknown"],
        ["minimize"], ["restore"], ["minimize", "0"], ["restore", "-1"],
        ["restore", "4294967296"], ["minimize", "42", "--onscreen"],
        ["restore", "42", "--x", "1"], ["list", "--move", "42", "--x", "0", "--y", "0"],
        ["minimize", "42", "restore", "43"], ["move", "42"],
        ["minimize", "42", "--json", "--json"],
    ]
    for args in invalid:
        result = run([str(executable), *args], expected=2)
        assert not result.stdout and result.stderr

    source = (ROOT / "windows.swift").read_text().split("// Command-line entry point.")[0]
    fixture_source = temp / "checks.swift"
    fixture_source.write_text(source + (ROOT / "app" / "WindowModel.swift").read_text()
                              + (ROOT / "app" / "WindowActions.swift").read_text()
                              + (ROOT / "app" / "ConfigurationRunner.swift").read_text()
                              + (ROOT / "tests" / "window-actions.swift").read_text()
                              + (ROOT / "tests" / "scenarios.swift").read_text())
    fixture_executable = temp / "checks"
    run(compiler + [str(fixture_source), "-o", str(fixture_executable)])
    result = run([str(fixture_executable)])
    data = json.loads(result.stdout)
    assert data == {
        "windowId": 42,
        "requestedPosition": {"x": -300, "y": 100},
        "actualPosition": {"x": -300, "y": 100},
        "success": True,
    }
    print(result.stderr.strip())
    print(f"PASS: CLI help, {len(invalid)} invalid argument combinations, JSON contract")
