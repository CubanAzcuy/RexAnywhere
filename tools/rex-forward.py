#!/usr/bin/env python3
"""Forwards 127.0.0.1:PORT to a Rex server's unix socket, so an emulator on this computer can reach it (Android: http://10.0.2.2:PORT).
For testing only: while it runs, anything on this computer can reach the server without signing in. Stop it with Ctrl-C when done.

    tools/rex-forward.py [PORT] [SOCKET]      # default 7777 and $REX_SERVER
"""
import os, socket, sys, threading, urllib.parse

def pump(a, b):
    try:
        while True:
            data = a.recv(65536)
            if not data: break
            b.sendall(data)
    except OSError:
        pass
    for s in (a, b):
        try: s.shutdown(socket.SHUT_RDWR)
        except OSError: pass
        s.close()

def serve(port, path):
    listener = socket.socket()
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", port))
    listener.listen()
    print(f"http://127.0.0.1:{port} -> {path}", flush=True)
    while True:
        client, _ = listener.accept()
        server = socket.socket(socket.AF_UNIX)
        try:
            server.connect(path)
        except OSError as e:
            print(e, flush=True)
            client.close()
            continue
        threading.Thread(target=pump, args=(client, server), daemon=True).start()
        threading.Thread(target=pump, args=(server, client), daemon=True).start()

if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 7777
    path = sys.argv[2] if len(sys.argv) > 2 else urllib.parse.unquote(os.environ.get("REX_SERVER", "").removeprefix("unix://"))
    if not path: sys.exit("No socket: give one, or run this in a Rex terminal.")
    try: serve(port, path)
    except KeyboardInterrupt: pass
