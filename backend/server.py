import json
import logging
import os
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

import ydb

VERSION = os.getenv("BACKEND_VERSION", "dev")
REPLICA = os.getenv("REPLICA", "local")
LIST = """
SELECT name, message, created_ms FROM entries
ORDER BY created_ms DESC, id DESC
LIMIT 50;
"""
WRITE = """
DECLARE $id AS Utf8;
DECLARE $name AS Utf8;
DECLARE $message AS Utf8;
DECLARE $created_ms AS Int64;
UPSERT INTO entries (id, name, message, created_ms)
VALUES ($id, $name, $message, $created_ms);
"""


class Guestbook(BaseHTTPRequestHandler):
    def reply(self, status, **data):
        body = json.dumps(
            {"version": VERSION, "replica": REPLICA, **data}, ensure_ascii=False
        ).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def is_entries_route(self):
        if urlsplit(self.path).path == "/api/entries":
            return True
        self.reply(404, error="Страница не найдена.")
        return False

    def do_GET(self):
        if not self.is_entries_route():
            return
        try:
            result = self.server.pool.execute_with_retries(LIST)
        except ydb.Error:
            logging.exception("Could not read entries")
            self.reply(503, error="Не удалось загрузить записи. Попробуйте ещё раз.")
            return
        entries = [
            {"name": row.name, "message": row.message, "created_ms": row.created_ms}
            for row in result[0].rows
        ]
        self.reply(200, entries=entries)

    def do_POST(self):
        if not self.is_entries_route():
            return
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= 8192:
                raise ValueError
            data = json.loads(self.rfile.read(size))
            name, message = data["name"].strip(), data["message"].strip()
            if not 1 <= len(name) <= 60 or not 1 <= len(message) <= 500:
                raise ValueError
            name.encode("utf-8")
            message.encode("utf-8")
        except (ValueError, KeyError, TypeError, AttributeError):
            self.reply(400, error="Введите имя (до 60 знаков) и сообщение (до 500).")
            return

        entry_id = str(uuid.uuid4())
        try:
            self.server.pool.execute_with_retries(
                WRITE,
                {
                    "$id": entry_id,
                    "$name": name,
                    "$message": message,
                    "$created_ms": time.time_ns() // 1_000_000,
                },
                retry_settings=ydb.RetrySettings(idempotent=True),
            )
        except ydb.Error:
            logging.exception("Could not save an entry")
            self.reply(503, error="Не удалось сохранить запись. Попробуйте ещё раз.")
            return
        self.reply(201, id=entry_id)


if __name__ == "__main__":
    with ydb.Driver(
        connection_string=os.environ["YDB_CONNECTION_STRING"],
        credentials=ydb.credentials_from_env_variables(),
    ) as driver:
        driver.wait(timeout=10)
        with ThreadingHTTPServer(("0.0.0.0", int(os.getenv("PORT", "8080"))), Guestbook) as server:
            server.pool = ydb.QuerySessionPool(driver)
            try:
                server.serve_forever()
            finally:
                server.pool.stop()
