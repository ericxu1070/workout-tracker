import json
import unittest
import urllib.parse
from unittest import mock

import fetch_testset


def page(pid, info=True):
    p = {"pageid": pid, "title": f"File:{pid}.jpg"}
    if info:
        p["imageinfo"] = [{"thumburl": f"https://upload.wikimedia.org/{pid}.jpg?x", "descriptionurl": f"https://c/{pid}",
                           "extmetadata": {"LicenseShortName": {"value": "CC BY-SA 4.0"}, "Artist": {"value": "a"}}}]
    return p


class CommonsTest(unittest.TestCase):
    def test_follows_continue_until_every_page_has_imageinfo(self):
        replies = [
            {"continue": {"iicontinue": "2|x", "gcmcontinue": "file|next", "continue": "gcmcontinue||"},
             "query": {"pages": {"1": page(1), "2": page(2, info=False)}}},
            {"batchcomplete": "", "continue": {"gcmcontinue": "file|next", "continue": "gcmcontinue||"},
             "query": {"pages": {"1": page(1, info=False), "2": page(2)}}},
        ]
        urls = []

        def get(url):
            urls.append(url)
            return json.dumps(replies[len(urls) - 1]).encode()

        with mock.patch.object(fetch_testset, "COMMONS", {"k": ["Cat"]}), \
                mock.patch.object(fetch_testset, "get", get), mock.patch.object(fetch_testset.time, "sleep"):
            found = fetch_testset.commons("k")
        self.assertEqual(sorted(r["id"] for r in found), ["1", "2"])
        self.assertEqual(len(urls), 2)
        self.assertEqual(urllib.parse.parse_qs(urllib.parse.urlparse(urls[1]).query)["iicontinue"], ["2|x"])


if __name__ == "__main__":
    unittest.main()
