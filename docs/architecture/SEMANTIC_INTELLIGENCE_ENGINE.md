# BlueSky PRO — Semantic Intelligence Engine
Status: adopted architectural direction, implementation incremental.
Extends KNOWLEDGE_AND_LEARNING_LAYER.md; does not supersede safety or quality requirements.

## Architecture
Operator task -> semantic interpretation (intent, entity, objective, deliverable, constraints, uncertainty) -> versioned knowledge graph and validated experience retrieval -> mission reasoning and decomposition -> MT-01..MT-13 -> existing planning and optimization -> independent quality and safety verification.

Use hybrid neuro-symbolic AI: a local multilingual embedding model for candidate retrieval; explicit ontology relations for reasoning; deterministic contracts for selection, clarification and downstream validation. Similarity is evidence, not proof of intent. Never infer authorization or safety from similarity.

## Implementation direction
- C++/Qt integration, local inference via ONNX Runtime candidate; select model only after Russian-language benchmark, license, memory and latency evaluation. No mandatory external service.
- Versioned ontology separated from executable logic; explicit action/object concepts, hierarchy, relations, provenance and applicability. OWL/SKOS/SHACL are reference principles, not mandatory runtime dependencies.
- SQLite candidate for durable experience storage; migration from JSONL must preserve provenance and rollback.
- Case-based reasoning and active learning: collect operator corrections, identify knowledge gaps, retrieve relevant examples, validate candidate changes, approve/version/release, rollback. Repeated operator selection is preference evidence, not verified safety knowledge.
- HTN-inspired decomposition: preserve multiple explicit objectives and constraints, avoid cross-clause false associations, ask targeted clarification where necessary.
- Cache model and knowledge, debounce text inference, keep heavy inference off UI thread, measure cold/warm latency and memory. No duplicated planning kernel.
- No autonomous modification of safety rules, flight release or regulatory constraints. Operator confirmation remains required.

## Acceptance gates
1. All 13 templates: Russian paraphrases, morphology, unseen entities, negative and ambiguous requests, multi-objective requests, distractors.
2. Context alternatives never auto-selected without sufficient evidence.
3. Experience persistence across restart, conflicts, corrupted records, version migration and rollback.
4. Semantic model benchmark against deterministic baseline on held-out examples; report precision/recall, false positive and clarification rates, latency and memory. No arbitrary similarity threshold promoted without calibration.
5. Existing Linux/Windows CI and safety contracts pass; practical HMI acceptance.
6. No claim of full semantic intelligence until model integration and learning validation are demonstrated.

## Reference technologies for evaluation
Sentence Transformers: https://www.sbert.net/
ONNX Runtime: https://onnxruntime.ai/docs/
SKOS: https://www.w3.org/TR/skos-reference/
OWL 2: https://www.w3.org/TR/owl2-overview/
SHACL: https://www.w3.org/TR/shacl/
SQLite: https://sqlite.org/
These are technology references, not evidence of measured suitability for BlueSky PRO.

## Current implementation boundary
Ontology V1 is deterministic; legacy lexical fallback and exact-match local operator experience remain. Next: separate ontology data from code, introduce semantic provider interface and benchmark corpus, then evaluate local inference and validated experience retrieval.

## Pending integration checkpoint — 2026-12-24
Status: PENDING — deferred until sufficient compute and execution capabilities are available.
Build 1575 passed CI but failed practical semantic acceptance: gas leak inspection, group search, mineral exploration, territory inspection, field treatment, delivery, observation all returned generic clarification. These cases must enter the regression corpus, with targeted clarification for ambiguous or unsupported tasks. Separate mission-type recognition from execution parameter completeness. Do not force unsupported capabilities into a template.
Resume with actual local multilingual neural semantic model evaluation and integration into the existing MissionTemplateResolver and existing HMI; no new UI, no new branches, no further ad hoc lexical patches as a substitute for neural integration. Preserve all 13 templates, operator confirmation and independent safety gates. Benchmark held-out Russian paraphrases, ambiguity, negation, multi-intent, latency and memory; verify Windows/Linux CI and practical HMI acceptance. Model selection and runtime integration remain unimplemented; do not mark complete until verified.

## 2026-12-26 — local advisory inference, practical acceptance pending

MissionTemplateResolver now uses an offline character-trigram MLP with a 32-unit hidden layer and quantized parameters. Rebuild MissionIntentWeights.h from tools/train_intent.py in a scratch directory with scikit-learn 1.8. The training set contains synthetic Russian and English examples. The output is advisory and routes unclear cases to the existing operator prompt. This small classifier does not establish general language understanding.

An isolated C++ run retained 16/17 Russian labels (one abstention on smoke detection) and 4/4 English labels in the small example set. The weights occupy 44,114 bytes excluding the token index. Evaluate on an independent operator corpus and verify in the desktop HMI before closing the original acceptance checkpoint.
