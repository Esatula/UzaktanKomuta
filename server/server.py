"""
Uzaktan Komuta Sistemi - Python WebSocket Sunucu
"""

import asyncio
import json
import random
import socket
import string
import time
import io
import logging
import pyautogui
import mss
import mss.tools
from PIL import Image
from websockets.server import serve, WebSocketServerProtocol

logging.basicConfig(level=logging.WARNING)
log = logging.getLogger("server")

HOST = "0.0.0.0"
PORT = 8765
JPEG_QUALITY = 65
TARGET_FPS = 30
FRAME_INTERVAL = 1.0 / TARGET_FPS

PIN: str = ""
authenticated_clients: set[WebSocketServerProtocol] = set()
pc_width: int = 0
pc_height: int = 0


def generate_pin(length: int = 6) -> str:
    return "".join(random.choices(string.digits, k=length))


def get_local_ip() -> str:
    """Bilgisayarin yerel ag IP adresini bulur."""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def get_screen_resolution() -> tuple[int, int]:
    with mss.mss() as sct:
        monitor = sct.monitors[1]
        return monitor["width"], monitor["height"]


def capture_frame_jpeg(sct: mss.mss, monitor: dict, quality: int) -> bytes:
    raw = sct.grab(monitor)
    img = Image.frombytes("RGB", raw.size, raw.bgra, "raw", "BGRX")
    
    # PERFORMANS IYILESTIRMESI:
    # Cozunurlugu %50 dusurmek, islenecek piksel sayisini %75 azaltir.
    # Bu sayede CPU encoding suresi ve ag gecikmesi (latency) muthis derecede duser.
    new_w = int(raw.width * 0.5)
    new_h = int(raw.height * 0.5)
    img = img.resize((new_w, new_h), Image.Resampling.BILINEAR)
    
    buf = io.BytesIO()
    # optimize=True parametresi CPU'yu inanilmaz yorar, o yuzden kaldirildi.
    img.save(buf, format="JPEG", quality=quality)
    return buf.getvalue()


def print_banner(local_ip: str):
    W = 56  # genislik
    LINE = "=" * W

    def row(text=""):
        pad = W - 2 - len(text)
        return f"| {text}{' ' * pad}|"

    print(LINE)
    print(row())
    print(row("  UZAKTAN KOMUTA SISTEMI - SUNUCU"))
    print(row())
    print(LINE)
    print(row())
    print(row(f"  Ekran Cozunurlugu : {pc_width} x {pc_height}"))
    print(row(f"  Hedef FPS         : {TARGET_FPS}"))
    print(row(f"  JPEG Kalitesi     : %{JPEG_QUALITY}"))
    print(row())
    print(LINE)
    print(row())
    print(row("  BAGLANTI BILGILERI:"))
    print(row())
    print(row(f"  >>> IP   : {local_ip}"))
    print(row(f"  >>> PORT : {PORT}"))
    print(row(f"  >>> PIN  : {PIN}"))
    print(row())
    print(LINE)
    print()
    print("  Uygulamada yukaridaki bilgileri girin ve Baglan'a basin.")
    print()


async def stream_screen(websocket: WebSocketServerProtocol):
    """Kimlik dogrulanmis istemciye surekli ekran karesi gonderir."""
    with mss.mss() as sct:
        monitor = sct.monitors[1]
        frame_count = 0
        last_log = time.time()

        while True:
            t_start = time.perf_counter()

            if websocket not in authenticated_clients:
                await asyncio.sleep(0.1)
                continue

            try:
                frame = capture_frame_jpeg(sct, monitor, JPEG_QUALITY)
                await websocket.send(frame)
                frame_count += 1
            except Exception as e:
                print(f"  [Stream] Baglanti koptu: {e}")
                break

            now = time.time()
            if now - last_log >= 5.0:
                fps = frame_count / (now - last_log)
                kb = len(frame) / 1024
                print(f"  [Bilgi] FPS: {fps:.1f}  |  Kare boyutu: {kb:.1f} KB")
                frame_count = 0
                last_log = now

            elapsed = time.perf_counter() - t_start
            sleep_time = FRAME_INTERVAL - elapsed
            if sleep_time > 0:
                await asyncio.sleep(sleep_time)


async def handle_control(websocket: WebSocketServerProtocol, message: str):
    try:
        data = json.loads(message)
    except json.JSONDecodeError:
        return

    msg_type = data.get("type")

    if msg_type == "auth":
        if data.get("pin") == PIN:
            authenticated_clients.add(websocket)
            await websocket.send(json.dumps({
                "type": "auth_ok",
                "w": pc_width,
                "h": pc_height
            }))
            print(f"  [OK] Istemci baglandi: {websocket.remote_address}")
        else:
            await websocket.send(json.dumps({"type": "auth_fail"}))
            print(f"  [HATA] Yanlis PIN: {websocket.remote_address}")
        return

    if websocket not in authenticated_clients:
        return

    def to_px(rx: float, ry: float) -> tuple[int, int]:
        return int(rx * pc_width), int(ry * pc_height)

    try:
        if msg_type == "mouse_move":
            px, py = to_px(data["x"], data["y"])
            pyautogui.moveTo(px, py, duration=0)

        elif msg_type == "mouse_click":
            px, py = to_px(data["x"], data["y"])
            button = data.get("button", "left")
            pyautogui.click(px, py, button=button)

        elif msg_type == "mouse_drag":
            x1, y1 = to_px(data["x1"], data["y1"])
            x2, y2 = to_px(data["x2"], data["y2"])
            pyautogui.mouseDown(x1, y1)
            pyautogui.moveTo(x2, y2, duration=0.1)
            pyautogui.mouseUp()

        elif msg_type == "scroll":
            px, py = to_px(data["x"], data["y"])
            direction = data.get("direction", "up")
            clicks = 3 if direction == "up" else -3
            pyautogui.scroll(clicks, x=px, y=py)

        elif msg_type == "key":
            key = data.get("key", "")
            if key:
                pyautogui.press(key)

        elif msg_type == "text":
            text = data.get("text", "")
            if text:
                pyautogui.typewrite(text, interval=0.02)
    except Exception as e:
        print(f"  [HATA] Komut uygulanamadi: {e}")


async def handler(websocket: WebSocketServerProtocol):
    print(f"  [BAGLANTI] Yeni istemci: {websocket.remote_address}")
    stream_task = asyncio.create_task(stream_screen(websocket))

    try:
        async for message in websocket:
            if isinstance(message, str):
                await handle_control(websocket, message)
    except Exception as e:
        print(f"  [KAPANIS] {websocket.remote_address} ({type(e).__name__})")
    finally:
        stream_task.cancel()
        authenticated_clients.discard(websocket)
        print(f"  [CIKIS] Istemci ayrildi: {websocket.remote_address}")


async def main():
    global PIN, pc_width, pc_height

    PIN = generate_pin()
    pc_width, pc_height = get_screen_resolution()
    local_ip = get_local_ip()

    print_banner(local_ip)

    # CORS ve origin kontrolunu kapat (web tarayicidan erisim icin)
    async with serve(handler, HOST, PORT, origins=None):
        print(f"  Sunucu hazir. Baglantilar bekleniyor...")
        print()
        await asyncio.Future()


if __name__ == "__main__":
    pyautogui.FAILSAFE = False
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n  Sunucu durduruldu.")
