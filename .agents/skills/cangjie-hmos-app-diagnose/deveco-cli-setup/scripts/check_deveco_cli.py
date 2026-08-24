#!/usr/bin/env python3
"""Read-only DevEco CLI collaboration readiness probe."""

from __future__ import annotations

import argparse
import json
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any, Mapping


PACKAGE_NAMES = ("@deveco/deveco-cli",)
CAPABILITY_COMMANDS = (
    "run",
    "device",
    "emulator",
    "log",
    "ui",
    "docs",
    "skills",
    "init",
)
CORE_COLLAB_COMMANDS = ("run", "device", "emulator", "log", "ui")
CANGJIE_SAFE_RUN_OPTION = "--skip-build"
REQUIRED_SKILL_PATHS = (
    "cangjie-hmos-build",
    "cangjie-hmos-app-diagnose",
    "cangjie-hmos-app-diagnose/deveco-cli-enhance",
    "cangjie-hmos-app-diagnose/deveco-cli-setup",
)


def run(
    command: list[str],
    timeout: int = 12,
    env: Mapping[str, str] | None = None,
) -> dict[str, Any]:
    try:
        completed = subprocess.run(
            command,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            check=False,
            env=dict(env) if env is not None else None,
        )
        return {
            "command": command,
            "returncode": completed.returncode,
            "stdout": completed.stdout.strip(),
            "stderr": completed.stderr.strip(),
        }
    except FileNotFoundError as exc:
        return {"command": command, "returncode": 127, "stdout": "", "stderr": str(exc)}
    except subprocess.TimeoutExpired as exc:
        stdout = exc.stdout.decode("utf-8", "replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        stderr = exc.stderr.decode("utf-8", "replace") if isinstance(exc.stderr, bytes) else (exc.stderr or "")
        return {
            "command": command,
            "returncode": 124,
            "stdout": stdout.strip(),
            "stderr": (stderr.strip() or f"timed out after {timeout}s"),
        }


def command_paths(name: str) -> list[str]:
    paths: list[str] = []
    first = shutil.which(name)
    if first:
        paths.append(str(Path(first).resolve()))

    lookup = ["where.exe", name] if os.name == "nt" else ["which", "-a", name]
    result = run(lookup)
    if result["returncode"] == 0:
        for line in result["stdout"].splitlines():
            candidate = line.strip()
            if candidate:
                try:
                    candidate = str(Path(candidate).resolve())
                except OSError:
                    pass
                if candidate not in paths:
                    paths.append(candidate)
    return paths


def version_probe(name: str, executable: str | None = None) -> dict[str, Any]:
    if executable:
        path = Path(executable).expanduser()
        paths = [str(path.resolve())] if path.is_file() else []
    else:
        paths = command_paths(name)
    result = run([paths[0] if paths else name, "--version"])
    return {
        "paths": paths,
        "available": bool(paths),
        "version_ok": result["returncode"] == 0,
        "version": result["stdout"] or None,
        "error": result["stderr"] or None,
    }


def parse_node_major(version: str | None) -> int | None:
    if not version:
        return None
    match = re.search(r"v?(\d+)", version)
    return int(match.group(1)) if match else None


def npm_state(prefix: str | None = None) -> dict[str, Any]:
    paths = command_paths("npm")
    if not paths:
        return {
            "available": False,
            "paths": [],
            "prefix": None,
            "package_installed": False,
            "package_name": None,
            "package_version": None,
            "list_returncode": None,
            "list_error": None,
        }

    npm = paths[0]
    npm_env = os.environ.copy()
    if prefix:
        npm_env["npm_config_prefix"] = str(Path(prefix).expanduser().resolve())
    prefix_result = run([npm, "prefix", "-g"], env=npm_env)
    list_result = run([npm, "list", "-g", "--depth=0", "--json"], timeout=25, env=npm_env)
    package_name = None
    package_version = None
    try:
        payload = json.loads(list_result["stdout"] or "{}")
        dependencies = payload.get("dependencies", {})
        for candidate in PACKAGE_NAMES:
            version = dependencies.get(candidate, {}).get("version")
            if version:
                package_name = candidate
                package_version = version
                break
    except json.JSONDecodeError:
        pass

    return {
        "available": True,
        "paths": paths,
        "prefix": prefix_result["stdout"] or None,
        "package_installed": package_version is not None,
        "package_name": package_name,
        "package_version": package_version,
        "list_returncode": list_result["returncode"],
        "list_error": list_result["stderr"] or None,
    }


def deveco_studio_candidates() -> list[str]:
    candidates: list[Path] = []
    for key in ("DEVECO_CLI_STUDIO_PATH", "DEVECO_HOME", "DEVECO_PATH"):
        if os.environ.get(key):
            candidates.append(Path(os.environ[key]))

    if os.name == "nt":
        for key in ("ProgramFiles", "ProgramFiles(x86)"):
            base = os.environ.get(key)
            if base:
                candidates.append(Path(base) / "Huawei" / "DevEco Studio")
        candidates.extend(windows_registry_deveco_paths())
    elif sys.platform == "darwin":
        for base in (Path.home() / "Applications", Path("/Applications")):
            candidates.append(base / "DevEco Studio.app")
            if base.is_dir():
                candidates.extend(base.glob("*DevEco*.app"))

    found: list[str] = []
    for candidate in candidates:
        try:
            if candidate.exists():
                resolved = str(candidate.resolve())
                if resolved not in found:
                    found.append(resolved)
        except OSError:
            continue
    return found


def deveco_clt_candidates() -> list[str]:
    value = os.environ.get("DEVECO_CLI_CLT_PATH")
    if not value:
        return []
    candidate = Path(value).expanduser()
    try:
        return [str(candidate.resolve())] if candidate.is_dir() else []
    except OSError:
        return []


def windows_registry_deveco_paths() -> list[Path]:
    if os.name != "nt":
        return []
    try:
        import winreg
    except ImportError:
        return []

    roots = (
        (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"),
        (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"),
        (winreg.HKEY_CURRENT_USER, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"),
    )
    results: list[Path] = []
    for hive, root_name in roots:
        try:
            with winreg.OpenKey(hive, root_name) as root:
                subkey_count = winreg.QueryInfoKey(root)[0]
                for index in range(subkey_count):
                    try:
                        with winreg.OpenKey(root, winreg.EnumKey(root, index)) as item:
                            display_name = str(winreg.QueryValueEx(item, "DisplayName")[0])
                            if "deveco studio" not in display_name.lower():
                                continue
                            install_location = str(winreg.QueryValueEx(item, "InstallLocation")[0]).strip()
                            if install_location:
                                results.append(Path(install_location))
                    except (FileNotFoundError, OSError):
                        continue
        except (FileNotFoundError, OSError):
            continue
    return results


def skills_state(skills_root: str | None = None) -> dict[str, Any]:
    if skills_root:
        skills_dir = Path(skills_root).expanduser().resolve()
    else:
        skill_dir = Path(__file__).resolve().parent.parent
        skills_dir = skill_dir.parent.parent
    present = [
        name
        for name in REQUIRED_SKILL_PATHS
        if (skills_dir / Path(name) / "SKILL.md").is_file()
    ]
    missing = [name for name in REQUIRED_SKILL_PATHS if name not in present]
    return {
        "skills_dir": str(skills_dir),
        "present": present,
        "missing": missing,
        "ready": not missing,
    }


def project_state(project: str | None) -> dict[str, Any]:
    if not project:
        return {"requested": False, "path": None, "exists": None, "markers": {}, "looks_like_hmos_project": None}
    path = Path(project).expanduser().resolve()
    markers = {
        "AppScope": (path / "AppScope").is_dir(),
        "entry": (path / "entry").is_dir(),
        "build-profile.json5": (path / "build-profile.json5").is_file(),
        "entry/cjpm.toml": (path / "entry" / "cjpm.toml").is_file(),
    }
    return {
        "requested": True,
        "path": str(path),
        "exists": path.exists(),
        "markers": markers,
        "looks_like_hmos_project": all(markers.values()),
    }


def extract_top_level_commands(help_text: str) -> set[str]:
    return set(re.findall(r"^\s{2}([a-z][a-z0-9-]*)\b", help_text, re.MULTILINE))


def capability_state(cli: dict[str, Any], enabled: bool) -> dict[str, Any]:
    if not enabled:
        return {
            "probed": False,
            "root_help_ok": None,
            "commands": {},
            "required_ready": False,
            "extension_command_supported": None,
        }
    if not cli["paths"]:
        return {
            "probed": True,
            "root_help_ok": False,
            "commands": {},
            "required_ready": False,
            "extension_command_supported": False,
        }

    executable = cli["paths"][0]
    root = run([executable, "--help"], timeout=20)
    discovered = extract_top_level_commands(root["stdout"])
    commands: dict[str, Any] = {}
    for command in CAPABILITY_COMMANDS:
        result = run([executable, command, "--help"], timeout=20)
        help_text = f"{result['stdout']}\n{result['stderr']}"
        commands[command] = {
            "advertised": command in discovered,
            "help_ok": result["returncode"] == 0,
            "cangjie_safe": command != "run" or CANGJIE_SAFE_RUN_OPTION in help_text,
            "error": result["stderr"] or None,
        }
    return {
        "probed": True,
        "root_help_ok": root["returncode"] == 0,
        "commands": commands,
        "required_ready": root["returncode"] == 0
        and all(
            commands[name]["help_ok"] and commands[name]["cangjie_safe"]
            for name in CORE_COLLAB_COMMANDS
        ),
        "extension_command_supported": "extension" in discovered,
    }


def classify_scenario(cli: dict[str, Any], npm: dict[str, Any]) -> tuple[str, str]:
    if cli["available"] and cli["version_ok"]:
        return "installed_healthy", "validate_command_surface"
    if cli["available"]:
        return "installed_broken", "inspect_node_path_and_cli_error"
    if npm["package_installed"]:
        return "installed_path_issue", "repair_path_before_reinstalling"
    return "not_installed", "request_install_authorization"


def build_report(
    project: str | None,
    cli_path: str | None = None,
    npm_prefix: str | None = None,
    skills_root: str | None = None,
    probe_capabilities: bool = False,
) -> dict[str, Any]:
    system = platform.system()
    node = version_probe("node")
    npm = npm_state(npm_prefix)
    cli = version_probe("devecocli", cli_path)
    cjpm = version_probe("cjpm")
    cjc = version_probe("cjc")
    skills = skills_state(skills_root)
    studio_paths = deveco_studio_candidates()
    clt_paths = deveco_clt_candidates()
    capabilities = capability_state(cli, probe_capabilities)
    scenario, action = classify_scenario(cli, npm)

    node_major = parse_node_major(node["version"])
    node_supported = node_major is not None
    cangjie_ready = cjpm["version_ok"] and cjc["version_ok"]
    toolchain_ready = bool(studio_paths or clt_paths)
    platform_supported = system in ("Windows", "Darwin") or (system == "Linux" and bool(clt_paths))
    collaboration_ready = bool(
        skills["ready"]
        and scenario == "installed_healthy"
        and node_supported
        and platform_supported
        and toolchain_ready
        and cangjie_ready
        and capabilities["required_ready"]
    )

    warnings: list[str] = []
    if cli["available"] and not npm["package_installed"]:
        warnings.append("CLI executable is available but no known DevEco CLI package was found in the probed npm prefix.")
    if probe_capabilities and capabilities["extension_command_supported"] is False:
        warnings.append("This CLI does not expose the extension command; do not substitute skills remove for extension disable.")
    if system == "Linux" and not clt_paths:
        warnings.append("Linux requires DEVECO_CLI_CLT_PATH; DevEco Studio auto-discovery is not supported.")

    return {
        "schema_version": 2,
        "platform": {"system": system, "release": platform.release(), "supported": platform_supported},
        "scenario": scenario,
        "recommended_action": action,
        "collaboration_ready": collaboration_ready,
        "warnings": warnings,
        "cangjie_skills": skills,
        "deveco_cli": cli,
        "deveco_cli_capabilities": capabilities,
        "node": {
            **node,
            "major": node_major,
            "supported": node_supported,
        },
        "npm": npm,
        "deveco_studio": {"found": bool(studio_paths), "paths": studio_paths},
        "command_line_tools": {"found": bool(clt_paths), "paths": clt_paths},
        "cangjie_toolchain": {"ready": cangjie_ready, "cjpm": cjpm, "cjc": cjc},
        "project": project_state(project),
    }


def print_human(report: dict[str, Any]) -> None:
    cli = report["deveco_cli"]
    print(f"scenario: {report['scenario']}")
    print(f"collaboration_ready: {str(report['collaboration_ready']).lower()}")
    print(f"devecocli: {cli['version'] or 'unavailable'}")
    print(f"devecocli_paths: {', '.join(cli['paths']) or '-'}")
    print(f"node: {report['node']['version'] or 'unavailable'} (supported={report['node']['supported']})")
    print(f"npm_package: {report['npm']['package_version'] or 'not installed'}")
    print(f"deveco_studio: {', '.join(report['deveco_studio']['paths']) or 'not found'}")
    print(f"command_line_tools: {', '.join(report['command_line_tools']['paths']) or 'not found'}")
    print(f"capabilities_ready: {str(report['deveco_cli_capabilities']['required_ready']).lower()}")
    print(f"cangjie_toolchain_ready: {str(report['cangjie_toolchain']['ready']).lower()}")
    print(f"recommended_action: {report['recommended_action']}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Probe DevEco CLI collaboration readiness without changing the environment.")
    parser.add_argument("--project", help="Optional Cangjie HarmonyOS project root to inspect.")
    parser.add_argument("--cli-path", help="Exact isolated devecocli executable to probe instead of PATH lookup.")
    parser.add_argument("--npm-prefix", help="Optional npm prefix to inspect without changing the persistent global prefix.")
    parser.add_argument("--skills-dir", help="Optional directory containing the required Cangjie skills.")
    parser.add_argument("--capabilities", action="store_true", help="Probe top-level and collaboration command help.")
    parser.add_argument("--json", action="store_true", help="Emit structured JSON.")
    parser.add_argument("--strict", action="store_true", help="Return non-zero when collaboration is not fully ready.")
    args = parser.parse_args()

    report = build_report(
        args.project,
        cli_path=args.cli_path,
        npm_prefix=args.npm_prefix,
        skills_root=args.skills_dir,
        probe_capabilities=args.capabilities,
    )
    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print_human(report)
    return 0 if (report["collaboration_ready"] or not args.strict) else 2


if __name__ == "__main__":
    raise SystemExit(main())
