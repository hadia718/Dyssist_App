# Adaptive Difficulty + Recommendation Engine — what was built

Implements the two briefs: *Recommendation Engine + AI Explain* and the
*Shared Contract*. Everything the contract locked is in place; the open
decisions were resolved as noted at the bottom.

---

## 1. Run this first

The migration is the prerequisite for everything else. Nothing works until
it has run, because the engine only ranks skills that exist in the registry.

```
supabase_scripts/recommendation_engine_migration.sql   -> Supabase SQL Editor
```

It creates `skill_tags`, `skill_tag_aliases`, `skill_activity_map` and
`child_recommendations`, then backfills `activity_attempts.skill_tag` onto
the new vocabulary. The original values are copied to
`activity_attempts_skill_tag_backup` first, so it is reversible.

Then set two environment variables on the Render service (`render.yaml`
already declares them):

| Variable | Value |
| --- | --- |
| `SUPABASE_URL` | the project URL |
| `SUPABASE_SERVICE_ROLE_KEY` | **service role** key, not the anon key |

The service role key is needed because the backend is the sole writer of
`child_recommendations`, which RLS makes read-only to everyone else. It never
goes near the app.

Finally, run the three verification queries at the bottom of the migration.
Query (a) lists any tag a game writes that the registry doesn't know about
yet — expect zero rows. If it isn't zero, add the tag to **both**
`skill_tags` and `lib/services/skill_tags.dart`, then re-run section 6.

---

## 2. What each piece does

| File | Role |
| --- | --- |
| `lib/services/skill_tags.dart` | The vocabulary, the bands, and `canonicalize()`. The single source of truth on the app side. |
| `supabase_scripts/recommendation_engine_migration.sql` | The same vocabulary and the same canonicalisation rules, in SQL, plus the schema. |
| `lib/services/activity_service.dart` | `skillAccuracy()`, `levelAccuracy()`, `progressOverview()`, and `finishSession()` — the fixed end-of-session sequence. |
| `ran_api/recommendation.py` | The authoritative maths, the ranking, the cache write, and the "Why?" text. |
| `ran_api/main.py` | `GET /recommendation/{child_id}`, `POST /recommendation/refresh`, `POST /explain`. |
| `lib/services/recommendation_api_service.dart` | The client. Reads the cached row; never computes one. |
| `lib/widgets/why_button.dart` | The shared "Why?" button and its popup. |
| `lib/widgets/recommendation_card.dart` | The one renderer for a recommendation, in all three states. |
| `test/skill_tags_test.dart` | Pins the vocabulary rules. `flutter test` |

---

## 3. The two accuracy numbers

Both live in `ActivityService` and are mirrored exactly in
`recommendation.py`. Neither feature writes a private variant.

|  | `levelAccuracy()` | `skillAccuracy()` |
| --- | --- | --- |
| Answers | ready for the next level of *this activity*? | what is this child worst at, overall? |
| Owned by | Adaptive Difficulty | Recommendation Engine |
| Grain | child × activity × level | child × skill_tag |
| Reads | `activity_sessions.accuracy_percent` | `activity_attempts.was_correct` |
| Window | last 5 completed sessions | last 20 attempts |

Bands, one set, used by both: **struggling < 60**, developing 60–84,
**mastered ≥ 85**, and **fewer than 8 attempts = no data** (never "weak",
never "mastered"). `passPercent = 70` is untouched and still governs level
unlocking only — a game's stricter `passedOverride` (Monster Names) changes
whether a level unlocks and nothing else.

---

## 4. The end-of-session sequence

`ActivityService.finishSession()` does steps 2 and 3 in the required order:

1. game calls `completeSession(...)`
2. Adaptive Difficulty writes `activity_progress.unlocked_level`
3. fire-and-forget `POST /recommendation/refresh`
4. backend recomputes and upserts `child_recommendations`
5. any dashboard `GET /recommendation/{child_id}` reads the cached row

