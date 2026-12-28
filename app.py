"""
Zero-dependency HTTP server and REST API for the NGO Donation Management System.

Run:
    python3 app.py
Then open:
    http://127.0.0.1:8000
"""

import json
import mimetypes
import os
import sqlite3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

import db

STATIC_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "static")
HOST = "127.0.0.1"
PORT = 8000


class NGOAppHandler(BaseHTTPRequestHandler):
    def log_message(self, format: str, *args) -> None:
        print(f"[{self.log_date_time_string()}] {format % args}")

    def _send_json(self, payload, status: int = 200) -> None:
        body = json.dumps(payload, indent=2).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json_body(self):
        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0:
            return {}
        raw = self.rfile.read(length)
        return json.loads(raw.decode("utf-8"))

    def _serve_static(self, rel_path: str) -> None:
        safe_path = os.path.normpath(rel_path).lstrip("/")
        if safe_path in ("", "."):
            safe_path = "index.html"
        full_path = os.path.join(STATIC_DIR, safe_path)
        if not full_path.startswith(STATIC_DIR) or not os.path.isfile(full_path):
            self._send_json({"error": "Not found"}, 404)
            return
        mime, _ = mimetypes.guess_type(full_path)
        with open(full_path, "rb") as f:
            content = f.read()
        self.send_response(200)
        self.send_header("Content-Type", mime or "application/octet-stream")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    def do_GET(self) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        qs = parse_qs(parsed.query)

        try:
            if path == "/api/dashboard":
                return self._send_json(db.sp_get_dashboard_metrics())

            if path == "/api/campaigns":
                category = qs.get("category", [None])[0]
                status = qs.get("status", [None])[0]
                return self._send_json(db.sp_list_campaigns(category=category, status=status))

            if path == "/api/donors":
                donor_type = qs.get("donor_type", [None])[0]
                search = qs.get("q", [None])[0]
                return self._send_json(db.sp_list_donors(donor_type=donor_type, search=search))

            if path == "/api/donations":
                status = qs.get("status", [None])[0]
                campaign_id = qs.get("campaign_id", [None])[0]
                return self._send_json(db.sp_list_donations(status=status, campaign_id=campaign_id))

            if path.startswith("/api/receipts/"):
                donation_id = int(path.split("/")[-1])
                receipt = db.sp_get_receipt(donation_id)
                if not receipt:
                    return self._send_json({"error": "Receipt not found (only Completed donations have receipts)."}, 404)
                return self._send_json(receipt)

            if path == "/api/allocations":
                return self._send_json(db.sp_list_allocations())

            if path == "/api/audit":
                limit = int(qs.get("limit", ["50"])[0])
                return self._send_json(db.sp_get_audit_log(limit=limit))

            if path == "/api/objects":
                return self._send_json(db.sp_list_data_objects())

            if path == "/api/volunteers":
                return self._send_json(db.sp_list_allocations()["volunteers"])

            if path.startswith("/api/"):
                return self._send_json({"error": "Unknown API endpoint"}, 404)

            return self._serve_static(path)
        except Exception as exc:
            return self._send_json({"error": str(exc)}, 500)

    def do_POST(self) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        try:
            body = self._read_json_body()
            if path == "/api/campaigns":
                return self._send_json(db.sp_create_campaign(body), 201)
            if path == "/api/donors":
                return self._send_json(db.sp_register_donor(body), 201)
            if path == "/api/donations":
                return self._send_json(db.sp_record_donation(body), 201)
            if path == "/api/allocations":
                return self._send_json(db.sp_allocate_campaign_funds(body), 201)
            return self._send_json({"error": "Unknown API endpoint"}, 404)
        except (sqlite3.IntegrityError, ValueError, KeyError) as exc:
            return self._send_json({"error": str(exc)}, 400)
        except Exception as exc:
            return self._send_json({"error": str(exc)}, 500)

    def do_PATCH(self) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        try:
            body = self._read_json_body()
            if path.startswith("/api/donations/"):
                donation_id = int(path.split("/")[-1])
                new_status = body.get("status", "")
                updated = db.sp_update_donation_status(donation_id, new_status)
                if not updated:
                    return self._send_json({"error": "Donation not found"}, 404)
                return self._send_json(updated)
            return self._send_json({"error": "Unknown API endpoint"}, 404)
        except (sqlite3.IntegrityError, ValueError) as exc:
            return self._send_json({"error": str(exc)}, 400)
        except Exception as exc:
            return self._send_json({"error": str(exc)}, 500)

    def do_DELETE(self) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        try:
            if path.startswith("/api/donations/"):
                donation_id = int(path.split("/")[-1])
                ok = db.sp_delete_donation(donation_id)
                if not ok:
                    return self._send_json({"error": "Donation not found"}, 404)
                return self._send_json({"deleted": True, "donation_id": donation_id})
            return self._send_json({"error": "Unknown API endpoint"}, 404)
        except Exception as exc:
            return self._send_json({"error": str(exc)}, 500)


def run_server(host: str = HOST, port: int = PORT) -> None:
    db.init_db(reset=False)
    server = ThreadingHTTPServer((host, port), NGOAppHandler)
    print(f"NGO Donation Management System running at http://{host}:{port}")
    print(f"SQLite Database: {db.DB_PATH}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down server...")
    finally:
        server.server_close()


if __name__ == "__main__":
    run_server()
