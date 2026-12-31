"""Verify public server-rendered text without running JavaScript."""
from html.parser import HTMLParser
from urllib.request import build_opener, HTTPRedirectHandler, Request
from urllib.error import HTTPError

class LocalOnly(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

class Visible(HTMLParser):
    def __init__(self):
        super().__init__()
        self.hidden = False
        self.parts = []

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style"):
            self.hidden = True

    def handle_endtag(self, tag):
        if tag in ("script", "style"):
            self.hidden = False

    def handle_data(self, data):
        if not self.hidden:
            self.parts.append(data)

for path, code, word in [
    ("/login", 200, "登入"),
    ("/signup", 200, "註冊"),
    ("/login/forgot-password", 200, "密碼"),
    ("/missing-zh-tw-page", 404, "找不到這個頁面"),
    ("/auth/whatsapp", 503, "暫時無法使用"),
]:
    try:
        response = build_opener(LocalOnly()).open(Request("http://localhost:4098" + path, headers={"Accept-Language": "zh-TW,zh;q=0.9"}), timeout=30)
    except HTTPError as err:
        response = err
    with response:
        parser = Visible()
        parser.feed(response.read().decode("utf-8"))
        assert response.status == code and word in "".join(parser.parts), path
        print(path, code, word)
