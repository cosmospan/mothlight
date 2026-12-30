"""A loopback SOCKS fixture. No connection to Tor or a real website."""
import pathlib
import socket
import subprocess
import time

app = pathlib.Path(__file__).resolve().parents[1] / "build/Mothlight.app/Contents/MacOS/Mothlight"

def receive(sock, count):
    data = b""
    while len(data) < count:
        part = sock.recv(count - len(data))
        if not part:
            raise RuntimeError("Unexpected end of SOCKS handshake")
        data += part
    return data

def inspect(conn):
    conn.settimeout(3)
    version, count = receive(conn, 2)
    assert version == 5 and 0 in receive(conn, count)
    conn.sendall(b"\x05\x00")
    assert receive(conn, 4) == b"\x05\x01\x00\x03", "Expected SOCKS5 domain request"
    host = receive(conn, receive(conn, 1)[0])
    assert host == b"mothlight-probe.invalid" and receive(conn, 2) == b"\x01\xbb"
    conn.sendall(b"\x05\x02\x00\x01" + bytes(6))

with socket.socket() as listener:
    listener.bind(("127.0.0.1", 0))
    listener.listen()
    listener.settimeout(0.3)
    process = subprocess.Popen([app, "--mock-socks", str(listener.getsockname()[1])])
    seen = 0
    deadline = time.monotonic() + 20
    try:
        while process.poll() is None and time.monotonic() < deadline:
            try:
                conn, addr = listener.accept()
            except socket.timeout:
                continue
            with conn:
                inspect(conn)
                seen += 1
        assert process.wait(timeout=2) == 0 and seen > 0, "Expected a proxied request and a page failure"
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
print("PASS SOCKS5 received the domain name and rejected the request")
