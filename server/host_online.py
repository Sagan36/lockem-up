"""One-click online host for Lock'em Up (server + verified public WSS tunnel).

Starts ``server/server.py`` locally (or reuses an already-running instance on the
configured port), opens a public HTTPS/WSS tunnel via Windows built-in OpenSSH
(``localhost.run`` with fallback to ``pinggy.io``), verifies that a real
WebSocket room can be created through the public ``wss://`` address, copies the
address to the clipboard, and keeps everything running until stopped.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import re
import socket
import subprocess
import sys
import time
from pathlib import Path

import websockets

ROOT = Path(__file__).resolve().parent.parent
SERVER_SCRIPT = ROOT / "server" / "server.py"
DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8765

PROVIDERS = [
    (
        "localhost.run",
        lambda port: [
            "ssh",
            "-T",
            "-o",
            "StrictHostKeyChecking=no",
            "-o",
            "UserKnownHostsFile=/dev/null",
            "-o",
            "ExitOnForwardFailure=yes",
            "-o",
            "ServerAliveInterval=25",
            "-o",
            "ServerAliveCountMax=3",
            "-R",
            f"80:{DEFAULT_HOST}:{port}",
            "nokey@localhost.run",
        ],
        re.compile(r"https://([a-zA-Z0-9.-]+\.lhr\.life)"),
    ),
    (
        "pinggy.io",
        lambda port: [
            "ssh",
            "-T",
            "-p",
            "443",
            "-o",
            "StrictHostKeyChecking=no",
            "-o",
            "UserKnownHostsFile=/dev/null",
            "-o",
            "ExitOnForwardFailure=yes",
            "-o",
            "ServerAliveInterval=25",
            "-o",
            "ServerAliveCountMax=3",
            f"-R0:{DEFAULT_HOST}:{port}",
            "a.pinggy.io",
        ],
        re.compile(r"https://([a-zA-Z0-9.-]+\.(?:a\.free\.pinggy\.link|pinggy\.link))"),
    ),
]


def port_open(host: str, port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.4)
        return sock.connect_ex((host, port)) == 0


def copy_to_clipboard(text: str) -> bool:
    if sys.platform != "win32":
        return False
    try:
        subprocess.run(["clip"], input=text.encode("utf-8"), check=True, timeout=3)
        return True
    except Exception:
        return False


def ensure_local_server(port: int) -> subprocess.Popen | None:
    if port_open(DEFAULT_HOST, port):
        print(
            f"[server] Reusing existing Lock'em Up server on ws://{DEFAULT_HOST}:{port}", flush=True
        )
        return None
    print(f"[server] Starting Lock'em Up server on ws://{DEFAULT_HOST}:{port}...", flush=True)
    proc = subprocess.Popen(
        [sys.executable, "-u", str(SERVER_SCRIPT), "--host", DEFAULT_HOST, "--port", str(port)],
        cwd=str(ROOT),
    )
    deadline = time.monotonic() + 8.0
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            raise RuntimeError(f"Local server exited unexpectedly (code {proc.returncode}).")
        if port_open(DEFAULT_HOST, port):
            print(f"[server] Local server ready on ws://{DEFAULT_HOST}:{port}", flush=True)
            return proc
        time.sleep(0.15)
    proc.terminate()
    raise RuntimeError("Timed out waiting for local Lock'em Up server to start.")


async def verify_wss(wss_url: str, attempts: int = 5) -> bool:
    for attempt in range(1, attempts + 1):
        try:
            async with websockets.connect(wss_url, open_timeout=6, close_timeout=2) as ws:
                await ws.send(json.dumps({"type": "create", "game": "cell-block-1"}))
                reply = json.loads(await asyncio.wait_for(ws.recv(), 5))
                if reply.get("type") == "waiting" and reply.get("code"):
                    return True
        except Exception as exc:
            if attempt == attempts:
                print(f"[tunnel] Self-test failed ({exc})", flush=True)
            await asyncio.sleep(1.2)
    return False


async def start_tunnel(port: int) -> tuple[subprocess.Popen, str, str]:
    for name, build_cmd, pattern in PROVIDERS:
        print(f"[tunnel] Connecting to {name}...", flush=True)
        cmd = build_cmd(port)
        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                stdin=subprocess.DEVNULL,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
        except FileNotFoundError:
            print("[tunnel] OpenSSH client (ssh) not found on PATH.", flush=True)
            continue

        wss_url = ""
        deadline = time.monotonic() + 18.0
        while time.monotonic() < deadline:
            if proc.poll() is not None:
                break
            try:
                line = await asyncio.wait_for(asyncio.to_thread(proc.stdout.readline), 2.0)
            except TimeoutError:
                continue
            if not line:
                break
            match = pattern.search(line)
            if match:
                wss_url = "wss://" + match.group(1)
                break

        if not wss_url:
            proc.terminate()
            print(f"[tunnel] {name} did not return a public URL, trying fallback...", flush=True)
            continue

        print(f"[tunnel] Verifying public address {wss_url}...", flush=True)
        if await verify_wss(wss_url):
            return proc, wss_url, name

        proc.terminate()
        print(f"[tunnel] {name} URL was unreachable, trying fallback...", flush=True)

    raise RuntimeError(
        "Could not establish a working public tunnel. Check your internet connection."
    )


def print_banner(wss_url: str, provider: str, copied: bool) -> None:
    clip_note = " (JA COPIADO PARA A AREA DE TRANSFERENCIA / COPIED!)" if copied else ""
    bar = "=" * 74
    print("", flush=True)
    print(bar, flush=True)
    print("  LOCK'EM UP ONLINE HOST PRONTO! / READY TO PLAY WITH FRIENDS!", flush=True)
    print(bar, flush=True)
    print(f"  Provedor / Tunnel : {provider} (verificado / verified OK)", flush=True)
    print(f"  Endereco / Server : {wss_url}{clip_note}", flush=True)
    print("", flush=True)
    print("  1. Cole esse endereco wss:// no campo 'Server address' do jogo", flush=True)
    print("     (tanto voce quanto seu amigo).", flush=True)
    print("  2. Voce clica em 'Create room' e envia o codigo da sala para o amigo.", flush=True)
    print("  3. Seu amigo cola o codigo e clica em 'Join room'.", flush=True)
    print("  4. Mantenha esta janela aberta enquanto jogam (Ctrl+C para encerrar).", flush=True)
    print(bar, flush=True)
    print("", flush=True)


async def drain_output(proc: subprocess.Popen) -> None:
    while proc.poll() is None:
        line = await asyncio.to_thread(proc.stdout.readline)
        if not line:
            break


async def run(port: int, check_only: bool) -> int:
    server_proc: subprocess.Popen | None = None
    tunnel_proc: subprocess.Popen | None = None
    try:
        server_proc = ensure_local_server(port)
        tunnel_proc, wss_url, provider = await start_tunnel(port)
        copied = copy_to_clipboard(wss_url)
        print_banner(wss_url, provider, copied)
        if check_only:
            return 0
        await drain_output(tunnel_proc)
        print("[tunnel] Tunnel closed. Re-run to open a new address.", flush=True)
        return 0
    finally:
        for proc in (tunnel_proc, server_proc):
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument(
        "--check", action="store_true", help="Verify server + tunnel end-to-end and exit."
    )
    args = parser.parse_args()
    try:
        code = asyncio.run(run(args.port, args.check))
    except KeyboardInterrupt:
        print("\n[host] Shutting down Lock'em Up Online Host.", flush=True)
        code = 0
    except Exception as exc:
        print(f"\n[host] ERROR: {exc}", flush=True)
        code = 1
    raise SystemExit(code)


if __name__ == "__main__":
    main()
