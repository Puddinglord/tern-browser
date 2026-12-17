# Browse for Me on iPhone and iPad

**The original proposal.** What was built differs: it is on by default, writes plain text a part at a time, suggests searches instead of taking follow-up questions, and has no passage view yet. See Browse for Me in [SPEC.md](../SPEC.md) and [DESIGN.md](../DESIGN.md).

[Open the interactive prototype](browse-for-me.html) locally in a browser. It uses fictional sources, runs offline and simulates the timing. Tern no longer uses Private Cloud Compute (PCC) for this.

## Decision

Build the first version around Apple's on-device Foundation Models. Tern visits public results and keeps a small record of the passages it reads. A local model selects evidence and writes a short, cited answer. The reader can check a passage or ask a follow-up without losing the answer. Ordinary search stays one tap away.

**On device describes the AI.** The chosen search engine receives the query, and sites receive normal page requests, including requests for subresources. Search suggestions follow the existing preference. No Tern server, third-party AI, API key or separate model download. No automatic switch to a cloud model. Leave page summaries and their existing engine preference independent.

Apple documents [model availability by OS and hardware](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models) and [guided generation, tools and splitting a task across sessions](https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models). Design for a 4,096-token session on iOS 26. Measure actual capacity at runtime on newer systems. Treat answer quality, device heat and latency as questions for hardware trials.

## One answer, one sheet

1. **Enter.** In Settings → Experimental, explain “Your search engine and the pages Tern reads receive web requests. Apple Intelligence writes the answer on this device.” Default off. With it on, show Browse for Me beside eligible text searches. Return still searches normally. No action for an address, empty text or a private search. Never start research while typing.
2. **Read.** Keep the question pinned above a horizontal row of source cards. Show the actual stage and completed count, e.g. “Read 2 of 4”. Each card gets a title and domain as soon as known. Mark skipped pages. Offer Stop and View Search Results throughout. Show no predicted percentages, minimum wait or invented activity.
3. **Answer.** Lead with one or two sentences with tappable citations. Add up to three useful details. For a comparison use aligned rows, for a procedure use ordered steps, otherwise use short paragraphs. Only render a section with supporting evidence. Put conflicting claims side by side with dates where available. Never infer missing values or declare a winner without evidence.
4. **Verify.** Tap a reference or source to reveal the exact passage, full title, domain and Open Page action. A source opens in a regular tab. Preserve the answer and scroll position in the originating window while that research session is active. Going back restores them. Copy Answer includes numbered links. Sharing always requires an explicit action.
5. **Continue.** Keep a compact “Ask about these sources” field above the bottom inset. Offer at most two relevant follow-ups. Reuse the evidence already in memory. If it cannot answer, propose a specific editable search and require a tap to send it. Preserve the original question, with Back between answers. Keep at most three turns and one active run per window.
6. **Leave.** A close button or downward drag cancels work and drops evidence, answers and follow-ups. Clear on window closure, clearing browsing data or disabling the setting. Do not sync, index, log, add hidden reads to history or persist the sheet as a tab. A page explicitly opened by the reader follows normal tab rules.

## The smallest useful agent

Tern owns navigation and budgets. The model gets a bounded choice of passages. A plain Swift coordinator can implement this on iOS 26 with guided generation. Apple's [tool calling](https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling) is an optional extension for reading another passage, subject to the same limits.

| Stage | Contract and starting limits |
| --- | --- |
| Search | Use the original query once with the configured engine. Parse at most five distinct organic results via SearchResults.js. Preserve rank, strip duplicates after redirects and prefer independent domains. No generated query goes out without explicit approval. |
| Fetch | Reuse HiddenPage and Article.extract in isolated, nonpersistent WebKit views with content blocking. Two concurrent loads at most, eight seconds per load. Start with three candidates. Use the remaining two if coverage is thin. Release each view on completion. |
| Select | Split readable text at paragraph boundaries. Give each passage an opaque ID. Rank by query terms, title and heading overlap, keeping paragraph order and source diversity. Pass short excerpts to a fresh session. Select up to two relevant passage IDs per source or abstain. |
| Check gaps | If a comparison is missing a side or sources conflict, allow one extra round choosing from unused candidate IDs or adjacent passages. Stop after five pages, one extra round, six model calls total or 30 seconds elapsed, whichever comes first. No open-ended agent loop. |
| Compose | In a fresh session supply only the question, requested format and selected passages. Generate typed claims with evidence IDs. Tern derives all labels, links, quoted text and citation numbers from its own records. Show complete validated claims as they arrive. |
| Follow up | Start a fresh session with the new question, the original question and only relevant passages. Reapply context and time limits. No web access until a new search is confirmed. |

