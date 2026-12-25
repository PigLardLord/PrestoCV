# Product vision

**PrestoCV writes your CV with you, fast, and never puts anything in it you did not say or confirm.**

This page states what PrestoCV is for, the principles every change follows, how it pays for itself, and the order of the releases. The tickets of epic #190 and the ADRs refer to it. When a decision changes it, the decision updates this page in the same pull request.

## For whom

Most people write their CV on a computer, and they find it slow and boring. PrestoCV is for people who need a good CV today, starting with those the market serves badly:

- **Job seekers in Germany and Italy who work in care, retail, hospitality, the trades, or are looking for a first job.** Their CVs are short, but the expected skills, licences and certificates are specific to each job and each country.
- **New arrivals.** They have to write a CV in a language and to conventions that are not their own (Lebenslauf, Italian CV).
- **Technical profiles who want speed.** They know their stack, and they want the CV written and adapted to each job ad in minutes.

## How it works

1. The person says who they are, for example "iOS developer, 10 years": in a free text, by scanning a document, or by answering the coach's questions, in writing or by voice.
2. PrestoCV proposes what such a person most likely knows and did: skills and technologies, and for each employer the likely responsibilities.
3. The person confirms or rejects each proposal.
4. A finished CV appears.
5. The person adapts it to a job ad.

This is the target. Version 1 offers a blank CV, an example, or, on devices with Apple Intelligence, a draft written from the person's own description. v1.1 moves the app to its new code, with no AI draft. v1.2 brings the written chat with the coach and, for the first trades, a whole CV of the trade filled with the person's answers: steps 1 to 4 for those trades. It also brings the app's texts in the Portuguese of Portugal and the Spanish of Spain. v1.2.x also fills it from a free text. The proposals for every trade, scanning a document, adapting the CV to a job ad (step 5) and the coach's own voice come later. See [Releases](#releases).

## Principles

1. **Propose, never invent.** AI and data may suggest; only what the person wrote or confirmed enters the CV. Every fact keeps its origin. [ADR 0023](../architecture/adr/0023-ground-the-ai-draft-in-the-description.md) enforces this for the v1 AI draft.
2. **The core is free for everyone, forever.** Writing, saving, the examples, the CVs of each trade, the suggestions and the PDF are free. There is no account and no ads, and nothing in this list is ever behind a payment.
3. **Private by default.** Everything works on the device. Nothing leaves it without the person's explicit consent.
4. **Open source.** The code is under Apache-2.0. The name and the icon are protected as trademarks.
5. **European.** Six languages, the ESCO classification, and local conventions such as the German Lebenslauf and the Italian CV.
6. **Honest store listing.** AI is described as what it is and where it runs.
7. **Scale with use, pay with revenue.** PrestoCV must keep working, and keep its costs covered, if many people start using it at once.
   - **No fixed costs before revenue.** Until the app earns money, it runs on free tiers: the device, static hosting, and the free build minutes of the Apple Developer Program.
   - **Every cost grows only with use that pays for it.** A model call in the cloud happens only for a person who holds a pass, or who uses their own key.
   - **Content that is the same for everyone is static,** served from a static host or a CDN, so a thousand times more people cost almost nothing more. This covers the skill packs, the support and privacy pages, and the examples.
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
| **v1.2** | The written chat with the coach, and whole CVs of 20 trades in 7 markets (the summary, the lines of each job and the skills), written in advance and filled with the person's answers, which the person confirms, offline on every device. The app's texts also in the Portuguese of Portugal and the Spanish of Spain. | None: the CVs ship inside the app. | One run of the pipeline writes them, within a budget the maintainer approves. |
| **v1.2.x** | A free text, split by the on-device model under the CV's headings, which the person confirms; its facts, picked by the model and checked by code, fill the same CVs, and the person confirms each one. | None | None |
| **Later** | First a guided start with ESCO skill suggestions that the person confirms, for every trade, offline on every device, from a free text or a scanned document. Then experience suggestions and tailoring to a job ad, on Apple's models (on the device and Private Cloud Compute), and the coach's voice, on the device. | None: the skill packs are static files, regenerated in batches and synced in the background. | Hosting is free. Generating the packs is a one-off batch, repeated only for packs whose inputs changed. |
| **v2** | The cloud tier: employer lookup, job-market demand, stronger models. | A stateless, autoscaling backend with device attestation and quotas. | It grows with paid use only. |

## Sources

- The maintainer's decisions of 2026-10-16, 2026-10-17 and 2026-10-18, of 2026-11-06 on the ways in, of 2026-11-18 and 2026-11-19 on the whole CVs of each trade, of 2026-11-28 on the order of v1.1 and v1.2, of 2026-11-29 on the texts of Portugal and Spain ([ADR 0036](../architecture/adr/0036-build-the-draft-from-prepared-lines-of-each-trade.md)), and of 2026-12-19 and 2026-12-25 on the business model (#197).
- The product review of 2026-10-16.
- The market analysis of 2026-10-17.
- The analysis of 2026-12-18 and 2026-12-19 of what comparable apps earn and of the rules on fees for job seekers.
- The ESCO spike (#229).