Step 3 runs after step 2 so the engine never picks an activity against a
stale unlocked level. It is not awaited and cannot fail the call — if the
backend is asleep, the game finishes normally and the dashboard keeps
showing the previous recommendation.

Wired at every game: Monster Names, Sound to Spell, Star Catcher, Word
Machine and Beat Your Score go through `finishSession()`; Sound Smash, Sound
Detective, Letter Trace and Pattern Detective call `refresh()` directly after
their own unlock, because they unlock through `ActivityProgressService`.
Reading Time is excluded on purpose — finishing a book is an event, not a
skill, so it adds no evidence to rank.

---

## 5. Where the fake text was replaced

| Screen | Before | Now |
| --- | --- | --- |
| Child home, *Today's Assignments* | "Read 3 short stories, 60%" | The real suggestion, with a **LET'S GO** button into that game. No percentages — those are a grown-up's number. |
| Child home, *Learning Path* | Fixed 4 stations, fixed lock pattern | Real activities at the child's real unlocked level, with the recommended one starred |
| Parent, *AI Insights* | "…performs best during morning hours" | Real insight + card, with a **Why?** button |
| Parent, *Recommendations* | "Focus: Phoneme Segmentation" | The engine's pick, plus the rest of the ranking, each with **Why?** |
| Parent, *Quick Insights* | Two fixed boxes | Strongest / weakest from the stored ranking |
| Teacher, student detail | Sample text per student | That student's real recommendation (`StudentHistoryScreen`) |

The Admin "Recommender Engine" panel was left alone, as agreed.

---

## 6. The "Why?" rule

Every figure in the popup is read out of `child_recommendations.metrics`. The
model is handed those stored numbers and asked to phrase them; it is never
asked to work out how the child is doing, and it is instructed never to
introduce a number it wasn't given. If the model call fails, the popup falls
back to the stored `reason_detail`, which was built from the same figures —
so it degrades to plainer wording, never to a wrong number.

The card and the popup are fed by the same `metrics` object, so they cannot
disagree. The popup always states what the percentage is out of, and it is
never hidden when there is no data — it explains the absence instead.

---

## 7. Open decisions — how they were resolved

1. **Skill → activity mapping.** Seeded by hand in `skill_activity_map`, in
   the migration, which is where it is owned. `min_level` records where a
   skill first appears; `priority` breaks ties.
2. **Recommending a locked level.** Stays within unlocked content, as the
   contract recommended. A skill only taught behind a locked level is skipped
   in favour of the next weakest.
3. **Backfill of the junk tags.** Both: real signal is remapped (per-word
   compounds → `morphology_compound`, `scan`/`scanning` merged), and what was
   never a skill is nulled out (passage UUIDs, `''`, `book_completed`).
   Originals are kept in the backup table.
4. **Teacher view.** Same endpoint, keyed by child. A teacher and a parent
   looking at the same student on the same day read the identical row.
5. **Where the maths lives.** Python is authoritative. The Dart
   `skillAccuracy()` exists as the mirrored definition for the Adaptive
   Difficulty side; what gets stored and displayed comes from the backend.

---

## 8. Two things worth knowing before you extend this

**The migration touches `activity_attempts` only.** `activity_words.skill_tag`
is deliberately left alone — it doubles as content-linking machinery that
games read at runtime (Letter Trace keys its per-level category targets off
it, Pattern Detective looks up `chunk_th` rows, Beat Your Score carried
passage ids there). Rewriting it would break those games. Instead,
`ActivityService.logAttempt` canonicalises on the way in, so attempts land
canonical without the content column having to change.

**Beat Your Score was writing a passage UUID into the skill column.** That is
now `decoding_passage_fluency`, with the passage identity where it already
belonged, in `word_id`. `recentSkillTag()` is still in `ActivityService` but
nothing calls it any more — passage exclusion now goes through
`recentWordIds()`.