**Budget per generation.** Read the model's context size. On a 4,096-token model reserve 1,024 tokens for instructions, schema, question and safety margin and 768 for output. Allow at most 2,304 for evidence. Subtract prompt overhead beyond the reserve. Use [token counting where available](https://developer.apple.com/documentation/Updates/FoundationModels), otherwise start conservatively, especially for non-Latin text. On overflow drop the lowest-ranked passage and retry once within the same budget. Never silently truncate the question. If it alone is too long, offer Edit Search.

**Data contract.** A Source holds a stable ID, rank, final public URL, title and load state. An Evidence record holds a passage ID, source ID and verbatim text range in the extracted article. A Claim holds plain text and one or more passage IDs. An Answer holds a layout choice, lead claims, optional rows and suggested questions. Treat page text as untrusted input. The model may request only known IDs, never issue network calls, execute page instructions, send forms or act on accounts. Exclude local destinations, credentials, downloads and non-web schemes, including redirects. Use no signed-in browser state, extensions, private tabs or stored history.

**Citation rule.** Freeze numbering in original search order after failed and duplicate pages drop out. Every factual sentence and comparison cell needs evidence. Reject unknown IDs, empty passages, model-generated URLs and unsupported numbers. For a failed check, show the actual excerpt or omit the claim. An ID match establishes provenance only. Human review must test whether the text really supports each claim.

## Failure states

| Situation | What the reader sees |
| --- | --- |
| Model unavailable or disabled, unsupported language or private mode | Omit the action. Recheck on foreground and at invocation. If availability changes mid-run, keep the question and offer regular search. |
| Engine markup changed, consent wall, challenge or no usable links | “Tern couldn’t read these results.” Show regular results for the same query. Never bypass the wall. Check engine terms and compatibility before enabling each provider. |
| One useful page | Label “From one page” and show the cited finding. Omit comparisons requiring missing evidence. |
| No support or conflicting information | Say what could not be established. Keep inspectable excerpts and show both sources for a disagreement. |
| Offline, time limit, system busy or refusal | Keep completed sources, stop generation and offer an applicable action such as Retry or View Search Results. Never send the request to PCC as a fallback. |
| Stop, close or superseding request | Cancel child tasks and model work, call stopLoading and resume pending continuations once. Ignore late callbacks by run ID. Stop keeps readable sources. Close clears the session. |

## Delivery and release checks

1. **Local baseline.** Replace the PCC gate in BrowseForMe.isAvailable with an on-device capability check. Recheck SearchView and SettingsView. Keep the existing switch off by default. Move retrieval behind an injectable reader, replace unstructured reader tasks with cancellable child tasks, and separate evidence selection from synthesis. Keep the current PCC path out of local requests, including in entitled builds.
2. **Answer experience.** Replace free-form SummaryText in BrowseForMeView with typed sections, a source inspector and accessible inline references. Store the live session in BrowserState for navigation. Add copy with sources and local follow-ups. Validate in light and dark, Dynamic Type, VoiceOver, Reduce Motion, narrow windows and iPad.
3. **Agent experiment.** Measure the one-round evidence check against the fixed pipeline using the same queries. Keep it only if it improves supported answers without missing the latency budget. Defer richer cloud answers to a separate opt-in decision.

Use fixture search HTML, stub readers, a fake model and a clock for deterministic tests. Cover reordered completions, missing middle sources, duplicate redirects, fabricated references, malicious page instructions, unsupported locale, overflow, cancellation at each stage and offline follow-ups. Assert zero cloud calls, no hidden history entries and zero new page requests on local follow-ups.

Before enabling beyond experiments, run at least 30 questions across factual lookups, comparisons, disagreements, long multilingual pages and unanswerable queries on a 4K-context device and a newer device. Record cold and warm timings locally. Starting targets are a first usable source within 5 seconds and a median answer within 15 seconds on a stable connection. Require all references to open the correct passage and at least 95% of factual claims to be supported on manual review. Inspect peak WebKit memory, energy and thermal behavior across ten consecutive searches. These proposed targets still need hardware validation.
