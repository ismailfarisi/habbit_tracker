# What should the coach remember?

A past statement, a confirmed preference and a logged event answer different questions. A person who wrote “I want to wake at 5” has described an intention. Only wake logs tell us when they checked in. The coach should be able to say it lacks evidence.

## Research decisions

| Evidence | Application in Daily Ibadah | Limit |
| --- | --- | --- |
| Google's [Generative Agents](https://research.google/pubs/generative-agents-interactive-simulacra-of-human-behavior/) separates experience, retrieval and reflection. [ReasoningBank](https://research.google/blog/reasoningbank-enabling-agents-to-learn-from-experience/) distills and consolidates experience. | Keep selected original statements. Extract candidate fields from first-person messages on the phone. Count repeated mentions and show the evidence for each. | Lessons from simulated agents and web tasks cannot establish facts about an individual. Counts measure mentions, including possible repeats in one chat. |
| Microsoft Research's [GraphRAG](https://arxiv.org/abs/2404.16130) constructs entity communities and summaries for corpus-wide questions. [NVIDIA Auto-Ontology](https://developer.nvidia.com/blog/ground-agents-in-business-context-with-nvidia-auto-ontology) maps concepts and calculations to source data. | Traverse existing goal links to habits and tasks, then read check-ins by date. Apply access before summarizing. Recompute on demand to reflect corrections. | No LLM graph extraction, community detection or graph database. The domain already supplies typed links. |
| OpenAI's [LifeVal](https://cdn.openai.com/pdf/lifeval.pdf) evaluates personalized tasks and failure modes. [ChatGPT memory controls](https://openai.com/index/memory-and-new-controls-for-chatgpt/) illustrate user control. | Check the outgoing request, the approval step, the actual saved value and deletion. Require separate consent to share a saved profile. | LifeVal is a task benchmark. The product note describes controls. Neither validates this implementation. |
| Anthropic's [Contextual Retrieval](https://www.anthropic.com/research/contextual-retrieval) combines contextualized lexical and vector search. [Query expansion](https://arxiv.org/abs/2305.03653) explores generating retrieval terms. | Keep the thread title and update date beside the evidence. Rank text matches before domain concepts and optional model paraphrases. Only an approved search query goes to the model for expansion. | No dense embeddings or full BM25 implementation. Domain vocabulary is finite and model paraphrases may change meaning. Results require human review. |
| [Zep](https://arxiv.org/abs/2501.13956) tracks changing facts. [A-MEM](https://arxiv.org/abs/2502.12110) explores evolving memory notes. | Maintain one current value per profile field. Surface alternatives and show the previous value before replacement. Keep the temporary priority out of profile context after 30 days. | This is field-level conflict resolution. The app cannot detect every contradiction in prose. A thread update timestamp is not the date of each message. |
| [LoCoMo](https://arxiv.org/abs/2402.17753) and [LongMemEval](https://arxiv.org/abs/2410.10813) test extended conversations, time, changing information and unanswerable questions. | Test old records, correction, irrelevant queries, lack of evidence, time boundaries and cross-chat leakage. | These are targeted regression tests. No published benchmark scores are claimed. |

## Example and thresholds

If five mornings have both an on-time Fajr log and a wake log before the target, and five later mornings have explicit late Fajr logs, the coach can compare the two counts. It cannot conclude that a later wake caused a late prayer.

- Use the previous 30 complete local days. Compare wake times against the current target, which may differ from older targets.
- Report recurring delays only with five or more observations, at least three delays and at least half the observations delayed. A prayer without an explicit status contributes no timing evidence.
- Compare Fajr timing only with five paired observations on each side of the wake target and a difference of at least 25 percentage points. These are product heuristics, not statistical tests.
- A repeated self-reported obstacle can appear in the suggestions list. The person decides whether it still applies. A saved message never independently authorizes an action.

## Mobile evaluation

Run the coach memory, conversation search, memory pipeline and existing chat tests. In a device trial, measure search latency at 50 chats × 80 messages, keyboard and screen-reader access, archive writes near capacity and secure storage behavior after reinstall. Evaluate bilingual paraphrases separately from exact matches. Track incorrect matches and incorrect abstentions before expanding the vocabulary or shipping an embedding model.
