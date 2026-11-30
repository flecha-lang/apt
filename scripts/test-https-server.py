#!/usr/bin/env python3
"""Serve a directory over TLS for the clean-install CI test."""

import functools
import http.server
import ssl
import sys


if len(sys.argv) != 4:
    raise SystemExit("usage: test-https-server.py DIRECTORY CERTIFICATE PRIVATE_KEY")

handler = functools.partial(
    http.server.SimpleHTTPRequestHandler,
    directory=sys.argv[1],
)
server = http.server.ThreadingHTTPServer(("0.0.0.0", 443), handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(certfile=sys.argv[2], keyfile=sys.argv[3])
server.socket = context.wrap_socket(server.socket, server_side=True)
print("ready", flush=True)
server.serve_forever()
