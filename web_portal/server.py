"""
FamilyCare Web Portal Local Development Server
Serves the web application on port 3000 with proper MIME types and CORS support.
"""

import sys
import os
import http.server
import socketserver

PORT = 3000
DIRECTORY = os.path.dirname(os.path.abspath(__file__))

class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=DIRECTORY, **kwargs)

    def end_headers(self):
        # Enable CORS for local testing
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Authorization')
        self.send_header('Cache-Control', 'no-cache, no-store, must-revalidate')
        super().end_headers()

    def guess_type(self, path):
        if path.endswith('.js'):
            return 'application/javascript; charset=utf-8'
        if path.endswith('.css'):
            return 'text/css; charset=utf-8'
        if path.endswith('.html'):
            return 'text/html; charset=utf-8'
        return super().guess_type(path)

def run(port=PORT):
    # Try preferred port, fallback to next available port if in use
    for p in range(port, port + 10):
        try:
            socketserver.TCPServer.allow_reuse_address = True
            with socketserver.TCPServer(("", p), Handler) as httpd:
                print(f"===========================================================")
                print(f"FamilyCare Companion Web Portal Live:")
                print(f"URL: http://localhost:{p}")
                print(f"Serving directory: {DIRECTORY}")
                print(f"===========================================================")
                sys.stdout.flush()
                httpd.serve_forever()
        except OSError as e:
            if "Address already in use" in str(e) or getattr(e, 'winerror', None) == 10048:
                print(f"Port {p} is in use, trying {p + 1}...")
                continue
            raise

if __name__ == '__main__':
    run()
