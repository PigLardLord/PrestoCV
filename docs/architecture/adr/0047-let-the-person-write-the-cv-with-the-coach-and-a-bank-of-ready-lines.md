# 0047. Let the person write the CV, with the coach's questions and a bank of ready lines

- **Status:** Accepted (by the owner, 2026-12-27)
- **Date:** 2026-12-27
- **Related:** [ADR 0049](0049-let-a-cloud-model-propose-the-profile-when-the-person-asks.md) (changes this one for the profile alone), [ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md) (superseded by this one), [ADR 0048](0048-update-the-phrase-bank-from-our-own-site.md) (how the bank reaches the app), [ADR 0023](0023-ground-the-ai-draft-in-the-description.md), [ADR 0026](0026-keep-the-core-portable-to-android.md), [ADR 0027](0027-import-a-cv-from-its-text-with-rules.md), [ADR 0028](0028-check-each-personal-claim-of-the-ai-draft-again.md), [ADR 0031](0031-let-the-ai-draft-write-around-the-facts.md), [ADR 0033](0033-change-the-legacy-app-only-to-fix-the-published-version.md), [ADR 0034](0034-read-a-text-that-is-already-a-cv-with-the-import.md), [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md), ADR 0035 (proposed in #502), the [vision](../../product/vision.md), epic #192, issues #196, #205, #206, #207, #208, #229, #230, #253, #272, #507, #718, #719, #720, #818, #820, #853, #866, #868, #874, #927, #928

## Context

- **What ADR 0036 decided.** Code builds the draft from content prepared in advance: a whole CV of each trade, written by a strong model and filled with the coach's answers (v1.2: 20 trades in 7 markets, 140 CVs). Later the on-device model was to split a free text, extract its facts, fit the lines to the person's words and correct the person's text into the language of a CV, and Apple's Private Cloud Compute was to write with the person's consent.
- **What exists.** On `main`: the coach's ports and the CV that its answers make, word for word (#874); the proposed lines, which print only once the person confirms them; the origin of each value; the form of a trade's CV with its checks and its tool (#866). No form is bundled yet: the approved list is empty. Sixteen Italian forms passed their blind panels (#507, #927); the rest of the 140 are not written or not approved.
- **The owner's review (2026-12-27)** of two reports, on making CVs with no running cost and on the duty to mark text that a model generates. The owner refused both ways that were left:
  - **Prepared CVs at scale.** A great many lines are needed before the CVs of one trade stop reading as copies of each other, and a model would still write them, in bulk.
  - **A writer in the cloud for everyone.** Each draft costs money, which a free app does not pass on to the person.

  The owner chose a third way: the coach guides the person with targeted questions and the person writes the CV; a model only corrects the errors, polishes a little and, when the person asks, translates; ready lines come from open databases that exist already, collected and translated, behind an interface of ours that grows without an app release.
- **The AI Act.** Article 50(2) of Regulation (EU) 2024/1689 has the provider of a system that generates text mark its output as artificially generated, in a machine-readable format; it exempts a system that assists standard editing or does not substantially alter its input. The Commission's guidelines ([C/2026/6005](https://publications.europa.eu/resource/oj/C_202606005), 12 November 2026, "non-binding"), points 90 to 92:
  - exempt, among their examples: "Grammar correction and spellchecking, linguistic and minor stylistic polishing that do not change the substance, meaning, style or messaging of text, AI-generated translations of text";
  - to be marked, among their examples: "AI-generated summaries of text; paraphrasing or rewriting text that changes style, structure and meaning beyond mere grammatical and minor stylistic correction".

  The project's reading, which is research and not legal advice: a model that writes or rewrites CV text while the person uses the app brings the mark; correction, light polish and translation do not; lines written beforehand through a model interface by a program of ours are doubtful. The owner decided (2026-12-27) to put these points to the Commission's AI Act Service Desk.
- **The writing trial (2026-12-27).** Four invented people of two trades, in Italian, each with the answers a coach would collect; three models wrote a whole CV from them, 24 calls in two rounds, 0.40 US dollars in all. Counted by one reader against the answers, over the four drafts of the second round:

  | Model | Facts added | Facts changed | Facts lost | Cost of a draft |
  |---|---|---|---|---|
  | A strong model | 0 | 0 | 0 | about 5 US cents |
  | A cheap open model | 0 | 2 | 4 | about 0.03 US cents |
  | Another cheap open model | 3 | 0 | 7 | about 0.03 US cents |

  Not measured: a native reader's judgement of the Italian, other languages, and correction alone.
- **What other CV builders do** (their pages, read on 2026-12-27). They keep a library of ready lines per job title; the person looks the job up, picks lines and edits them. The lines are written by their own writers or with AI, and none publishes its library under an open licence. The method can be followed; the lines cannot be copied.
- **The open sources** (licences read on 2026-12-26 and 2026-12-27):

  | Source | Licence | Languages | What it holds |
  |---|---|---|---|
  | ESCO 1.2.1 | CC BY 4.0 | every language of the app | 3,039 occupations with their skills |
  | O*NET 31.1 | CC BY 4.0 | English | 18,838 task statements |
  | ROME 4.0 | Licence Ouverte 2.0 | French | 17,193 know-how statements |
  | National Careers Service job profiles (United Kingdom) | Open Government Licence 3.0 | English | the tasks of each job profile |
  | National Occupational Classification 2021 (Canada) | Open Government Licence – Canada | English, French | the main duties of each unit group |

  - Italian, German, Spanish and Portuguese are native only in ESCO; the rest reaches them by translation.
  - Not usable: BERUFENET (exclusive rights), Italy's Atlante del lavoro (CC BY-NC 4.0), Lightcast Open Skills (non-profit use only).
  - #229: a person kept 43% of the raw ESCO items as CV suggestions, and 97% of the items a strong model wrote from ESCO. The lines of O*NET, of the Canadian classification and of the British profiles were never judged as CV lines.
- **The device** (Apple's pages, read on 2026-12-27, but for the last point):
  - the on-device model exists only on devices with Apple Intelligence, about 40 to 50% of the iPhones in Europe that can install the app (an estimate of low confidence);
  - the system translates on the device on every device that runs the app, for the pairs it reports as available; a Mac with macOS 27.0.1 reports Italian to the Portuguese of Portugal, and no iPhone was asked;
  - elsewhere the system only checks spelling, and it only suggests.
- **The probe of correction and translation (2026-12-27),** on a Mac with Apple Intelligence, never on an iPhone: 24 Italian answers of the trial's four invented people, read by one reader.
  - Asked only to correct, the model changed 5 answers of 24, all rightly, and no fact; it left some small errors, such as a sentence that starts in lower case.
  - Asked also for the style of a CV, it changed facts: "inglese scolastico" (English learnt at school) became the teaching of English, and "un po' di spagnolo" lost its "a little".
  - The system's translation into English, German, French and Spanish kept every number, some written as words. It translated an employer's name in three of the four languages, and turned a forklift into a trolley in English and into a truck in German.
- **What ADR 0036's probes found about correction** ([its evidence appendix](evidence/0036-build-the-draft-from-prepared-lines-of-each-trade.md)): given only the person's note on a job, the on-device model made 6 good corrections of 12, 5 partial and 1 bad; one corrected summary of 9 lost the person's years of experience; the spell checker applied by itself changed "swiftui" to "swift".

## Decision

- **The person writes the CV.** The coach asks targeted questions, one at a time, about each section and each job; the person answers in their own words; code sets each answer word for word in the field it belongs to. No model writes a line of the CV, and no model writes or chooses a question: the questions are written in code and in the app's string catalog.
- **The CV holds three kinds of content,** as before:
  - **The person's own:** their answers and what they type in the editor.
  - **Proposed:** a line of the phrase bank, a correction or a translation. It enters the CV only when the person confirms it, and the person can edit it before and after.
  - **To complete:** a gap in a line, which waits for the person's value. A line with a gap prints only once it is confirmed and every gap is answered; a placeholder is never printed.

  Before the export the app lists what is not confirmed. The export does not wait for it, and what is not confirmed is not printed.
- **Every value keeps its origin:** written, answered, accepted from the bank (with the line's id and its source), accepted as a correction, accepted as a translation, or imported. An origin that the stored CV does not have yet is added by the pull request that needs it, under [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema).
- **The phrase bank holds the ready lines,** per occupation and market, in two layers:
  - **The open layer:** every occupation of the open sources above, with their skills, tasks and duties as the sources publish them, in the source's own text where it has the market's language and in a machine translation, marked as one, where it has not. Each line keeps its source, and the app shows the credit each licence asks. The lines made from one entry of a source have the same id in every market.
  - **The curated layer:** lines for the trades people ask for most, written in the market's language as lines of a CV, by a person or with a model, under the checks below. It starts from the lines of the sixteen Italian forms that passed their panels.
  - **No fact in a line:** no employer, name, date, number, certificate or licence. The legal qualifications and licences of a trade stay yes/no questions, never lines; a yes is the person's own answer. Where the bank marks a trade as regulated in a market, its lines are offered after the person's yes to its qualification (#853).
  - **The person looks their trade up** by its names and other names, on the device with no request (#207), sees its lines by section, ticks the ones that are true for them and edits them. The app offers the curated lines first. A curated line keeps the wordings of its form, and code picks the one a CV shows from the CV's identifier, so two people do not read the same list; no model picks.
  - **Open data.** The bank is published in the public data repository. Each source's lines keep their source's licence and credit; the lines written for the bank, and the collection, are under CC BY 4.0.
  - [ADR 0048](0048-update-the-phrase-bank-from-our-own-site.md) says how the bank reaches the app and how its updates are trusted.
- **A model only corrects, and only as a proposal.**
  - **Where the on-device model is available,** it corrects the text of one field at a time: spelling, grammar, punctuation, and a light polish that keeps the person's words, meaning and style. The request holds only that text and its language.
  - **It does not change the style.** It does not move a sentence out of the first person, turn it into a noun phrase or change its register: the coach's tips and the bank's lines show how a CV line is written. The Service Desk's answer may widen this, by a new decision.
  - **Code keeps a correction only if** it holds each number, number word and name of the person's text, adds none, is in the person's language and keeps every word: a word the dictionary has may change only as short closed lists say, one it does not have only into the dictionary's first spelling, when it offers none as near, and no comma goes or moves. When in doubt, and after a failure, a refusal or the deadline, the person's text stays as written.
  - **The app shows the correction beside the person's text.** The person accepts it, edits it or keeps their own; the text as written stays saved with the CV. When the person then rewrites a decided text in the editor, the decision leaves "Already reviewed", and the older original goes with it. Nothing is applied by itself.
  - **Without the on-device model** the app offers the system's spell checker, which only suggests, and the bank's lines. It calls no model elsewhere.
  - **The model does nothing else.** It fits no line of the bank to the person's words, chooses no line and no occupation, gives no kind to a sentence, and extracts no fact from a free text.
  - **The system's own tools in a text field** (the keyboard's dictation, the writing tools a person starts themselves) are the person's, under their own settings; the app adds nothing to them.
- **The system translates, on request and on the device.** The person may ask for their CV in another language: the result is a new CV, in which each translated text is a proposal beside its original. Code copies names, employers, places, dates and contacts unchanged, and keeps a translated text only if it holds each number of its original, in digits or in words, and each name the CV holds that its original has. The app asks the person to read each translation, since a wrong word for a tool or a trade passes these checks. A confirmed line of the bank takes the text of the line with its id in the target market, where the device has that market's file and the file has the line; otherwise it is translated like the person's own text. The app offers only the pairs the system reports as available, and says so when a pair is missing.
- **Nothing the person writes leaves the device in the free app.** The free app calls no model in the cloud, Apple's Private Cloud Compute included (#253). The only network request of its own is the download of the bank's public files, which carries nothing the person wrote and no identifier ([ADR 0048](0048-update-the-phrase-bank-from-our-own-site.md)).
- **A cloud model comes only with the paid pass** of the [vision](../../product/vision.md), later and by its own decision record. It may then correct for the devices without the on-device model, or write. It runs only for a person who holds a pass and gave their consent, which says where the text goes. A text that a model writes there carries the mark the AI Act asks; how an exported file carries it is decided there, after the Service Desk's answer.
- **What the app and its listing say** (principle 6 of the vision): what a model does and where it runs. They do not promise that a CV passes screening systems, and they do not say that the ready lines are written only by people. No text that a reader cannot see is put in an exported file.
- **What ends with ADR 0036:**
  - the whole CV of a trade that code fills, and the forms still to write; the sixteen that passed give their lines to the bank;
  - the split of a free text into kinds, the extraction of its facts, the fitting of lines and the choices by the on-device model;
  - the correction into the language of a CV;
  - Private Cloud Compute in the free app;
  - the regeneration of packs by a strong model on a schedule: the bank grows by the publications of ADR 0048.
- **What stays:**
  - the interview in the portable core, with the chat and the screens as two views of it (#272, [ADR 0026](0026-keep-the-core-portable-to-android.md)), and the coach's questions asked one at a time (#719);
  - the proposed lines and their confirmation, whose model is on `main` ([ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md)) and whose screens are #720;
  - the import of a text that is already a CV and of a scan ([ADR 0034](0034-read-a-text-that-is-already-a-cv-with-the-import.md), [ADR 0027](0027-import-a-cv-from-its-text-with-rules.md));
  - the coach's own voice, on the device and later, under the gate ADR 0036 set for it: a probe with recorded voices of people, in the six languages, gets every number and year right and turns no answer around;
  - [ADR 0031](0031-let-the-ai-draft-write-around-the-facts.md) as the rule of the v1 draft in the legacy app ([ADR 0033](0033-change-the-legacy-app-only-to-fix-the-published-version.md));
  - ADR 0035 (proposed in #502): what it lets a draft infer, the typical duties, tools and skills of a trade, is offered by the bank and enters the CV only by the person's tick.
- **The gates.** Each part ships only once its gate has passed; after two rounds of fixes that do not pass, the approach is thought over again instead of tried a third time.
  - **The correction:** on an iPhone, on new invented texts set aside and fingerprinted before the run, in each language of the release, code keeps no correction that adds, changes or loses a fact. The probe also reports the errors left and the seconds a field takes.
  - **The translation:** on an iPhone, in each pair the release offers, no translated CV changes a name, a date, a number or a contact.
  - **The curated lines and the coach's questions:** the pipeline's checks (no fact, no address, no repeated line, a source and a licence on every line), then a blind panel of simulated readers of each language, on two model families. Every report of a panel says that no person who hires has read the lines: the owner decided against a paid reader (2026-12-27).
  - **The machine translation of the open layer:** a sample of each language read the same way, with its figures in the report.
  - **Until the Service Desk answers,** no curated line is written in bulk by a program of ours through a model interface.
- **The releases follow the [vision](../../product/vision.md).**
  - **v1.2:** the coach's written chat, the person's own text, the phrase bank with its updates, and the system's spell checker; the app's texts in the Portuguese of Portugal and the Spanish of Spain, as decided on 2026-11-29.
  - **In v1.2 or the first release after their gates pass:** the correction by the on-device model, and the translation.
  - **Later:** the coach's voice; then, with the pass, a model in the cloud.
- **Targets.** The pull requests that change the targets of the coach and of the trade forms, or add those of the bank, update `modules.md` in the same pull request. This record changes no code.

## Consequences

- **Easier.**
  - The CV is the person's own text, so two people of one trade do not get the same CV. On the project's reading (Context) that text, its correction and its translation need no mark of the AI Act. Curated lines written with a model are the open point, one of those the owner puts to the Service Desk: until it answers, none is written in bulk by a program of ours through a model interface.
  - No model cost and no cloud call in the free app; the same help on every device, offline once a country's lines are on it, apart from the correction.
  - Every trade of the open sources has lines from the first day, instead of 20 trades.
  - A CV in another language for people who arrive in a new country, with no cost.
- **Harder.**
  - The app no longer hands over a ready CV from a few answers, which was the owner's goal of 2026-11-06. A person who writes little gets a thin CV, so the coach's questions and tips, and the bank's lines, carry the quality. Whether people write enough is not measured.
  - A raw line of the open layer reads like the description of a trade, not like a line of a CV (#229: 43% kept), and a machine translation adds its own errors. The curated layer covers few trades at first.
  - The correction helps only the devices that have the on-device model, and it leaves the style alone.
  - The forms, their conditions and their tool were built for whole CVs: the code pull requests rework them into the bank, and the work on the coach that was stopped on 2026-12-26 is planned again.
  - No person who hires reads the lines before they ship.
- **Cost** (principle 7 of the vision).
  - The free app: no cost per person. The bank's hosting is in ADR 0048.
  - The open layer: the data is free. Its translation runs offline, or through a paid interface within a budget the owner approves for that run, after a pilot on two occupations shows its cost.
  - The curated layer: each paid run needs a budget the owner approves for it; none starts by a schedule.
  - The pass, when it comes: the trial's strong model cost about 5 US cents a CV, about 5,000 US dollars for 100,000 CVs, which its price has to cover.
- **Checks.**
  - A test that every answer reaches the CV word for word, and that the text as written stays saved when a correction or a translation is accepted.
  - A test that the export prints only the person's own and confirmed values, never a placeholder or an open proposal.
  - A table-driven test of the check of a correction: a lost or added number, number word or name, another language, and a word lost, added or put in place of another each keep the person's text, and so do a failure, a refusal and the deadline.
  - A source check that only the adapter of the bank's site names a network client, and a test that the correction's request holds only the field's text and its language.
  - A test that a ticked line stores its id and source, and that an edited line stays the person's.
  - A test that a legal qualification is never a line of the bank, and that the lines of a trade the bank marks as regulated wait for its yes.
  - A test that the translation copies names, dates and contacts unchanged, drops a translated text that lost a number or a name, and offers no pair the system does not report.
  - The pipeline's checks before each publication, and the panels' reports with their sentence on who read the lines.
- **Follow-ups.** The tickets of the coach, the forms and the developer CVs (#507, #718, #719, #720, #818, #820, #853, #866, #927, #928) and of the packs (#205, #206, #208, #230) are rewritten or closed against this record; #253 moves to the pass; #868 follows ADR 0048. The store listing and the privacy texts change in the release that ships each part.

## Alternatives considered

- **Keep ADR 0036: whole CVs of each trade, written in advance.** The owner refused it: over a hundred forms still to write for v1.2 and far more for every trade, CVs of one trade that read alike, and bulk writing by a model whose duty to mark is doubtful.
- **A writer in the cloud for everyone.** In the trial only the strong model kept every fact, at about 5 US cents a CV, and the cheap ones added, changed or lost facts. A free app cannot pay it per person (principle 7), and the text would carry the mark. It may come with the pass.
- **Let the on-device model write the CV** (ADR 0031's way). The owner found its drafts thin, the probes of ADR 0036 show that it adds claims, and a text it writes raises the same question of marking.
- **Private Cloud Compute as the writer, with consent.** It runs only on devices with Apple Intelligence and under a daily quota, and what it writes is generated text. The owner decided that a model only corrects.
- **A cloud model in the free app for the devices without the on-device model.** It brings a bill per use, a consent step and a third party that reads the person's text. It may come with the pass.
- **Correct into the language of a CV now.** A rewrite that changes the style is among the guidelines' examples to be marked; it waits for the Service Desk's answer.
- **Apply corrections by themselves.** The spell checker alone changed "swiftui" to "swift"; the person's eye stays the last check.
- **Only the open layer.** A person kept 43% of the raw ESCO items.
- **Only curated lines, for every trade.** It is ADR 0036's bulk writing under another name, with its cost and its doubt.
- **Copy the lines of other builders, or collect lines from real CVs.** Their libraries are not under an open licence, and real CVs are other people's personal data.
- **A paid reader who hires, for the lines.** The owner decided against it (2026-12-27); the reports say who read the lines.
- **A line in the exported file that a reader cannot see,** naming the app. It would put in the CV words the person neither wrote nor confirmed (principle 1). A visible line that the person chooses is a possible later feature.
