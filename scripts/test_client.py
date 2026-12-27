"""Workspace-local Fabric 1.21.11 client (Sodium + Iris). Used by F5."""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import uuid
import zipfile
from pathlib import Path
from urllib.request import urlretrieve

WORKSPACE = Path(__file__).resolve().parent.parent
CLIENT_DIR = WORKSPACE / "test-client"
INSTANCE_PATH = CLIENT_DIR / "instance.json"
VENV_DIR = CLIENT_DIR / ".venv"
REQ_PATH = WORKSPACE / "scripts" / "requirements-test-client.txt"
FABRIC_VERSION_ID_FMT = "fabric-loader-{loader}-{minecraft}"


def venv_python() -> Path:
    if os.name == "nt":
        return VENV_DIR / "Scripts" / "python.exe"
    return VENV_DIR / "bin" / "python"


def ensure_venv() -> None:
    py = venv_python()
    marker = VENV_DIR / ".deps-ok"
    if py.is_file() and marker.is_file():
        return
    print("Creating test-client virtualenv...")
    subprocess.check_call([sys.executable, "-m", "venv", str(VENV_DIR)])
    subprocess.check_call(
        [str(py), "-m", "pip", "install", "--upgrade", "pip"],
    )
    subprocess.check_call(
        [str(py), "-m", "pip", "install", "-r", str(REQ_PATH)],
    )
    marker.write_text("ok\n", encoding="utf-8")


def relaunch_in_venv() -> None:
    py = venv_python()
    if Path(sys.executable).resolve() == py.resolve():
        return
    ensure_venv()
    raise SystemExit(
        subprocess.call([str(py), str(Path(__file__).resolve()), *sys.argv[1:]])
    )


def load_instance() -> dict:
    return json.loads(INSTANCE_PATH.read_text(encoding="utf-8"))


def sha1_file(path: Path) -> str:
    h = hashlib.sha1()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def download_mod(mod: dict, mods_dir: Path) -> Path:
    dest = mods_dir / mod["filename"]
    expected = mod["sha1"].lower()
    if dest.is_file() and sha1_file(dest) == expected:
        print(f"Mod ok: {dest.name}")
        return dest
    print(f"Downloading {dest.name}...")
    mods_dir.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    urlretrieve(mod["url"], tmp)
    actual = sha1_file(tmp)
    if actual != expected:
        tmp.unlink(missing_ok=True)
        raise RuntimeError(f"SHA1 mismatch for {dest.name}: {actual} != {expected}")
    tmp.replace(dest)
    return dest


def ensure_shader_link() -> None:
    pack_dir = CLIENT_DIR / "shaderpacks" / "irisPJ"
    link = pack_dir / "shaders"
    target = WORKSPACE / "shaders"
    pack_dir.mkdir(parents=True, exist_ok=True)
    if not target.is_dir():
        raise RuntimeError(f"Missing shaders folder: {target}")

    if link.exists() or link.is_symlink():
        try:
            current = Path(os.readlink(link))
        except OSError:
            current = None
        if current is not None and current.resolve() == target.resolve():
            print(f"Shaderpack link ok: {link}")
            return
        if link.is_symlink() or _is_reparse(link):
            # Remove only the reparse point, never a real tree.
            subprocess.check_call(["cmd", "/c", "rmdir", str(link)])
        else:
            raise RuntimeError(
                f"Refusing to replace a real folder at {link}. Rename it first."
            )

    cmd = ["cmd", "/c", "mklink", "/J", str(link), str(target)]
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        raise RuntimeError(
            f"Failed to junction shaders:\n{result.stdout}\n{result.stderr}"
        )
    print(f"Linked {link} -> {target}")


def _is_reparse(path: Path) -> bool:
    if os.name != "nt":
        return path.is_symlink()
    import ctypes

    FILE_ATTRIBUTE_REPARSE_POINT = 0x400
    attrs = ctypes.windll.kernel32.GetFileAttributesW(str(path))
    return attrs != -1 and bool(attrs & FILE_ATTRIBUTE_REPARSE_POINT)


def make_callback():
    state = {"max": 0, "status": ""}

    def set_status(status: str) -> None:
        state["status"] = status
        print(status)

    def set_progress(progress: int) -> None:
        mx = state["max"]
        if mx:
            print(f"\r  {state['status']} {progress}/{mx}", end="", flush=True)
            if progress >= mx:
                print()

    def set_max(new_max: int) -> None:
        state["max"] = new_max

    return {"setStatus": set_status, "setProgress": set_progress, "setMax": set_max}


