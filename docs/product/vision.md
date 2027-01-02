# Product vision

**PrestoCV writes your CV with you, fast, and never puts anything in it you did not say or confirm.**

This page states what PrestoCV is for, the principles every change follows, how it pays for itself, and the order of the releases. The tickets of epic #190 and the ADRs refer to it. When a decision changes it, the decision updates this page in the same pull request.

## For whom

Most people write their CV on a computer, and they find it slow and boring. PrestoCV is for people who need a good CV today, starting with those the market serves badly:

- **Job seekers in Germany and Italy who work in care, retail, hospitality, the trades, or are looking for a first job.** Their CVs are short, but the expected skills, licences and certificates are specific to each job and each country.
- **New arrivals.** They have to write a CV in a language and to conventions that are not their own (Lebenslauf, Italian CV).
- **Technical profiles who want speed.** They know their stack, and they want the CV written and adapted to each job ad in minutes.

## How it works

1. The coach asks the person who they are and what they did, one question at a time, and the person answers in their own words, in writing or by voice; or they scan a document they already have.
2. PrestoCV sets each answer in its place in the CV, word for word, and offers the ready lines of the person's trade: what such a person most likely knows and did.
3. The person ticks the lines that are true for them and edits them. Where a model runs on the device, it proposes corrections of what they wrote, beside their text. The app composes a profile from what they said; where Apple's cloud model is available, and only when the person asks and agrees, that model proposes a rewritten one.
4. A finished CV appears, in the person's own words, except a rewritten profile that they accepted. On request the device translates it into another language, and the person confirms the translation.
5. The person adapts it to a job ad.

This is the target ([ADR 0047](../architecture/adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)). Version 1 offers a blank CV, an example, or, on devices with Apple Intelligence, a draft written from the person's own description. v1.1 moves the app to its new code, with no AI draft. v1.2 brings the written chat with the coach and the ready lines of each trade: steps 1 to 4, without the scan, the voice and the translation. After v1.2 the phrases of the profile and of the jobs become examples to copy and change, and only skills are ticked ([ADR 0053](../architecture/adr/0053-let-the-trade-phrases-guide-the-writing-instead-of-entering-the-cv.md)). Where the device has the on-device model, it also proposes corrections of what the person wrote. It also brings the app's texts in the Portuguese of Portugal and the Spanish of Spain. The translation follows as soon as its checks on a device pass, and the rewritten profile once the conditions of [ADR 0049](../architecture/adr/0049-let-a-cloud-model-propose-the-profile-when-the-person-asks.md) are met. Scanning a document, adapting the CV to a job ad (step 5) and the coach's own voice come later. See [Releases](#releases).

## Principles

1. **Propose, never invent.** AI and data may suggest; only what the person wrote or confirmed enters the CV. Every fact keeps its origin. [ADR 0023](../architecture/adr/0023-ground-the-ai-draft-in-the-description.md) enforces this for the v1 AI draft.
2. **The core is free for everyone, forever.** Writing, saving, the examples, the ready lines of each trade, the suggestions and the PDF are free. There is no account and no ads, and nothing in this list is ever behind a payment.
3. **Private by default.** Everything works on the device. Nothing leaves it without the person's explicit consent. What the app downloads is public content that is the same for everyone, such as the ready lines of a country: a download carries nothing the person wrote and no identifier, and its host sees only what any website's host sees.
4. **Open source.** The code is under Apache-2.0. The name and the icon are protected as trademarks.
5. **European.** Six languages, with the Spanish of Spain and the Portuguese of Portugal beside those of Latin America and Brazil, the ESCO classification, and local conventions such as the German Lebenslauf and the Italian CV.
6. **Honest store listing.** AI is described as what it is and where it runs.
7. **Scale with use, pay with revenue.** PrestoCV must keep working, and keep its costs covered, if many people start using it at once.
   - **No fixed costs before revenue.** Until the app earns money, it runs on free tiers: the device, static hosting, and the free build minutes of the Apple Developer Program.
   - **Every cost grows only with use that pays for it.** A model call in the cloud happens only for a person who holds a pass, or who uses their own key. One case costs the project nothing and needs neither: the profile that Apple's cloud model rewrites when the person asks and has agreed to send its text to Apple ([ADR 0049](../architecture/adr/0049-let-a-cloud-model-propose-the-profile-when-the-person-asks.md)).
   - **Content that is the same for everyone is static,** served from a static host or a CDN, so a thousand times more people cost almost nothing more. This covers the phrase bank, the support and privacy pages, and the examples.
   - **A server, when one is needed, is stateless and scales automatically, down to zero.** It protects itself with device attestation, per-device quotas and rate limits. Nothing in it needs a person to scale it by hand.
   - **Every backend decision states its scaling and cost.** An ADR for a backend component says how it scales, what it costs with no users, 1,000 users and 100,000 users, and what limits it when the money runs out.

