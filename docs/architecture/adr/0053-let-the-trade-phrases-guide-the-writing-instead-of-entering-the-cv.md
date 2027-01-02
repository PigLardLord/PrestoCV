# 0053. Let the trade phrases guide the writing instead of entering the CV

- **Status:** Accepted (by the owner, 2027-01-02)
- **Date:** 2027-01-02
- **Related:** [ADR 0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md) (changed by this one for the profile and the jobs' descriptions), [ADR 0048](0048-update-the-phrase-bank-from-our-own-site.md), [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md), issues #720, #1070

## Context

- **Today.** A phrase the person ticks becomes the last line of the profile or of a job's description. Only an identical line or sentence is noticed.
- **The owner (2027-01-01 and 02).** The phrases were meant to guide a writer. Put in the CV as they are, with no check of what is written already or of the order, they make a poor CV, and the same one for everybody.
- **A trial (2027-01-01).** Four invented Italian people, counted by hand by whoever wrote the CVs: 25 things said twice with today's app, 7 in a version written with the phrases as a guide. A strong model wrote that version. A person who writes with the examples alone, as decided here, was not tried.

## Decision

- **A phrase for the profile or for a duty is an example to read.** It stands beside the text the person writes, on the page of a job and under the coach's open questions, and on the page of the phrases. A tap copies it, so that the person pastes it where they want and changes it. No tap puts it in the CV.
- **Skills are names.** They are still ticked, and enter the CV as today.
- **Only curated lines are shown as examples.** The open layer describes a trade and is not a model of a CV line. With no curated line there is no section, and nothing explains it. A line that needs a value the app does not know, or a qualification the person did not say they hold, is no example.
- **Code points out a few things, and changes nothing:**
  - a line left equal to an example;
  - a second, different number of years in the profile;
  - the trade's name twice in the profile;
  - a line that says what another line of the same text says.

  It shows one note at a time, once the person stops writing; the first one only once they leave the field, since a phrase just pasted is still equal to its example. The person can dismiss a note, and it comes back only if that text changes. When unsure, code says nothing.
- **A CV already made does not change.** Phrases confirmed before stay, as the person's text, with their records, and the notes apply to them too. A phrase that waits for a value keeps its place on the page of the phrases, where the person completes it or lets it go, and keeps the export's notice. No stored format changes.

### What changes in ADR 0047

- **The phrase bank:** the person no longer ticks and edits lines for the profile and the duties. For skills they still do.
- **The three kinds of content:** in a new CV, "proposed" content from the bank is a skill.

### What stays

- The coach's questions, and the answers word for word.
- The correction and the translation, with their gates.
- ADR 0048: how the bank is published and trusted.

## Consequences

- **Easier.** Two people of one trade no longer share whole sentences. It needs no model, no network and no consent.
- **Harder.**
  - A person who writes little gets a shorter CV than with ticks; how much shorter is not measured.
  - A trade with only open lines has no duties to take any more.
  - The profile composed from the coach's answers finds no ticked line in a new CV.
  - The rule that finds a line said twice found 7 repetitions of 25 in a quick try, and needs its own check in each language.
- **Cost.** None per person, and none for the project.
- **Checks.**
  - A tap on a phrase of the profile or of a duty fills the clipboard and leaves the CV as it was.
  - A CV made with version 1.2 opens and saves unchanged, records included.
  - Table-driven tests of each note, with the cases where it must stay silent: an age, a date, equal numbers, a short line.
- **Order.** First the examples that a tap copies, with the curated lines that exist. Then the examples in the coach and the notes.

## Alternatives considered

- **Keep the tick and add the notes.** The smallest change, but the same sentences stay in everybody's CV.
- **Open a phrase as a line to edit.** Less effort for the person, but many would leave it as it is. The owner chose copy and paste (2027-01-02): the person decides where it goes, and changes it.