def warn_iris_sodium(iris_jar: Path, sodium_name: str) -> None:
    try:
        with zipfile.ZipFile(iris_jar) as zf:
            meta = json.loads(zf.read("fabric.mod.json").decode("utf-8"))
        depends = meta.get("depends") or {}
        sodium_req = depends.get("sodium")
        if sodium_req:
            print(f"Iris fabric.mod.json sodium requirement: {sodium_req}")
            print(f"Pinned Sodium file: {sodium_name}")
    except Exception as exc:
        print(f"(could not read Iris fabric.mod.json: {exc})")


def setup() -> str:
    import minecraft_launcher_lib

    cfg = load_instance()
    mc = cfg["minecraft"]
    loader = cfg["fabricLoader"]
    runtime_id = cfg.get("javaRuntime", "java-runtime-delta")
    callback = make_callback()
    CLIENT_DIR.mkdir(parents=True, exist_ok=True)

    print(f"Installing Minecraft {mc} into {CLIENT_DIR}...")
    minecraft_launcher_lib.install.install_minecraft_version(
        mc, str(CLIENT_DIR), callback=callback
    )

    print(f"Installing Fabric loader {loader}...")
    minecraft_launcher_lib.fabric.install_fabric(
        mc, str(CLIENT_DIR), callback=callback, loader_version=loader
    )

    print(f"Installing Java runtime {runtime_id}...")
    minecraft_launcher_lib.runtime.install_jvm_runtime(
        runtime_id, str(CLIENT_DIR), callback=callback
    )

    mods_dir = CLIENT_DIR / "mods"
    mods_dir.mkdir(parents=True, exist_ok=True)
    extra_jars = {m["filename"] for m in cfg["mods"]}
    for existing in mods_dir.glob("*.jar"):
        if existing.name not in extra_jars:
            print(f"Note: extra jar left in mods/: {existing.name}")

    iris_jar = None
    sodium_name = None
    for mod in cfg["mods"]:
        path = download_mod(mod, mods_dir)
        if mod["id"] == "iris":
            iris_jar = path
        if mod["id"] == "sodium":
            sodium_name = path.name
    if iris_jar and sodium_name:
        warn_iris_sodium(iris_jar, sodium_name)

    ensure_shader_link()

    shaders_txt = CLIENT_DIR / "optionsshaders.txt"
    if not shaders_txt.is_file():
        shaders_txt.write_text("shaderPack=irisPJ\n", encoding="utf-8")

    version_id = FABRIC_VERSION_ID_FMT.format(loader=loader, minecraft=mc)
    versions_dir = CLIENT_DIR / "versions" / version_id
    if not versions_dir.is_dir():
        found = [
            p.name
            for p in (CLIENT_DIR / "versions").iterdir()
            if p.name.startswith("fabric-loader-") and p.is_dir()
        ]
        raise RuntimeError(f"Fabric version folder missing. Have: {found}")
    print(f"Setup complete. Version id: {version_id}")
    return version_id


def java_path(cfg: dict) -> str:
    import minecraft_launcher_lib

    runtime_id = cfg.get("javaRuntime", "java-runtime-delta")
    exe = minecraft_launcher_lib.runtime.get_executable_path(
        runtime_id, str(CLIENT_DIR)
    )
    if not exe:
        raise RuntimeError(
            f"Java runtime {runtime_id} is not installed. Run setup first."
        )
    return exe


def launch() -> int:
    import minecraft_launcher_lib

    cfg = load_instance()
    version_id = FABRIC_VERSION_ID_FMT.format(
        loader=cfg["fabricLoader"], minecraft=cfg["minecraft"]
    )
    version_json = CLIENT_DIR / "versions" / version_id / f"{version_id}.json"
    if not version_json.is_file():
        setup()

    ensure_shader_link()
    for mod in cfg["mods"]:
        download_mod(mod, CLIENT_DIR / "mods")

    options = {
        "username": cfg.get("username", "irisPJ"),
        "uuid": str(uuid.uuid3(uuid.NAMESPACE_DNS, "irisPJ.test-client")),
        "token": "0",
        "launcherName": "irisPJ",
        "launcherVersion": "dev",
        "gameDirectory": str(CLIENT_DIR),
        "executablePath": java_path(cfg),
        "jvmArguments": [
            f"-Xmx{cfg.get('xmx', '4G')}",
            "-XX:+UseG1GC",
        ],
    }
    command = minecraft_launcher_lib.command.get_minecraft_command(
        version_id, str(CLIENT_DIR), options
    )
    print("Launching:")
    print(" ", command[0])
    print("  cwd:", CLIENT_DIR)
    print("  shaderpacks/irisPJ/shaders ->", WORKSPACE / "shaders")
    return subprocess.call(command, cwd=str(CLIENT_DIR))


def main() -> int:
    if len(sys.argv) < 2 or sys.argv[1] not in {"setup", "launch"}:
        print("Usage: test_client.py <setup|launch>")
        return 2
    relaunch_in_venv()
    cmd = sys.argv[1]
    if cmd == "setup":
        setup()
        return 0
    return launch()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit(130)
