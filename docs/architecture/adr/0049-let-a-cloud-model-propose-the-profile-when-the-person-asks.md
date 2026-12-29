# 0049. Let a cloud model propose the profile, when the person asks

- **Status:** Accepted (by the owner, 2026-12-29)
- **Date:** 2026-12-28
- **Related:** [ADR 0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md) (changed by this one for the profile alone), [ADR 0026](0026-keep-the-core-portable-to-android.md), [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0048](0048-update-the-phrase-bank-from-our-own-site.md), the [vision](../../product/vision.md), issues #253, #718, #719, #720

## Context

- **What ADR 0047 decided (2026-12-27).** The person writes the CV; a model only corrects, on the device; the free app calls no model in the cloud, Apple's Private Cloud Compute included.
- **The owner's choice (2026-12-28).** The owner tried the coach in a trial on the web and asked for the professional profile too («Voglio anche il profilo»: "I want the profile too"). Shown a profile that code composes beside one that a model rewrites, they chose the second («Voglio quello dell'IA»: "I want the AI's one"). The model in that trial was not Apple's. The owner chose what the person gets; which model writes it, and every rule below, was the project's proposal, which the owner accepted on 2026-12-29.
- **Why the profile.** The ticked lines and the answers give separate sentences: «18 anni di esperienza in cantieri edili.», «Muratura, intonaci e posa di pavimenti.». A profile reads as one short paragraph.
- **The on-device model fails at it (probe of 2026-12-28).** On a Mac with Apple Intelligence, never on an iPhone; six invented people, in Italian, set aside before the run; read twice, by separate readers:

  | Job | Texts | Result |
  |---|---|---|
  | Join the sentences of the profile | 6 | 3 with a fact changed, 1 refused by the safety filter |
  | Correct the person's text (ADR 0047) | 18 | 13 right, 2 with a small error left, 2 with a broken word, 1 refused |

  In a profile, "a little" was lost from what a person said of their computer skills. In a correction, "Poto siepi" (I prune hedges) became "Posso siepi" (I can hedges). The probe's check by code let both pass.
