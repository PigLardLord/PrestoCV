#!/usr/bin/env python3
"""Makes the scans of the import's synthetic corpus (#167) into PrestoCVCore/Tests/ImportFixtures/scans.

A scan is a PDF whose pages are images only, with no text layer: each page of a fixture PDF of the corpus, drawn at
150 dots per inch in shades of grey and saved as a JPEG inside the PDF. So a scan states the fields of the fixture it
was drawn from, and imports to them. Beside them: a blurred copy of the Italian scan, as a shaken phone takes it, and a
blank sheet, which has no text (`noText`). The blurred copy is a degraded scan: it checks that such a scan still imports
(`read`), into a CV with a name and nothing invented, though some of its words come out wrong; its fields are not
compared with the PDF's (#677). `index.json` lists them with what each must give.

Run it from the repository's root: python3 Tools/ImportFixtures/scans.py. It needs Poppler's pdftoppm and Pillow. The
recorded layouts (`*.layout.json`) are what Apple's text recognition read from these PDFs: they are recorded on a Mac,
not made here. Every person in the corpus is invented; never put a real CV here.
"""

import io
import json
import os
import subprocess
import sys
import tempfile
import time

from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "PrestoCVCore", "Tests", "ImportFixtures")
OUT = os.path.join(ROOT, "scans")
DPI = 150
QUALITY = 60
# How far the blurred copy spreads each dot, in dots: enough that the recognizer misreads words, so that the import of a
# degraded scan is checked. At 3 it still reads most words, a few of them wrong
BLUR = 3.5

# The scan's name, its language, and the fixture of the corpus it is drawn from
SCANS = [
    ("it-marco", "it", "it-marco/wordpdf"),
    ("en-emily", "en", "en-emily/linkedin"),
    ("de-jonas", "de", "de-jonas/wordpdf"),
    ("es-javier", "es", "es-javier/wordpdf"),
    ("fr-thomas", "fr", "fr-thomas/wordpdf"),
    ("pt-joao", "pt", "pt-joao/wordpdf"),
    # A Europass, the form an Italian CV is most often scanned in: each label and its value are two lines to Vision
    ("it-giulia-europass", "it", "it-giulia/europasspdf"),
]


def pages(pdf):
    """The pages of a PDF drawn as grey images."""
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(["pdftoppm", "-r", str(DPI), "-gray", "-png", pdf, os.path.join(folder, "page")], check=True)
        names = sorted(name for name in os.listdir(folder) if name.endswith(".png"))
        return [Image.open(os.path.join(folder, name)).convert("L") for name in names]


def write(name, images):
    """A PDF of the images, one per page, each a JPEG at the scan's resolution: no text layer."""
    buffer = io.BytesIO()
    # A fixed date keeps the bytes the same from one run to the next
    made = time.strptime("2026-12-07", "%Y-%m-%d")
    images[0].save(buffer, "PDF", save_all=True, append_images=images[1:], resolution=DPI, quality=QUALITY,
                   creationDate=made, modDate=made, producer="PrestoCV synthetic corpus")
    with open(os.path.join(OUT, f"{name}.pdf"), "wb") as handle:
        handle.write(buffer.getvalue())


def entry(name, language, outcome, expected=None):
    item = {"id": f"scans/{name}", "language": language, "pdf": f"scans/{name}.pdf", "layout": f"scans/{name}.layout.json",
            "outcome": outcome}
    if expected:
        item["expected"] = f"{expected}.expected.json"
    return item


def main():
    if subprocess.run(["which", "pdftoppm"], capture_output=True).returncode != 0:
        sys.exit("pdftoppm is missing: install Poppler")
    os.makedirs(OUT, exist_ok=True)
    index = []
    for name, language, source in SCANS:
        images = pages(os.path.join(ROOT, f"{source}.pdf"))
        write(name, images)
        index.append(entry(name, language, "cv", source))
        if name == "it-marco":
            write("it-marco-blurred", [image.filter(ImageFilter.GaussianBlur(BLUR)) for image in images])
            write("blank", [Image.new("L", images[0].size, 250)])
    index += [entry("it-marco-blurred", "it", "read"), entry("blank", "it", "noText")]
    with open(os.path.join(OUT, "index.json"), "w", encoding="utf-8") as handle:
        json.dump(index, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    print(f"{len(index)} scans in {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
