"""Flask backend and desktop window."""

import os
import subprocess
import sys
import threading
from pathlib import Path

from flask import Flask, jsonify, render_template, request, send_from_directory

from . import colors

PKG_DIR = Path(__file__).resolve().parent
SCRIPTS_DIR = PKG_DIR.parent / "scripts"
THEME_SCRIPT = SCRIPTS_DIR / "theme.sh"
SET_WALLPAPER_SCRIPT = SCRIPTS_DIR / "set_wallpaper_all_spaces.py"
IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".webp")
# In a PyInstaller bundle sys.executable is the app itself, so use the system Python.
PYTHON = "/usr/bin/python3" if getattr(sys, "frozen", False) else sys.executable
HOST = "127.0.0.1"
PORT = 5051


def wallpapers_dir() -> Path:
    path = Path(os.environ.get("THEME_MANAGER_WALLPAPERS", "~/Wallpapers")).expanduser()
    path.mkdir(parents=True, exist_ok=True)
    return path


def tool_env() -> dict:
    """Environment with the usual tool locations (matugen, sketchybar...) on PATH."""
    env = os.environ.copy()
    extra = ["/opt/homebrew/bin", "/usr/local/bin", str(Path.home() / ".cargo/bin")]
    env["PATH"] = os.pathsep.join(extra + [env.get("PATH", "")])
    return env


def create_app() -> Flask:
    app = Flask(__name__)

    @app.route("/")
    def index():
        return render_template("index.html")

    @app.route("/api/wallpapers")
    def list_wallpapers():
        files = [
            f.name
            for f in wallpapers_dir().iterdir()
            if f.is_file() and f.suffix.lower() in IMAGE_EXTENSIONS
        ]
        return jsonify(sorted(files))

    @app.route("/api/wallpapers/<path:filename>")
    def serve_wallpaper(filename):
        return send_from_directory(wallpapers_dir(), filename)

    @app.route("/api/apply", methods=["POST"])
    def apply_theme():
        filename = (request.get_json(silent=True) or {}).get("filename")
        if not filename or filename != os.path.basename(filename):
            return jsonify(success=False, error="Invalid filename"), 400

        filepath = wallpapers_dir() / filename
        if filepath.suffix.lower() not in IMAGE_EXTENSIONS or not filepath.is_file():
            return jsonify(success=False, error="File not found"), 404

        env = tool_env()
        try:
            subprocess.run(
                [PYTHON, str(SET_WALLPAPER_SCRIPT), str(filepath)],
                check=True, capture_output=True, text=True, env=env,
            )
            color = colors.dominant_color(str(filepath))
            result = subprocess.run(
                ["bash", str(THEME_SCRIPT), str(filepath), color],
                capture_output=True, text=True, env=env, check=False,
            )
        except subprocess.CalledProcessError as e:
            return jsonify(success=False, error=f"Wallpaper script failed: {e.stderr}"), 500
        except Exception as e:  # noqa: BLE001 - report any failure to the UI
            return jsonify(success=False, error=str(e)), 500

        if result.returncode != 0:
            output = (result.stdout + "\n" + result.stderr).strip()
            return jsonify(success=False, error=f"Theme script failed: {output}"), 500
        return jsonify(success=True)

    return app


def main() -> None:
    import webview  # imported lazily so the server module is testable without a GUI

    app = create_app()
    threading.Thread(
        target=lambda: app.run(host=HOST, port=PORT, debug=False, use_reloader=False),
        daemon=True,
    ).start()
    webview.create_window(
        "Theme Manager", f"http://{HOST}:{PORT}",
        width=1050, height=800, background_color="#09090b", text_select=False,
    )
    webview.start()
