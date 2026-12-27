# BlueSky PRO — task intelligence audit
Date: 2026-12-27.
Audited main: d36162b660d4f0b41bf9e5663ff6c706feea1d7a, HMI build 1690.
Status: PARTIALLY IMPLEMENTED / AUDIT OPEN / PRACTICAL ACCEPTANCE PENDING.

## Verified integration
- The Qt context registers MissionTemplateResolver; TaskCreation invokes it on text changes. All 13 template IDs are mapped, with deterministic automatic selections, unselected alternatives and manual selection. Operator confirmation remains required; flightReleaseEligible is always false.
- The implementation is hybrid: action/object ontology v1, regex rules, local exact-match experience, then quantized character-trigram MLP (32 hidden units; 18 classes; minimum softmax score 0.80 and known trigram coverage 0.32). No external LLM/ONNX/embedding runtime is integrated. The network is trained on synthetic examples and not retrained by operator confirmation.
- Screenshot input: «проверить обрыв проводов на линии / сделать снимки повреждений на участках». The actual C++ network predicts class 3 on the normalized full sentence. No rule/ontology auto-selection is found in the source-pattern trace; MT-03 is a neural alternative requiring confirmation, consistent with the screenshot. The disabled Continue button is expected until the operator selects the card.
- Experience: JSONL candidate entries in AppLocalDataLocation; confirmed canonical IDs are recorded with UTC and original/normalized text; reuse requires exact normalized text and consistent confirmation on at least two different UTC days, conflicts invalidate reuse. Cannot verify the user's actual local file or persistence from here. No generalization, semantic retrieval, validated knowledge promotion, migration/rollback, or automatic retraining. HMI records only recommended IDs, not advisory alternatives, so advisory provenance is incomplete.
- Existing Qt resolver tests cover 13 canonical and 13 intent formulations, ambiguous observation, multi-intent, and basic negation. No feedback persistence/conflict test found in that resolver test. Build 1689 Linux HMI job passed; Windows was cancelled on the newer push. Build 1690 in progress at audit time. Native Qt development tools are unavailable in this execution environment.

## Independent small probe
Actual C++17 inference using unchanged MissionIntentNetwork.h and MissionIntentWeights.h, compiled with g++ -O2. Inputs below are newly authored examples, not an exhaustive or statistically representative benchmark. 17/26 single-intent examples correctly classified by the **network alone**, 9/26 abstained, no wrong class among those 26. On the remaining six ambiguity/negation cases the raw network returned a class for the negated MT-13 request; the resolver's explicit-negation guard suppresses that particular neural result. Raw network timing in this environment: ~0.53 ms first call, median warm ~7 us, excluding Qt, disk, text normalization and UI.
A reconstructed static trace of the Qt resolver's regular expressions and branch logic (Python regex + real C++ network; **not** native Qt or HMI execution) yields 22/26 correct single-template results, counting auto and advisory separately. Four unmatched cases remain. The following matrix preserves the corpus and measured/estimated results; no flight authorization or real-world performance is implied.