- **Apple's Private Cloud Compute** (Apple's pages, read on 2026-12-26):
  - Apps can call a larger model on Apple's servers, with no cost to the developer and no key or account of ours.
  - It needs OS 27, a device with Apple Intelligence and a network connection. ADR 0047 puts the devices with Apple Intelligence at about 40 to 50% of the iPhones in Europe that can install the app, an estimate of low confidence; those that also run iOS 27 are fewer.
  - It needs the App Store Small Business Program, fewer than 2 million first-time downloads, and an entitlement that Apple grants on request. Past those limits the developer has six months to move to something else.
  - Each device has a daily limit. Apple does not publish it, may change it, and offers no paid increase in the EU or the United Kingdom. All third-party apps are one category of that limit, so on our reading another app can use it up.
  - Apple states that the data is used only to answer the request, is not stored and is not accessible to Apple. It may collect the size and the duration of a request and the features used, without the content. Since June 2026 part of the service runs on Google Cloud hardware ([Apple's security blog](https://security.apple.com/blog/expanding-pcc/)); Apple announced the same guarantees for it, to be reached in steps, and we did not check that they are complete. Only the largest of its server models runs there ([Apple's research page](https://machinelearning.apple.com/research/introducing-third-generation-of-apple-foundation-models)); Apple does not say which model answers an app like ours. We found no statement of the country where a request is processed.
  - Apple's terms of use for its models forbid wrong outputs and unsupervised decisions that affect a person's rights in areas such as employment. On our reading a text that the person reads and confirms is within them; an invented claim in a CV is what they aim at.
- **What nobody has shown.** No report was found of an answer on an iPhone in the EU or the United Kingdom since iOS 27.3; the nearest is a Mac in Germany, with at least 20 calls and no error. No measurement was found of how the model writes a CV in the app's languages.
- **The AI Act.** A model that joins and rewrites the profile generates text. The project's reading, which is research and not legal advice:
  - It is outside the exemption for correction that ADR 0047 relies on, so Article 50(2) of Regulation (EU) 2024/1689 asks the provider of the system to mark the text as generated, in a machine-readable format.
  - The Code of Practice, which is voluntary, expects a watermark in free-form text over 200 tokens. How that counts the short passages of one document is not clear.
  - Apple's pages name no mark in the text its model writes, and the framework gives the app no control over the choice of words, which a watermark needs. The app can put metadata in the file it exports. Plain metadata alone is probably not enough: the guidelines (C/2026/6005) accept it only for closed physical products, and they also ask for a way to detect the mark. The Code, which we know from summaries, expects signed and time-stamped metadata in a file.
  - The question was sent to the Commission's AI Act Service Desk on 2026-12-28. There is no answer yet.

## Decision

- **One exception to ADR 0047: a model may write the profile.** Only the profile (the CV's summary), only when the person taps for it, and only as a proposal beside their own text. Everything else in ADR 0047 stands: no model writes another section or a question, and none chooses a line or an occupation. For the profile alone, and under the rules below, these clauses of ADR 0047 change:
  - "No model writes a line of the CV" and "A model only corrects";
  - "Nothing the person writes leaves the device in the free app", which calls no model in the cloud;
  - "A cloud model comes only with the paid pass";
  - the content that is "proposed" gains two kinds, a profile composed by code and a profile written by a model, each with its own origin.
- **Code composes a profile for everyone, with no model.** It joins, in a fixed order, the profile lines the person ticked, their years, the qualities they picked and their goal. It works on every device, offline, and adds no word that is not in a line, an answer or a fixed text of the app. It is a proposal too, and it is what a person gets:
  - where the cloud model is not available;
  - when they do not agree to send their text;
  - after a refusal, a failure, the deadline or the daily limit;
  - when the check below drops the model's text.

  When a request ends without one, or Apple Intelligence is turned off, the app says in a few plain words why there is no rewritten profile. A device that cannot have Apple Intelligence shows no action and no explanation: nobody should feel their CV is worth less for it (the owner's choice, 2026-12-29). It does not send the person to buy a higher limit.
- **Private Cloud Compute is the candidate, not yet the choice.** It becomes the choice only by passing the gate below. Another cloud model needs a new decision: it would bring a cost for each use, and another company that reads the text.
- **The person agrees before anything leaves the device.**
  - Before the first request a system alert asks. It says that Apple Intelligence, Apple's artificial intelligence, rewrites the profile over the internet, that it may use Google's machines, and that Apple states it does not keep the text. Nothing is sent before a yes, and a no records nothing.
  - One tap from the alert, and in the settings, a page gives the rest: what is sent and what is not, that Apple may record the size and time of a request, that the country is not known to us, how to take the yes back, and the advice to remove first a sentence on health, family or belief.
  - The yes is asked once. The text that goes is the profile the person reads in their CV, right above the action; the app does not show it again before each request. A change of what is sent, or of where it goes, asks again.
  - The owner chose this short form on 2026-12-29, over a list of the sentences before every request: it was too much detail for most people. Apple's App Review Guidelines (5.1.2(i), read on that day) ask for a clear disclosure and an explicit permission, not for a list.
  - The person can take the yes back in the settings. A no costs them only the rewritten profile.
  - Every request starts with a tap on an action that names Apple Intelligence.
- **What is sent:** the sentences of the profile, the trade's name, the years, the qualities, the goal and the language. The name, the contacts, the employers, the schools and the dates are not sent as fields. A person may have typed one of them inside a sentence, so the app leaves out a sentence that holds the person's name, a contact, an employer or a school of their CV. After the check, the app puts each of these sentences back in the new profile, word for word, so nothing of the person's is lost. With nothing left to send, there is no request.
- **Code checks the model's text before showing it.** It keeps the text only if it:
  - holds each number of the sentences sent, in digits or in words, and adds none;
  - adds no name, and no qualification, licence, tool or language of the bank's lists that the sentences do not hold;
  - keeps each word that limits a claim, such as "not", "a little" or "basic", from a list for each language;
  - is in the CV's language, and within a length that the gate sets.

  This does not catch every changed fact: the app shows the person's own text and the new one, with the changed words marked, and asks the person to read it.
- **Nothing is applied by itself.** The person accepts the profile, edits it or keeps their own text, which stays saved. An accepted profile keeps its origin, written by a model, after an edit, a correction and a translation too, also in the new CV that a translation makes. The pull request that builds it adds that origin to the stored CV, under [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema).
- **The notice and the mark.** Where it shows the text, the app says that a model wrote it. How the exported file carries the mark is open. The rewritten profile does not ship until the Service Desk has answered, or the owner has recorded a decision on another basis, and the export does what that asks. The composed profile does not wait.
- **Sensitive data is open too.** A profile may speak of health or belief, for which European law asks for an explicit consent. Whether the alert is enough for that has not been checked. The rewritten profile does not ship until it has.
- **The on-device model does not write the profile.** Its place in ADR 0047, the correction, stays under that record's own gate.
- **The log** records that a request was made, how it ended and how long it took, never its text ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md)).
- **The gate.** Before the model part is built, a measurement on new invented people, set aside and fingerprinted before the run, in each language of the release:
  - no profile that the check keeps adds, changes or loses a fact;
  - readers who do not know which is which prefer it to the composed profile; if they do not, it is not worth sending a person's text for it;
  - the report gives the refusals, the seconds, what the check dropped, and how many requests passed before the limit.

  The number of people and the share of readers who must prefer it are fixed before the run. Before it ships, the same holds on an iPhone in the EU. Apple can change its model at any time, so the measurement is repeated before each release of the app that carries the feature; a release that fails it goes out without the rewritten profile. After two rounds of fixes that do not pass, the approach is thought over again.
- **The release.** The rewritten profile is planned for v1.2. It is there if the entitlement, the gate and the mark are settled in time; if not, v1.2 ships the composed profile and the rewritten one follows.
- **Targets.** The composed profile is pure code of the portable core. The request goes through a port, and only an adapter for Apple platforms names Apple's framework. The pull requests that build them update `modules.md`. This record changes no code.

## Consequences

- **Easier.** Everyone gets a profile that reads as one text; where the model is available, a person who wants it can get a better written one.
- **Harder.**
  - "Nothing you write leaves the device" stops being true for a person who agrees. The privacy policy, the store listing and the notes for App Review change in the release that ships it, and the app's privacy details are checked then.
  - A name that the app does not recognise inside a sentence goes to Apple without the person having seen it in a list first.
  - People without Apple Intelligence or iOS 27 do not get it, and the app must not make their CV look second best.
  - The duty to mark generated text comes back into the free app, and the project has no sure way to meet it.
  - Apple decides the limit, the terms and the model, and can change each. The composed profile is all the app can promise.
- **Cost** (principle 7 of the vision). Nothing for the project with no users, 1,000 or 100,000, under Apple's terms. The limit counts per device, so many people at once do not use up one another's. Past 2 million first-time downloads the feature ends or needs a new decision.
- **The [vision](../../product/vision.md) changes in the same pull request.** Principle 7 allowed a model call in the cloud only for a person who holds a pass or uses their own key; it gains this case, which costs the project nothing and which the person agreed to. "How it works", the row of v1.2 and the row of v2 say where a model writes, and that the text goes to Apple.
- **Checks.**
  - Tests of the composed profile: each trade of the bank, no line, no years, 0 years, one year, no goal; and no word from outside the lines, the answers and the app's fixed texts.
  - A test that no request starts without the yes and a tap, that a yes taken back stops the next one, and that a change of what is sent or where asks again.
  - A test of what a request holds, from a CV with every field filled, and with the name, a contact, an employer and a school typed inside a sentence; and that each sentence left out is in the new profile, unchanged.
  - A table-driven test of the check: a number lost, added or changed, a name added, a qualification or a tool added, a limiting word lost, another language, a text too long.
  - A test that each way a request can end without a kept text leaves the composed profile.
  - A test that the origin "written by a model" survives an edit, a correction and a translation.
  - A source check that only the adapter names Apple's server model.
- **Steps only the owner can take:** the Small Business Program, the request for the entitlement, and a decision on the mark if the Service Desk does not settle it.

## Alternatives considered

- **Only the composed profile.** No text leaves the device, there is nothing to mark, and it is the same for everyone. The owner saw both and chose the model's. It stays as what everyone can get, and as the answer if the gate or the mark fails.
- **The on-device model.** Nothing leaves the device, but it changed facts in three profiles of six.
- **A paid cloud model for everyone.** In the trial of ADR 0047 only the strong model kept every fact, at about 5 US cents for a CV. A free app cannot pay that for each person, and another company would read the text.
- **A paid cloud model, with the pass.** ADR 0047 keeps it for later. The profile belongs to every CV, and writing the CV is free.
- **Rewrite the whole CV.** The owner asked for the profile. Each further section is more text that leaves the device, more facts at risk and more text to mark.
- **Send the text without asking, since Apple states it is not stored.** Principle 3 of the vision asks for the person's explicit consent.
- **Show the exact text before every request, with sentences to take out.** This record asked for it at first. The person sees more, but the owner found it too much for most people, and no rule we found asks for it.
- **Ship it first and add the mark later.** On the project's reading, the duty holds from the first file with such a text.
