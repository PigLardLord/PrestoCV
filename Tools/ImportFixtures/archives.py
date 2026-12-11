#!/usr/bin/env python3
"""Makes the LinkedIn data archives of the import's synthetic corpus (#166) into PrestoCVCore/Tests/ImportFixtures/archives.

- `archive-linkedin.zip`: the six files the import reads, in LinkedIn's columns, of an invented person (Emily Carter of
  `en-emily`), beside a file the import never reads (`Connections.csv`). Each file is deflated, as LinkedIn's are.
- `archive-foreign.zip`: a ZIP with none of LinkedIn's files: the import says it is not LinkedIn's.
- `archive-damaged.zip`: the first half of `archive-linkedin.zip`, as a download cut short: the import cannot read it.

`LinkedInArchiveCorpusTests` (PrestoCVImportingTests) checks what each gives on Linux, and a Debug build carries them for
the UI tests' stand-in of the picker of files (`-PrestoCVNextArchive`). Run it from the repository's root:
python3 Tools/ImportFixtures/archives.py. The entries carry a fixed date, so the same text gives the same entries. Every
person, address and number here is invented; never put a real export here.
"""

import io
import os
import zipfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "PrestoCVCore", "Tests", "ImportFixtures")
OUT = os.path.join(ROOT, "archives")
DATE = (2026, 12, 1, 9, 0, 0)

# LinkedIn's files as an export holds them, with columns the import never reads (the address, the birth date, the
# activities) filled, so that a test sees they stay out of the draft, and the licence number, which it offers to copy
LINKEDIN = [
    ("Profile.csv",
     "First Name,Last Name,Maiden Name,Address,Birth Date,Headline,Summary,Industry,Zip Code,Geo Location,"
     "Twitter Handles,Websites,Instant Messengers\r\n"
     'Emily,Carter,,"1 Example Street, Invented Town",Jan 1 1990,Marketing Manager,"Marketing manager with nine '
     'years of experience in retail and consumer brands, focused on clear campaigns and measurable results.",'
     'Marketing Services,EX1 0AA,"Manchester, United Kingdom",,,\r\n'),
    ("Positions.csv",
     "Company Name,Title,Description,Location,Started On,Finished On\r\n"
     'Acme Retail Ltd,Marketing Manager,"Led the seasonal campaigns of the brand.\nGrew the newsletter to 40,000 '
     'readers.","Manchester, United Kingdom",Feb 2020,\r\n'
     'Example Brands plc,Marketing Executive,Planned the launches of three product lines.,"Leeds, United Kingdom",'
     "May 2016,Jan 2020\r\n"),
    ("Education.csv",
     "School Name,Start Date,End Date,Notes,Degree Name,Activities\r\n"
     "University of Leeds,2012,2015,,BA in Marketing,Student radio\r\n"),
    ("Skills.csv", "Name\r\nBrand strategy\r\nGoogle Analytics\r\nCopywriting\r\n"),
    ("Languages.csv",
     "Name,Proficiency\r\nEnglish,Native or bilingual proficiency\r\nFrench,Limited working proficiency\r\n"),
    ("Certifications.csv",
     "Name,Url,Authority,Started On,Finished On,License Number\r\n"
     "Google Analytics Certification,https://example.com/certificates/0001,Example Academy,Mar 2021,,EX-0001\r\n"),
    ("Connections.csv",
     "First Name,Last Name,URL,Email Address,Company,Position,Connected On\r\n"
     "Tobias,Renn,https://example.com/in/tobias-renn,tobias.renn@example.org,Example Works,Engineer,01 Dec 2025\r\n"),
]

FOREIGN = [
    ("notes.txt", "Shopping: bread, milk, apples.\n"),
    ("photos/holiday.txt", "A photo would be here.\n"),
]


def archive(files):
    """The bytes of a ZIP of `files` (name, text), each entry deflated with the fixed date."""
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w") as zip_file:
        for name, text in files:
            entry = zipfile.ZipInfo(name, date_time=DATE)
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = 0o644 << 16
            zip_file.writestr(entry, text.encode("utf-8"))
    return data.getvalue()


def main():
    os.makedirs(OUT, exist_ok=True)
    linkedin = archive(LINKEDIN)
    outputs = {
        "archive-linkedin.zip": linkedin,
        "archive-foreign.zip": archive(FOREIGN),
        "archive-damaged.zip": linkedin[: len(linkedin) // 2],
    }
    for name, data in outputs.items():
        with open(os.path.join(OUT, name), "wb") as file:
            file.write(data)
        print(f"{name}: {len(data)} bytes")


if __name__ == "__main__":
    main()
