# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users
People building daily habits who want structure without friction: waking early, sticking to routines, and planning small tasks. Muslim users can turn on prayer tracking (five prayers, Jumu'ah, Ramadan), but it is optional and the app must read as a general habit app without it. Typical moments are short and frequent: a check-off at the alarm, a glance between tasks, a review before bed.

## Product Purpose

Positioning: **Your Personal Islamic Growth Companion.** Build better habits. Strengthen your connection with Allah. Improve yourself, one day at a time. It is not "another habit tracker": it encourages consistency, not perfection. Copy never guilts the user over a missed day; it offers a lighter next step. Goals of any length (a week to years) are planned with the AI in Chat, broken into milestones and near-term tasks, and revisited weekly, monthly or quarterly.
Daily Discipline (package `habit_tracker`) helps someone show up every day. Success is that the user opens it briefly several times a day, logs honestly (including past days), and sees real progress over weeks, not a brittle streak that breaks on one miss.

## Positioning
Habits are composed for the user instead of picked from a fixed list: the coach turns a need ("I mumble in meetings") into a habit with its own practice UI, rendered from an app-owned A2UI component catalog. It works fully offline with templates and on-device voice input (Whisper), with AI optional through the user's own OpenRouter key.

## Operating Context
- One-handed phone use, often half-awake (wake alarm, Fajr) or between activities.
- Tabs: Today (cards ordered by what is due next, a Yesterday card for unfinished items), Plan (coach, habits, tasks), Progress (streaks, 30-day grid, weekly review, per-habit charts). Settings sits behind a gear icon.
- Voice: dictation into text fields and "Speak a task"; platform TTS for confirmations and optional coach replies.
- Reminders are local notifications; a full-screen wake alarm and an Android home-screen widget.

## Capabilities and Constraints
- Flutter 3.44.9 (A2UI packages need Dart 3.10+; Flutter 3.47+ breaks `flutter analyze`).
- Records are stored on the phone (SharedPreferences, file backups) and there is no app server. Network use: OpenRouter (the user's key) and its model list, OpenAI or xAI voices (the user's key), Quran.com translations, EveryAyah recitation, and voice and speech model downloads. The phone's speech service and Android backup may also send data. Keep the public privacy policy (`gh-pages` branch, `privacy.html`) in step with this list.
- Agent-built UI is limited to the app-owned catalog; the model never writes code.
- Ships to Android and iOS. iOS builds are not produced or verified in the current environment.
- Theme: deep teal seed with light and dark schemes; Inter is bundled. Both are earlier user decisions.

## Brand Commitments
- Name: Daily Discipline.
- Deep teal (`#0F766E` seed) with a first-class dark mode, chosen by the user.
- Calm, focused, modern; not loud, not "religious app" in tone.

## Evidence on Hand
No testimonials, user counts, or store ratings exist; none may be invented.

## Product Principles
1. Logging takes one tap; fixing a past day takes two.
2. Forgiving over brittle: streak rules and copy never shame a miss.
3. Works offline and without AI; AI and voice add speed, not access.
4. Each platform feels native: Material 3 on Android, iOS conventions on iPhone, one brand across both.
5. Quiet by default: the next due thing is prominent, everything else steps back.

## Accessibility & Inclusion
- Arabic and English content (Hijri dates, Arabic prayer names, Arabic dictation); layouts must tolerate RTL text and long labels.
- Respect system font scale and dark mode; touch targets 48dp (Android) / 44pt (iOS).

## Coach memory

In Chat, tap the OpenRouter sharing bar, then **Edit memory**. Save the profile locally, check **Coach memory**, preview it and tap **Done**. Choose **Planner and progress** separately for recent patterns. Goal and Money access remain independent. Changing scope starts fresh provider history. Extra permissions reset when switching chats or restarting, except for the profile preference below.

**Remember profile sharing** opts the approved profile into general chats on this model and account. Turn it off and press Done to revoke. Editing the profile requires a fresh grant. Money, goal and planner permissions are separate. Goal threads do not inherit the profile.

**Automatically save personal statements** independently opts into local extraction from new successful general-chat turns. Capture skips goal and Money scopes. It can retain personal details even after deleting the source chat. The filters are imperfect. Review the archive in History and remove saved copies separately. These statements can inform local suggestions. They never silently become approved profile fields. With capture enabled, open History while drafting a question to review related saved messages.

- The person owns four editable fields. Replacing a field supersedes the old value. The current priority stops entering profile context after 30 days and remains visible for correction. Clearing fields and saving or resetting device data deletes the stored values. App exports omit the secure profile. Chat transcripts may still contain information previously discussed.
- The existing goal links identify related habits and tasks. The app applies chat permissions before building the planner summary. Each request recalculates the previous 7 and 30 complete local days from log dates. Counts describe recorded activity. Missing logs say nothing about whether someone prayed. The summary includes up to eight active habit titles and completion counts. The existing tools can retrieve more detail within scope.
- Edit memory suggests fields from your own messages in retained conversations. Rules and an on-device topic model recognize selected English and Arabic phrases. The editor combines repeated statements and lets you compare alternatives. Selecting an option fills the form. Only saving commits it. Hiding a suggestion lasts until the editor closes. Deleting a profile field leaves previous messages searchable and eligible for suggestions.
- Planner observations use explicit wake and prayer records. Timing comparisons describe associations. Do not grant tools based on profile content.

### Finding earlier messages

Chat → History searches your sent messages on the device. It ignores replies, tool records and drafts. Exact and phrase matches rank above scattered words, then recently updated chats come first. The search ignores case, common Arabic diacritics and alef variants. Tap a result to review the original and open the chat or add a quoted copy to your current draft. Sending still requires a separate tap. Deleting a chat removes it from search, while copies you made remain.

Use Save for later on a search result to keep a separate copy in secure storage beyond chat rotation. Up to 5,000 messages of 1,500 UTF-16 code units each can be saved, without automatic eviction. Use History → Saved messages → Forget saved copy to remove matching saved copies. Reset clears the archive. These copies are excluded from app exports. Copies added to drafts and chat history follow the ordinary chat storage and export rules.

Local search also matches common related concepts in Arabic and English. For other wording, use the sparkle icon on a query of up to 300 characters with a configured key. Confirm the exact query before sending it to OpenRouter for alternative phrases. Model charges may apply. Result selection stays local. See [memory research and evaluation](COACH_MEMORY.md).

The app retains up to 50 chats of 80 messages each in ordinary history. Search also covers the separate encrypted archive and returns up to 30 distinct results. The compact on-device model ranks related text with a temporary SQLite vector index. No external embedding API is used.

History → Memory timeline displays local summaries for today and rolling 7- and 30-day windows, plus up to 40 recent changes. These reflect the saved statements, which can be outdated. Planner access includes associations between recorded sleep and explicit Fajr and habit logs over 90 days.

Design references: [NVIDIA Auto-Ontology](https://developer.nvidia.com/blog/ground-agents-in-business-context-with-nvidia-auto-ontology), [Hermes memory](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/features/memory.md), [OpenClaw memory](https://docs.openclaw.ai/concepts/memory), [SQLite FTS5](https://www.sqlite.org/fts5.html), [ObjectBox for Flutter](https://objectbox.io/on-device-vector-database-for-dart-flutter/).
