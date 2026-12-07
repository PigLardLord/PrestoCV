# LinkedIn's data archive: what the import reads

A member can ask LinkedIn for a copy of their data, and gets a ZIP archive of CSV files (#166). The import reads a few
of those files into a draft. This page lists what it reads: each file, its columns and the field each column fills.
`LinkedInColumns` is the same list in code, and the reader reads a column only through it. `LinkedInColumnsTests` fails
when the two lists differ, or when the reader reads a column this page does not name.

- A file not listed here is never read. A listed file the archive does not hold is no error.
- A header names its column ignoring case and spaces: `Company Name`, `company name` and `CompanyName` are one column.
- A column not listed here is never read: its cells are not in the draft, nor in the text not imported.
- A file without one of its required columns places none of its rows: their cells become text not imported.
- A cell past the last column of the header becomes text not imported.
- A row of Positions.csv or Education.csv with a value in any column it reads is a position or a study, even with
  neither an employer nor a role (or no school): nothing is lost silently, and the draft's review list flags it.
- The headers are LinkedIn's as a public parser of real exports gives them. No real export's header lines have been
  checked yet; when one differs, this page and `LinkedInColumns` change together.

The CSV rules: a UTF-8 byte order mark is skipped; a line ends at LF, CRLF or CR; a quoted cell may hold commas and
line breaks, and a doubled quote in it is a quote; a blank row is skipped; a cell that looks like a formula stays text.
A file that is not UTF-8, or whose quote never closes, is not read at all.

The bounds of one file (`CSVLimits.standard`): 2,000,000 bytes, 5,000 rows (the header included), 100 columns, 10,000
characters in a cell, and 10,000 lines of text for all its cells together, each line of a cell counting one. A file over
a bound is refused, and nothing of it is read. A row counts as a line and a column as a cell of the import's limits
(`LimitReached`).

## Profile.csv

The first row only: LinkedIn writes one. Every other column of the file is never read, among them Address, Birth Date,
Zip Code, Twitter Handles, Websites and Instant Messengers.

| Column | Field | What it fills |
|---|---|---|
| First Name | `firstName` | The name: the first name, then the last. |
| Last Name | `lastName` | The name, after the first name. |
| Headline | `headline` | The professional title. |
| Summary | `summary` | The summary. |
| Geo Location | `location` | The person's place. |

## Positions.csv

One row for each job, in the order of the file.

| Column | Field | What it fills |
|---|---|---|
| Company Name | `employer` | The employer. Required. |
| Title | `role` | The role. Required. |
| Location | `location` | Where the job was. |
| Description | `details` | The job's details: each line of the cell is one. |
| Started On | `start` | The start of the period: a month and a year, such as `Mar 2021`, or a year alone. |
| Finished On | `end` | The end of the period, in the same forms. Empty: the person still holds the job. |

A date the reader does not know, a year outside 1900 to 2200, or an end before the start gives no period: the date
cells become text not imported, and the job is marked to check.

## Education.csv

One row for each study, in the order of the file.

| Column | Field | What it fills |
|---|---|---|
| School Name | `school` | The school. Required. |
| Degree Name | `degree` | The degree. |
| Notes | `details` | The study's details: each line of the cell is one. |
| Start Date | `start` | The start of the period, in the forms of Positions.csv. |
| End Date | `end` | The end of the period. Empty: the person still studies. |

Dates read as in Positions.csv. Activities, and every other column, are never read.
