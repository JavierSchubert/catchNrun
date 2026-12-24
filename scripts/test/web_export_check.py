"""Checks a Godot Web export: files present, servable over HTTP, and (optionally) boots.

Used by scripts/integration_test.ps1 after `--export-release Web`. Standard library only,
except the optional --browser step, which needs Playwright:

    pip install playwright        # uses the installed Microsoft Edge / Chrome, no download
    (or: python -m playwright install chromium)

    python scripts/test/web_export_check.py build/web [--browser] [--boot-seconds 25]
           [--screenshot build/test-reports/web_boot.png]

Exit code 0 = pass, 1 = fail. Prints one PASS/FAIL line per check.
"""

from __future__ import annotations

import argparse
import functools
import http.server
import socket
import sys
import threading
import time
import urllib.request
from pathlib import Path

# Godot prints this banner to stdout (= console.log on the web) once the engine started.
ENGINE_BANNER = "Godot Engine v"
# Console lines that mean the game itself broke while booting.
ERROR_MARKERS = ("SCRIPT ERROR", "Parse Error", "Failed to load", "USER ERROR")
HTTP_ATTEMPTS = 4
HTTP_TIMEOUT = 8.0


class _Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "application/javascript",
        ".pck": "application/octet-stream",
    }

    def end_headers(self) -> None:
        # Harmless for the no-threads export, required if thread support is switched on.
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, *_args) -> None:
        pass


def _free_port() -> int:
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


class Checks:
    def __init__(self) -> None:
        self.failed = 0

    def check(self, ok: bool, label: str, detail: str = "") -> bool:
        print(f"{'PASS' if ok else 'FAIL'}  {label}" + (f"  ({detail})" if detail else ""))
        if not ok:
            self.failed += 1
        return ok


def _check_files(web_dir: Path, checks: Checks) -> str:
    html = web_dir / "index.html"
    if not checks.check(html.is_file(), "index.html exported", str(html)):
        return ""
    stem = html.stem
    for ext in (".js", ".wasm", ".pck"):
        path = web_dir / f"{stem}{ext}"
        size = path.stat().st_size if path.is_file() else 0
        checks.check(size > 0, f"{path.name} exported", f"{size:,} bytes")
    return stem


def _check_http(base: str, web_dir: Path, stem: str, checks: Checks) -> None:
    for ext, mime in ((".html", "text/html"), (".js", "javascript"), (".wasm", "application/wasm"),
                      (".pck", "")):
        name = f"{stem}{ext}"
        error = ""
        # Some Windows setups (AV / firewall loopback filters) drop the odd local connect;
        # retry like a browser would instead of failing the whole run on one dropped SYN.
        for _attempt in range(HTTP_ATTEMPTS):
            try:
                with urllib.request.urlopen(f"{base}/{name}", timeout=HTTP_TIMEOUT) as resp:
                    body = resp.read()
                    ctype = resp.headers.get("Content-Type", "")
                    ok = resp.status == 200 and len(body) == (web_dir / name).stat().st_size
                    ok = ok and (mime in ctype)
                    checks.check(ok, f"GET {name}", f"{resp.status}, {ctype}, {len(body):,} bytes")
                    error = ""
                    break
            except Exception as exc:  # noqa: BLE001 - retried, then reported as a FAIL line
                error = str(exc)
        if error:
            checks.check(False, f"GET {name}", f"{error} (after {HTTP_ATTEMPTS} attempts)")


def _check_browser(url: str, boot_seconds: float, screenshot: str, checks: Checks) -> None:
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        checks.check(False, "browser boot", "Playwright missing: pip install playwright")
        return
    console: list[str] = []
    page_errors: list[str] = []
    with sync_playwright() as pw:
        browser = None
        for kwargs in ({"channel": "msedge"}, {"channel": "chrome"}, {}):
            try:
                browser = pw.chromium.launch(
                    headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
                    **kwargs,
                )
                break
            except Exception:  # noqa: BLE001 - try the next browser
                continue
        if browser is None:
            checks.check(False, "browser boot", "no Edge / Chrome / Playwright Chromium found")
            return
        # Pixel ratio 2 like a HiDPI / 4K screen: the cursor must come as image-set 2x (sharp).
        page = browser.new_page(viewport={"width": 1280, "height": 720}, device_scale_factor=2)
        page.on("console", lambda msg: console.append(f"[{msg.type}] {msg.text}"))
        page.on("pageerror", lambda err: page_errors.append(str(err)))
        page.goto(url, wait_until="load")
        deadline = time.monotonic() + boot_seconds
        while time.monotonic() < deadline and not any(ENGINE_BANNER in line for line in console):
            page.wait_for_timeout(250)
        booted = any(ENGINE_BANNER in line for line in console)
        if booted:
            page.wait_for_timeout(3000)  # let the first scene run its _ready()
        if screenshot:
            Path(screenshot).parent.mkdir(parents=True, exist_ok=True)
            page.screenshot(path=screenshot)
        has_canvas = page.locator("canvas").count() > 0
        cursor = page.evaluate("() => (document.querySelector('canvas') || {style: {}}).style.cursor || ''")
        browser.close()
    errors = [line for line in console if any(marker in line for marker in ERROR_MARKERS)]
    checks.check(has_canvas, "page has a game canvas")
    checks.check(booted, "engine booted in the browser", f"waited up to {boot_seconds:.0f}s")
    checks.check(
        "image-set(" in cursor and " 2x)" in cursor,
        "game cursor is sharp on a 2x screen (CSS image-set 2x)",
        cursor[:60] + " ... " + cursor[-40:] if cursor else "canvas has no cursor style",
    )
    checks.check(not page_errors, "no uncaught JavaScript errors", "; ".join(page_errors[:3]))
    checks.check(not errors, "no Godot script errors in the console", "; ".join(errors[:3]))
    if not booted or errors or page_errors:
        print("--- browser console ---")
        for line in console[-40:]:
            print(line)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("web_dir", type=Path)
    parser.add_argument("--browser", action="store_true", help="also boot it in headless Edge/Chrome")
    parser.add_argument("--boot-seconds", type=float, default=25.0)
    parser.add_argument("--screenshot", default="")
    args = parser.parse_args()

    checks = Checks()
    web_dir = args.web_dir.resolve()
    stem = _check_files(web_dir, checks)
    if not stem:
        return 1

    port = _free_port()
    handler = functools.partial(_Handler, directory=str(web_dir))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{port}"
    try:
        _check_http(base, web_dir, stem, checks)
        if args.browser:
            _check_browser(f"{base}/{stem}.html", args.boot_seconds, args.screenshot, checks)
    finally:
        server.shutdown()

    print(f"{'PASS' if checks.failed == 0 else 'FAIL'}: web export check ({checks.failed} failed)")
    return 0 if checks.failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