## Business

PrestoCV is a side project run by one maintainer, with little investment. It has to be a serious, reliable product, and in time to cover its own costs. It is not meant to earn its maintainer a salary.

People take out a CV only while they look for work, often when money is short. PrestoCV never makes them pay for the need itself: a price exists only for a service that costs money to run and is worth it.

- **Everything that runs on the device is free.** That is the core of principle 2, and also the tools for applying as they arrive: the CV put in order for a job ad, the letter, one PDF with both, reminders, and the preparation for the interview.
- **One thing may be sold later: a pass of 30 or 60 days** for advanced features that use a paid model in the cloud.
  - It lasts as long as a job search does, and never renews by itself.
  - It comes only when such a feature exists and is worth its price. None does today.
  - Its price covers the model and server costs it causes, with a margin for refunds.
- **No other price.** There is no subscription that renews, and no unlock for a tool that runs on the device.
- **Bring your own key.** Technical users can use their own key for free. It unlocks nothing that is sold.
- **A tip jar.** It unlocks nothing.
- **No fee for finding a job.** People pay only for tools they use themselves. PrestoCV does not:
  - choose job offers for them;
  - send their CVs to employers it chose;
  - take money from employers.

  In most of its markets that would be placement, which job seekers may not be charged for.
- **Success is measured in people helped,** as far as it shows without tracking: installs and ratings. Revenue matters for the costs of running and developing PrestoCV.
- **Measured without tracking, decided at fixed dates.** The figures are those App Store Connect gives: installs, the share of people who buy, revenue per install and refunds. At dates fixed in advance, the maintainer decides whether to go on, change course or stop.

## Releases

| Release | What it brings | Server | Running cost |
|---|---|---|---|
| **v1** | Today's app, made right. | None | None |
| **v1.1** | Today's app redesigned on its new code, with the tip jar and no AI draft. | None | None |
| **v1.2** | The written chat with the coach: the person writes the CV in their own words, guided by its questions, and ticks ready lines from the phrase bank, which holds every trade of the open sources and curated lines for the trades people ask for most, on every device, offline once a country's lines are on it. The corrections that the on-device model proposes beside the person's text, where the device has one, checked against the system's spelling dictionary. The app's texts also in the Portuguese of Portugal and the Spanish of Spain. | None: the app carries a first set of lines and fetches the rest of a country's bank, and its updates, as static files from our site ([ADR 0048](../architecture/adr/0048-update-the-phrase-bank-from-our-own-site.md)). | None per person. Translating and curating the bank's lines are runs within a budget the maintainer approves. |
| **v1.2.x** | As soon as its checks on a device pass, in v1.2 itself if they pass in time: the CV in another language, translated on the device, which the person confirms. On the same terms, once its measurement passes, Apple grants the access and the marking of generated text is settled: the profile rewritten by Apple's cloud model, when the person asks; its text goes to Apple. | None of ours | None |
| **Later** | The start from a scanned document, tailoring to a job ad, and the coach's voice, on the device. | None | None |
| **v2** | The cloud tier: employer lookup, job-market demand, stronger models than the one that rewrites the profile. | A stateless, autoscaling backend with device attestation and quotas. | It grows with paid use only. |

## Sources

- The maintainer's decisions of 2026-10-16, 2026-10-17 and 2026-10-18, of 2026-11-06 on the ways in, of 2026-11-28 on the order of v1.1 and v1.2 and of 2026-11-29 on the texts of Portugal and Spain ([ADR 0036](../architecture/adr/0036-build-the-draft-from-prepared-lines-of-each-trade.md), whose releases ADR 0047 keeps), of 2026-12-19 and 2026-12-25 on the business model (#197), and of 2026-12-27 on the person writing the CV and on the phrase bank ([ADR 0047](../architecture/adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md), [ADR 0048](../architecture/adr/0048-update-the-phrase-bank-from-our-own-site.md)). The decisions of 2026-12-28 and 2026-12-29 on the profile ([ADR 0049](../architecture/adr/0049-let-a-cloud-model-propose-the-profile-when-the-person-asks.md)). Those of 2026-12-27 replace the decisions of 2026-11-18 and 2026-11-19 on the whole CVs of each trade and, of the ways in of 2026-11-06, the free text that a model splits.
- The product review of 2026-10-16.
- The market analysis of 2026-10-17.
- The analysis of 2026-12-18 and 2026-12-19 of what comparable apps earn and of the rules on fees for job seekers.
- The ESCO spike (#229).
