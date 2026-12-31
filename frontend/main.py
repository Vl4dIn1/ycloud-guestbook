import os
from html import escape
from pathlib import Path

PAGE = Path(__file__).with_name("index.html").read_text(encoding="utf-8")
VERSION = escape(os.getenv("FRONTEND_VERSION", "dev"))


def handler(event, context):
    return {
        "statusCode": 200,
        "headers": {
            "Content-Type": "text/html; charset=utf-8",
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff",
        },
        "body": PAGE.replace("__FRONTEND_VERSION__", VERSION),
    }