| Expected | Task | Actual MLP class (0=abstain) | Static trace auto | Static trace alternatives | Targeted neural question |
|---|---|---:|---|---|---|
| MT-01 | получить актуальную карту садового товарищества | 1 | — | MT-01 | 1 |
| MT-01 | нанести контуры карьера на ортофотоснимок | 1 | — | MT-01 | 1 |
| MT-02 | создать цифровую трехмерную копию ангара | 2 | MT-02 | — | — |
| MT-02 | построить объемную модель башни | 2 | MT-02 | — | — |
| MT-03 | проверить обрыв проводов на линии сделать снимки повреждений на участках | 3 | — | MT-03 | 3 |
| MT-03 | зафиксировать коррозию опор линии электропередачи | 0 | — | — | — |
| MT-04 | сравнить объем выполненных строительных работ за неделю | 4 | — | MT-04 | 4 |
| MT-04 | проконтролировать темпы возведения жилого комплекса | 0 | MT-04 | — | — |
| MT-05 | проверить целостность ограждения склада | 0 | — | — | — |
| MT-05 | патрулировать границу территории предприятия | 5 | MT-05 | — | — |
| MT-06 | найти заблудившихся альпинистов | 6 | — | MT-06 | 6 |
| MT-06 | отыскать человека после схода лавины | 0 | MT-06 | — | — |
| MT-07 | локализовать очаги тления в лесополосе | 7 | — | MT-07 | 7 |
| MT-07 | определить границы лесного пожара | 7 | MT-07 | — | — |
| MT-08 | посчитать гнездящихся птиц у водохранилища | 0 | — | — | — |
| MT-08 | оценить загрязнение поверхности озера | 8 | MT-08 | — | — |
| MT-09 | определить участки с низкой всхожестью пшеницы | 0 | — | — | — |
| MT-09 | найти зоны поражения сельскохозяйственных культур | 0 | MT-09 | — | — |
| MT-10 | перевезти контейнер между двумя площадками | 10 | — | MT-10 | 10 |
| MT-10 | доставить аптечку на удаленный пост | 10 | — | MT-10 | 10 |
| MT-11 | расширить зону устойчивой радиосвязи в ущелье | 11 | MT-11 | — | — |
| MT-11 | организовать передачу сигнала через воздушный узел | 11 | — | MT-11 | 11 |
| MT-12 | записать проморолик о гостинице с воздуха | 0 | MT-12 | — | — |
| MT-12 | снять панораму побережья для туристического сайта | 0 | MT-12 | — | — |
| MT-13 | обнаружить неизвестный беспилотник над объектом | 13 | — | MT-13 | 13 |
| MT-13 | отследить чужой дрон в районе объекта | 13 | — | MT-13 | 13 |
| gas clarification | обследовать магистраль на утечку метана | 14 | — | MT-03 | 14 |
| geological clarification | отыскать залежи руды с воздуха | 0 | — | — | — |
| observation clarification | наблюдать за объектом | 16 | — | MT-03, MT-04, MT-05 | — |
| spraying clarification | внести удобрения на сельскохозяйственное поле | 17 | — | MT-09 | 17 |
| abstain | сделать что-нибудь полезное | 18 | — | — | — |
| abstain | не нужно обнаруживать чужой дрон | 13 | — | — | — |

## Findings and priority
- P0 semantic correctness: negative scope is too narrow. Source-pattern trace of «не требуется выполнять поиск пропавшего человека» returns automatic MT-06, despite the negative request. Existing neural negative guard cannot correct earlier rule/ontology recommendations. Require clause-level polarity and explicit contradictory intent handling; add native regressions before changing auto-selection.
- P1 mixed objectives: «картографирование территории и проверить обрыв проводов на линии» traces to MT-01 only. The neural candidate MT-03 cannot enter the advisory set if deterministic recommendations exist. Resolve clauses independently, preserve each objective, distinguish AND from OR; operator confirmation for unresolved/alternative intents. Do not silently discard photo/deliverable requirements.
- P1 out-of-vocabulary/paraphrase coverage: corrosion of power line supports, fence integrity, bird census and low wheat germination produced no single-template candidate in the source-pattern trace. Geological synonym «отыскать залежи руды с воздуха» did not get a targeted question. Expand held-out operator corpus and benchmark rather than indiscriminately auto-selecting low-confidence neural results.
- P1 experience: add native tests for saved/restarted app, repeat on separate UTC days, conflict, malformed entries, permissions and concurrent writes, preserving advisory provenance, and a read-only feedback diagnostic. Audit does not mark learning complete.
- P2 HMI: resolver runs synchronously every text change and rereads the JSONL when lexical matches are absent; no debounce/cache or full UI latency measurement found. Manual selection resets on editing task text. Measure end-to-end typing on target Windows and tablet.

## Next acceptance
Run the full native Qt resolver and HMI suite for all 13 classes, unseen paraphrases, negation scope, multi-objective/alternative intent, unsupported tasks, feedback restart/corruption/conflict; record precision, correct abstention, false automatic selection and UI latency. Proposed classifier revisions must not change planning, lifecycle, or flight release. This audit documents findings only; production classifier behavior was not modified.
