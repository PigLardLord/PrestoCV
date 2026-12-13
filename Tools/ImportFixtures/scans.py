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
import random
import subprocess
import sys
import tempfile
import time

from PIL import Image, ImageChops, ImageFilter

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

# The scans of the section headings (#678), each drawn from a fixture as a scanner or a phone takes it: the headings of
# the rail CVs stand in a narrow column beside their sections, a few points off their first lines, and a recognizer reads
# them in one line with those lines. In the German CV and the LinkedIn sidebar scanned askew, the recognizer gives a
# heading and the line above it heights that would join them ("Beruflicher Werdegang" to the summary, "Top Skills" to
# the contact); the English CV in one column is read whole either way. `scanner`: 150 dots per inch, a light blur and a
# slight skew. `camera`: 200 dots per inch, light that falls off across the page, grain and a stronger JPEG. `tail`: the
# last section of the page moved onto a second page, which holds that one row. `plain`: as the scans above.
HEADING_SCANS = [
    ("en-james-rail", "en", "en-james/railpdf", "scanner"),
    ("de-jonas-rail", "de", "de-jonas/railpdf", "scanner"),
    ("fr-thomas-rail-camera", "fr", "fr-thomas/railpdf", "camera"),
    ("it-marco-rail-camera", "it", "it-marco/railpdf", "camera"),
    ("en-james-rail-tail", "en", "en-james/railpdf", "tail"),
    ("de-jonas-scanner", "de", "de-jonas/wordpdf", "scanner"),
    ("fr-camille-linkedin", "fr", "fr-camille/linkedin", "scanner"),
    ("en-james-scan", "en", "en-james/wordpdf", "plain"),
]
# Three scans that the probe of #678 drew from the fixtures as a scanner takes a page on grey paper: 150 dots per inch,
# a blur of 0.6 dots, a skew of up to 1.5 degrees, a JPEG at 60. In two the recognizer gave a line a box much taller than
# its text, reaching into the line beside it (#687): in the German CV a job's first bullet reaches its dates above it, in
# the LinkedIn one a line of the summary reaches two skills of the sidebar. In the Italian rail CV it read no word of the
# heading over the jobs, which then follow the summary's sentence in its section (#688). The probe's drawing is not kept,
# and what the recognizer reads turns on every dot of a page: so these PDFs stay as the probe drew them, and are only
# listed here.
KEPT_SCANS = [
    ("de-jonas-paper", "de", "de-jonas/wordpdf"),
    ("fr-camille-paper", "fr", "fr-camille/linkedin"),
    ("it-marco-rail-paper", "it", "it-marco/railpdf"),
]
CAMERA_DPI = 200
CAMERA_QUALITY = 65
# The scanner's blur, in dots, and its skew, in degrees
SCANNER_BLUR = 0.8
SKEW = 0.5
# How dark the far side of a phone's photo falls, as a share of the light, and how far the grain moves a dot's grey
FALL_OFF = 0.22
GRAIN = 6
# Where the last section of the English rail CV starts and ends on its page, in points: its heading, "Interests", stands
# at 425.8
TAIL = (420, 445)


def pages(pdf, dpi=DPI):
    """The pages of a PDF drawn as grey images."""
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(["pdftoppm", "-r", str(dpi), "-gray", "-png", pdf, os.path.join(folder, "page")], check=True)
        names = sorted(name for name in os.listdir(folder) if name.endswith(".png"))
        return [Image.open(os.path.join(folder, name)).convert("L") for name in names]


def write(name, images, dpi=DPI, quality=QUALITY):
    """A PDF of the images, one per page, each a JPEG at the scan's resolution: no text layer."""
    buffer = io.BytesIO()
    # A fixed date keeps the bytes the same from one run to the next
    made = time.strptime("2026-12-07", "%Y-%m-%d")
    images[0].save(buffer, "PDF", save_all=True, append_images=images[1:], resolution=dpi, quality=quality,
                   creationDate=made, modDate=made, producer="PrestoCV synthetic corpus")
    with open(os.path.join(OUT, f"{name}.pdf"), "wb") as handle:
        handle.write(buffer.getvalue())


def scanner(image):
    """A page as a flatbed scanner takes it: slightly soft and slightly askew."""
    return image.filter(ImageFilter.GaussianBlur(SCANNER_BLUR)).rotate(SKEW, resample=Image.Resampling.BICUBIC, fillcolor=255)


def camera(image, seed):
    """A page as a phone takes it: the light falls off across the page, and a grain, the same on every run, moves each
    dot's grey a little."""
    light = Image.linear_gradient("L").rotate(90).resize(image.size).point(lambda v: 255 - round(v * FALL_OFF))
    lit = ImageChops.multiply(image, light)
    grain = Image.frombytes("L", image.size, random.Random(seed).randbytes(image.size[0] * image.size[1]))
    grain = grain.point(lambda v: v * 2 * GRAIN // 255)
    return ImageChops.add(lit, grain, 1.0, -GRAIN)


def tail(images, dpi):
    """The page with its last section moved onto a page of its own, an inch from its top: a short last page."""
    top, bottom = (round(points * dpi / 72) for points in TAIL)
    page = images[0].copy()
    band = page.crop((0, top, page.size[0], bottom))
    page.paste(255, (0, top, page.size[0], bottom))
    last = Image.new("L", page.size, 255)
    last.paste(band, (0, dpi))
    return [page, last]


def heading_scan(name, source, how):
    """Draws a scan of the section headings and returns the PDF's images."""
    dpi = CAMERA_DPI if how == "camera" else DPI
    images = pages(os.path.join(ROOT, f"{source}.pdf"), dpi)
    if how == "scanner":
        images = [scanner(image) for image in images]
    elif how == "camera":
        images = [camera(image, f"{name}-{index}") for index, image in enumerate(images)]
    elif how == "tail":
        images = tail(images, dpi)
    write(name, images, dpi, CAMERA_QUALITY if how == "camera" else QUALITY)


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
    for name, language, source, how in HEADING_SCANS:
        heading_scan(name, source, how)
        index.append(entry(name, language, "cv", source))
    for name, language, source in KEPT_SCANS:
        if not os.path.exists(os.path.join(OUT, f"{name}.pdf")):
            sys.exit(f"scans/{name}.pdf is missing: it is kept as the probe of #678 drew it, and never drawn here")
        index.append(entry(name, language, "cv", source))
    with open(os.path.join(OUT, "index.json"), "w", encoding="utf-8") as handle:
        json.dump(index, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    print(f"{len(index)} scans in {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
