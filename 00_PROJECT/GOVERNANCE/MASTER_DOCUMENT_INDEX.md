---
id: MASTER-DOCUMENT-INDEX-001
type: master_document_index
status: CONTROLLED_WORKING_INDEX
jurisdiction: Russian Federation
system: aviation_system
---

# Master Document Index

## 1. Назначение

Единый реестр controlled documentation проекта BlueSky PRO.

Индекс отвечает на вопросы:

```text
Какой документ существует?
Где он находится?
Каков его тип и статус?
На какой authoritative source / record он опирается?
Какие документы с ним связаны?
```

Индекс не заменяет содержание первичных документов.

## 2. Repository structure

### 2.1 Фактические верхнеуровневые каталоги, присутствующие в main

Проверено по Git tree на 2026-09-20:

```text
00_PROJECT/
01_ARCHITECTURE/
01_NORMATIVE/
01_REQUIREMENTS/
02_ARCHITECTURE/
02_SYSTEM/
02_SYSTEM_DESIGN/
03_FLEET/
03_SYSTEM/
04_INTEGRATION/
04_SOFTWARE/
05_C2/
05_VERIFICATION/
06_CERTIFICATION/
06_EQUIPMENT/
07_ATM_REGULATORY/
07_DATA/
08_HMI/
08_PLANNING/
09_VERIFICATION/
10_TRACEABILITY/
15_CERTIFICATION/
90_TEMPLATES/
91_REGISTRIES/
BlueSky_Project/
PROJECT_KNOWLEDGE_IMPORT/
TRACEABILITY/
_LEGACY/
_SOURCE_ARCHIVE/
tools/
Скрины/
```

### 2.2 Назначение уровней

Каталоги выше являются фактическими элементами текущего `main` tree. Они не все имеют одинаковый authority level.

- `00_PROJECT` — управление проектом, решения, configuration/control, master indexes и project rules.
- `01_REQUIREMENTS` — requirements, normative, safety, compliance и traceability.
- `01_ARCHITECTURE` / `02_ARCHITECTURE` — архитектурные и интерфейсные материалы разных исторических/организационных слоёв; authority определяется конкретным controlled record.
- `02_SYSTEM` / `02_SYSTEM_DESIGN` / `03_SYSTEM` — system architecture, detailed design и functional modules.
- `03_FLEET` — fleet/adapter/vehicle configuration records.
- `04_INTEGRATION` — integration material.
- `04_SOFTWARE` — software implementation, tests и software engineering records.
- `05_C2` — C2 working material.
- `05_VERIFICATION` / `09_VERIFICATION` — verification material; authority определяется controlled verification record.
- `06_CERTIFICATION` / `15_CERTIFICATION` — certification material разных рабочих слоёв; final authority определяется certification control records.
- `06_EQUIPMENT` — equipment material.
- `07_ATM_REGULATORY` — ATM/regulatory working material.
- `07_DATA` — data, algorithms and capability records.
- `08_HMI` — HMI, UX, design system and HMI allocation.
- `08_PLANNING` — planning/optimization records.
- `10_TRACEABILITY` / `TRACEABILITY` — traceability and reconciliation records.
- `90_TEMPLATES` — templates.
- `91_REGISTRIES` — registries.
- `PROJECT_KNOWLEDGE_IMPORT`, `BlueSky_Project`, `_LEGACY`, `_SOURCE_ARCHIVE`, `Скрины` — imported, historical, source/archive or supporting material unless a specific controlled record explicitly promotes an item.
- `tools` — repository tooling.

`07_EXTERNAL` is **not present** in the current `main` tree and must not be referenced as an existing directory without a future creation/change record.

## 3. Source hierarchy

```text
REGULATORY / OFFICIAL SOURCES
        ↓
CERTIFICATION BASIS
        ↓
PROJECT REQUIREMENTS
        ↓
SAFETY / HAZARD
        ↓
ARCHITECTURE
        ↓
DESIGN
        ↓
INTERFACES
        ↓
VERIFICATION
        ↓
EVIDENCE
        ↓
CONFIGURATION / CHANGE HISTORY
```

Для технических знаний:

```text
ORIGINAL SOURCE
→ SPECIALIZED KNOWLEDGE BASE
→ KNOWLEDGE MAP
→ ENGINEERING RULE
→ REQUIREMENT / DESIGN
```

## 4. Current primary records

| Doc ID | Document | Class | Current path |
|---|---|---|---|
| DOC-CERT-001 | CERTIFICATION_BASIS.md | CERT | 06_CERTIFICATION/BASIS/ |
| DOC-CERT-002 | CERTIFICATION_BASIS_WORKING_REGISTER.md | CERT | 06_CERTIFICATION/BASIS/ |
| DOC-CERT-003 | CERTIFICATION_DOCUMENTATION_MASTER_PLAN.md | CERT | 06_CERTIFICATION/MASTER_PLAN/ |
| DOC-CERT-004 | CERTIFICATION_DOCUMENT_INDEX.md | CERT | 06_CERTIFICATION/INDEX/ |
| DOC-CERT-005 | CERTIFICATION_OBJECT_AND_SCOPE.md | CERT | 06_CERTIFICATION/SCOPE/ |
| DOC-CERT-006 | CERTIFICATION_REQUIREMENTS_BASELINE.md | CERT | 06_CERTIFICATION/REQUIREMENTS/ |
| DOC-CERT-007 | CERTIFICATION_STRATEGY.md | CERT | 06_CERTIFICATION/STRATEGY/ |
| DOC-REQ-001 | MASTER_REQUIREMENTS_REGISTER.md | REQ | 01_REQUIREMENTS/SYSTEM/ |
| DOC-REQ-002 | SYSTEM_REQUIREMENTS_SPECIFICATION.md | REQ | 01_REQUIREMENTS/SYSTEM/ |
| DOC-REQ-003 | REQUIREMENTS_INVENTORY.md | REQ | 01_REQUIREMENTS/SYSTEM/ |
| DOC-REQ-004 | REQUIREMENTS_INVENTORY.csv | REQ | 01_REQUIREMENTS/SYSTEM/ |
| DOC-REQ-005 | REQUIREMENTS_TRACEABILITY_MATRIX.md | REQ | 01_REQUIREMENTS/TRACEABILITY/ |
| DOC-REQ-006 | REQUIREMENTS_RECONCILIATION.md | REQ | 01_REQUIREMENTS/TRACEABILITY/ |
| DOC-REQ-007 | REQUIREMENTS_RECONCILIATION.csv | REQ | 01_REQUIREMENTS/TRACEABILITY/ |
| DOC-REQ-008 | REQUIREMENTS_RECONCILIATION_DECISION.md | REQ | 01_REQUIREMENTS/TRACEABILITY/ |
| DOC-REQ-009 | REQUIREMENTS_CONSOLIDATION_REPORT.md | REQ | 01_REQUIREMENTS/TRACEABILITY/ |
| DOC-REG-001 | REGULATORY_KNOWLEDGE_BASE.md | REG | 01_REQUIREMENTS/REGULATORY/ |
| DOC-REG-002 | REGULATORY_SOURCE_REGISTER.md | REG | 01_REQUIREMENTS/REGULATORY/ |
| DOC-REG-003 | REGULATORY_CLAUSE_MAPPING_001.md | REG | 01_REQUIREMENTS/REGULATORY/ |
| DOC-SAF-001 | SAFETY_REQUIREMENTS_BASELINE.md | SAF | 01_REQUIREMENTS/SAFETY/ |
| DOC-SAF-002 | SAFETY_CASE.md | SAF | 01_REQUIREMENTS/SAFETY/ |
| DOC-SAF-003 | HAZARD_LOG.md | SAF | 01_REQUIREMENTS/SAFETY/ |
| DOC-ARCH-001 | AVIATION_SYSTEM_DEFINITION.md | ARCH | 02_ARCHITECTURE/SYSTEM/ |
| DOC-ARCH-002 | EXTERNAL_PROCESSING_INTEGRATION_ARCHITECTURE_001.md | ARCH | 02_ARCHITECTURE/SYSTEM/ |
| DOC-ARCH-003 | EXTERNAL_MAINTENANCE_SYSTEM_INTEGRATION_ARCHITECTURE_001.md | ARCH | 02_ARCHITECTURE/SYSTEM/ |
| DOC-ARCH-004 | EXTERNAL_MAINTENANCE_INTEGRATION_PRINCIPLE_001.md | ARCH | 02_ARCHITECTURE/SYSTEM/ |
| DOC-ARCH-005 | EXTERNAL_MAINTENANCE_INTEGRATION_DESIGN_001.md | ARCH | 02_ARCHITECTURE/SYSTEM/ |
| DOC-ARCH-006 | EXTERNAL_MAINTENANCE_DATA_EXCHANGE_CONTRACT_001.md | ARCH | 02_ARCHITECTURE/SYSTEM/ |
| DOC-ARCH-007 | BLUESKY_PRO_UX_MINIMAL_INFORMATION_PRINCIPLE_001.md | UX | 02_ARCHITECTURE/UX/ |
| DOC-PLAN-001 | FLIGHT_PLANNING_CANONICAL_ROUTE_MODEL_001.md | PLAN | 02_SYSTEM_DESIGN/PLANNING/ |
| DOC-PLAN-002 | ROUTE_CONSTRAINT_VALIDATION_BOUNDARY_001.md | PLAN | 02_SYSTEM_DESIGN/PLANNING/ |
| DOC-PLAN-003 | ROUTE_HEIGHT_AGL_AND_RADIO_ALTITUDE_001.md | PLAN | 02_SYSTEM_DESIGN/PLANNING/ |
| DOC-OPS-ALT-001 | ALTITUDE_DISPLAY_SOURCE_SELECTION_001.md | OPERATIONS | 04_SOFTWARE/OPERATIONS/ |
| DOC-OPS-ALT-002 | ALTITUDE_SOURCE_TELEMETRY_CONTRACT_001.md | OPERATIONS | 04_SOFTWARE/OPERATIONS/ |
| DOC-OPS-ALT-003 | MAVLINK_ALTITUDE_DISPLAY_ADAPTER_001.md | OPERATIONS | 04_SOFTWARE/OPERATIONS/ |
| DOC-ARCH-008 | ADMINISTRATOR_DATA_INTEGRATION_ACCESS_MODEL_001.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-009 | ADMINISTRATOR_ENGINEER_TECHNICIAN_AUTHORITY_MODEL_001.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-010 | ADMINISTRATOR_ENGINEER_TECHNICIAN_ACCESS_RULE_002.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-011 | ADMINISTRATOR_ENGINEER_TECHNICIAN_ACCESS_RULE_003.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-012 | ADMINISTRATOR_ROLE_CATALOG_001.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-013 | ADMINISTRATOR_USERS_ROLES_CAPABILITIES_001.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-014 | ADMINISTRATOR_MENU_AND_ROLE_MODEL_001.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-015 | ADMINISTRATOR_MENU_STRUCTURE_001.md | ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-ARCH-016 | ADMINISTRATOR_USER_ROLE_ASSIGNMENT_UI_001.md | HMI/ARCH | 02_ARCHITECTURE/ADMINISTRATOR/ |
| DOC-IF-001 | C2_ICD_BASELINE_001.md | IF | 02_ARCHITECTURE/INTERFACES/C2/ |
| DOC-VER-001 | VERIFICATION_PLAN.md | VER | 05_VERIFICATION/PLAN/ |
| DOC-VER-002 | VERIFICATION_EVIDENCE_INDEX.md | EVD | 05_VERIFICATION/EVIDENCE/ |
| DOC-VER-003 | C2_VERIFICATION_CASES_001.md | VER/C2 | 05_VERIFICATION/C2/ |
| DOC-VER-004 | C2_VERIFICATION_CONFIGURATION_001.md | CFG/VER/C2 | 05_VERIFICATION/C2/ |
| DOC-VER-005 | C2_VERIFICATION_CONTROL_CLOSURE_001.md | CTRL/VER/C2 | 05_VERIFICATION/C2/ |
| DOC-VER-006 | C2_EXECUTION_PREREQUISITE_CHECK_001.md | CTRL/VER/C2 | 05_VERIFICATION/C2/ |
| DOC-VER-007 | C2_VERIFICATION_EXECUTION_RESULT_001.md | VER/RESULT/C2 | 05_VERIFICATION/C2/ |
| DOC-VER-008 | C2_EVIDENCE_INDEX_001.md | EVD/C2 | 05_VERIFICATION/C2/ |
| DOC-VER-009 | C2_QUANTITATIVE_PARAMETERS_BASIS_001.md | BASIS/VER/C2 | 05_VERIFICATION/C2/ |
| DOC-KB-001 | Самолетовождение_Черный_Кораблин_1973_KNOWLEDGE_BASE.md | KB | 00_PROJECT/ |
| DOC-KB-002 | Navigation_Knowledge_Map.md | KB | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-001 | NAVIGATION_DOCUMENT_MAP.md | MAP | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-002 | NAVIGATION_BASELINE_RECONCILIATION.md | RECON | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-003 | NAVIGATION_POSITION_MODULE_SPECIFICATION.md | MODULE | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-004 | NAVIGATION_VELOCITY_SPEED_MODULE_SPECIFICATION.md | MODULE | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-005 | NAVIGATION_HEADING_MODULE_SPECIFICATION.md | MODULE | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-006 | NAVIGATION_TRACK_COURSE_MODULE_SPECIFICATION.md | MODULE | 03_SYSTEM/NAVIGATION/ |
| DOC-NAV-007 | NAVIGATION_WIND_MODULE_SPECIFICATION.md | MODULE | 03_SYSTEM/NAVIGATION/ |

## 5. Project governance set

```text
00_PROJECT/GOVERNANCE/
├── BLUE_SKY_DECISIONS_LOG.md
├── BLUE_SKY_DOCUMENT_CONTROL_MAP.md
├── BLUE_SKY_PROJECT_STATE.md
├── BLUE_SKY_WORK_PLAN.md
├── CHANGELOG.md
├── CHANGE_AND_PROBLEM_PROCESS.md
├── DECISIONS.md
├── DOCUMENT_CONTROL_AND_BASELINE_PROCESS.md
├── MASTER_DOCUMENT_INDEX.md
├── PROJECT_RULES.md
├── PROJECT_WORK_ORDER.md
├── SOURCE_INDEX.md
└── TERMINOLOGY.md
```

## 6. Project configuration and knowledge

```text
00_PROJECT/CONFIGURATION/
├── CONFIGURATION_A_APPLICABILITY_MATRIX.md
├── CONFIGURATION_BASELINE.md
└── CONFIGURATION_ITEM_REGISTER.md

00_PROJECT/KNOWLEDGE/
├── PROJECT_KNOWLEDGE_BASE.md
└── NAVIGATION_KNOWLEDGE_REVIEW_001.md
```

## 7. Navigation working set

```text
03_SYSTEM/NAVIGATION/
├── NAVIGATION_DOCUMENT_MAP.md
├── NAVIGATION_BASELINE_RECONCILIATION.md
├── NAVIGATION_ALGORITHM.md
├── NAVIGATION_MATHEMATICAL_SPECIFICATION_001.md
├── NAVIGATION_POSITION_MODULE_SPECIFICATION.md
├── NAVIGATION_RULES.md
├── NAVIGATION_STATE_MODEL.md
├── NAVIGATION_TRACK_COURSE_MODULE_SPECIFICATION.md
├── NAVIGATION_VELOCITY_SPEED_MODULE_SPECIFICATION.md
├── NAVIGATION_WIND_MODULE_SPECIFICATION.md
├── NAVIGATION_HEADING_MODULE_SPECIFICATION.md
└── Navigation_Knowledge_Map.md

05_VERIFICATION/NAVIGATION/
├── NAVIGATION_TRACEABILITY_MATRIX_001.md
├── NAVIGATION_VERIFICATION_MODEL.md
└── TEST_VECTORS/
    └── NAVIGATION_TEST_VECTORS_001.md
```

Navigation materials are kept separated by role: system/module design, project knowledge/review, and verification. The Document Map and Baseline Reconciliation documents provide the cross-document linkage; they do not replace authoritative requirements, architecture or verification records.

## 8. C2 working set

C2 materials are separated by engineering role:

```text
01_REQUIREMENTS/REGULATORY/C2/
01_REQUIREMENTS/SYSTEM/C2/
01_REQUIREMENTS/SAFETY/C2/
01_REQUIREMENTS/TRACEABILITY/C2/
02_ARCHITECTURE/INTERFACES/C2/
05_VERIFICATION/
└── C2/
    ├── C2_VERIFICATION_CASES_001.md
    ├── C2_VERIFICATION_CONFIGURATION_001.md
    ├── C2_VERIFICATION_CONTROL_CLOSURE_001.md
    ├── C2_CONTROLLED_BASELINE_STATUS_001.md
    ├── C2_GAP_CLOSURE_PASS_001.md
    ├── C2_RECONCILIATION_PASS_002.md
    ├── C2_RECONCILIATION_PASS_003.md
    ├── C2_EXECUTION_PREREQUISITE_CHECK_001.md
    ├── C2_VERIFICATION_EXECUTION_RESULT_001.md
    ├── C2_EVIDENCE_INDEX_001.md
    └── C2_QUANTITATIVE_PARAMETERS_BASIS_001.md
08_HMI/C2/
```

The original controlled file contents are preserved; structural cleanup changes their repository location only.

## 9. HMI working set

```text
08_HMI/
└── C2/
    └── C2_HMI_ALLOCATION_001.md
```

Broken/empty AI interface artifact removed during cleanup. No valid source content was discarded.

## 10. Authoritative record rule

For each topic, exactly one record is designated authoritative at a given baseline.

Examples:

```text
Requirement wording
→ Master Requirements Register / controlled requirement record

Architecture decision
→ architecture controlled record

Hazard
→ HAZARD_LOG

Verification result
→ Verification Evidence Index + controlled evidence

Configuration
→ CONFIGURATION_BASELINE

Change
→ CHANGE REGISTER
```

Derived documents must link to the authoritative record.

## 11. Duplicate control

Before adding a document:

```text
Exact filename check
→ Title check
→ Type check
→ ID check
→ Topic check
→ Existing record check
```

If equivalent:

```text
UPDATE / LINK EXISTING RECORD
```

not:

```text
CREATE DUPLICATE
```

## 12. Archive rule

Only valid historical/repair materials are retained under:

```text
99_ARCHIVE/REPAIR_BACKUPS/
```

They are not working documents and must not be used as authoritative sources. Broken empty artifacts are removed rather than retained.

## 13. Obsidian

Obsidian remains the navigation/knowledge presentation layer over the same repository mirror.

There is no second independent documentation source. GitHub/main remains the controlled repository; Obsidian presents the synchronized working tree.

## 14. Cleanup status

Current structural cleanup pass:

```text
[✓] Requirements separated
[✓] Regulatory material separated
[✓] Safety material separated
[✓] Architecture separated
[✓] Interface control separated
[✓] Navigation system materials separated
[✓] Navigation verification materials separated
[✓] C2 materials separated by role
[✓] Certification materials separated
[✓] Project governance grouped
[✓] Project configuration grouped
[✓] Project knowledge grouped
[✓] Broken empty AI artifact removed
[✓] Obsolete .bak artifact removed from working tree
[✓] Master index paths updated
```

Structural changes preserve Git history. No valid project source was intentionally deleted in this pass.

## 15. Mandatory document integration rule

Every new document must be integrated into this structure before it is considered part of the project:

```text
CHECK EXISTING BASE
→ DETERMINE NEED
→ ASSIGN ID / NUMBER
→ ASSIGN TYPE / STATUS / VERSION
→ PLACE IN CORRECT LAYER
→ LINK SOURCES / REQUIREMENTS / ARCHITECTURE
→ LINK HMI / INTERFACES / VERIFICATION / CERTIFICATION AS APPLICABLE
→ UPDATE INDEX / TRACEABILITY
→ VERIFY INTEGRATION
→ COMMIT
```

## 16. Next rule

Do not create another parallel document when an existing controlled record can be updated.

For the current development sequence, work proceeds from the existing architecture into one block and one module at a time, with the corresponding requirements, design, HMI, verification and technical documentation maintained in their designated layers.

**Status: CONTROLLED WORKING INDEX — structure verified 2026-09-20; content coverage remains subject to ongoing reconciliation.**


## 17. Latest repository-wide documentation audit

`TRACEABILITY/REPOSITORY_DOCUMENTATION_AUDIT_REPORT_004.md` is the current repository-wide reconciliation update. Audit 003 remains preserved as historical evidence; Audit 004 is the current interpretation of repository state at HEAD `d020995c25838f25cac767d1fff481cb80ca8e6a`.

<details>
<summary>Уникальный текст исходной версии — не согласован с baseline</summary>

Источник: <code>PROJECT_KNOWLEDGE_IMPORT/00_PROJECT/MASTER_DOCUMENT_INDEX.md</code>; снимок GitHub-коммита <code>380657de</code>. Фрагменты сохранены для сверки и не меняют статус канонического текста.

<b>Раздел источника:</b> Introduction / metadata
<pre>
status: draft_for_agreement
</pre>

<b>Раздел источника:</b> 1. Назначение
<pre>
Единый реестр controlled documentation проекта BlueSky.
Этот индекс отвечает на вопрос:
</pre>

<b>Раздел источника:</b> 2. Source hierarchy
<pre>
## 2. Source hierarchy
</pre>

<b>Раздел источника:</b> 3. Controlled document classes
<pre>
## 3. Controlled document classes
| Class | Назначение |
|---|---|
| REG | Regulatory / official source |
| CERT | Certification |
| REQ | Requirements |
| SAF | Safety |
| ARCH | Architecture |
| DES | Design |
| IF | Interface |
| VER | Verification |
| EVD | Evidence |
| CFG | Configuration |
| CHG | Change / Problem |
| KB | Knowledge |
| OPS | Operational |
</pre>

<b>Раздел источника:</b> 4. Master document register
<pre>
## 4. Master document register
| Doc ID | Document | Class | Status | Primary role | Notes |
|---|---|---|---|---|---|
| DOC-CERT-001 | CERTIFICATION_BASIS.md | CERT | DRAFT_FOR_AGREEMENT | Certification basis | Must be mapped to verified external sources |
| DOC-REG-001 | REGULATORY_SOURCE_REGISTER.md | REG | DRAFT_FOR_AGREEMENT | Source register | Official-source verification required |
| DOC-CERT-002 | COMPLIANCE_MATRIX.md | CERT | DRAFT_FOR_AGREEMENT | Compliance mapping | Clause-level mapping pending |
| DOC-CERT-003 | CERTIFICATION_REQUIREMENTS_BASELINE.md | CERT | DRAFT_FOR_AGREEMENT | Certification requirements | Depends on verified basis |
| DOC-SAF-001 | SAFETY_REQUIREMENTS_BASELINE.md | SAF | DRAFT_FOR_AGREEMENT | Safety requirements | Must link to hazard analysis |
| DOC-SAF-002 | HAZARD_LOG.md | SAF | DRAFT_FOR_AGREEMENT | Hazard register | Risk methodology pending |
| DOC-SAF-003 | SAFETY_CASE.md | SAF | DRAFT_FOR_AGREEMENT | Safety argument | Evidence/acceptance pending |
| DOC-REQ-001 | REQUIREMENTS_TRACEABILITY_MATRIX.md | REQ | DRAFT_FOR_AGREEMENT | Requirements traceability | Consolidation with existing SYS-REQ required |
| DOC-VER-001 | VERIFICATION_EVIDENCE_INDEX.md | VER | DRAFT_FOR_AGREEMENT | Evidence index | Existing TEST records must be linked |
| DOC-CFG-001 | CONFIGURATION_BASELINE.md | CFG | DRAFT_FOR_AGREEMENT | Configuration | Baseline process pending |
| DOC-CHG-001 | CHANGE_AND_PROBLEM_PROCESS.md | CHG | DRAFT_FOR_AGREEMENT | Change control | Process definition |
| DOC-CHG-002 | DOCUMENT_CONTROL_AND_BASELINE_PROCESS.md | CHG | DRAFT_FOR_AGREEMENT | Document control | Master process |
| DOC-IF-001 | INTERFACE_CONTROL_DOCUMENT.md | IF | DRAFT_FOR_AGREEMENT | Interface control | Allocation pending |
| DOC-REQ-002 | SYSTEM_REQUIREMENTS_SPECIFICATION.md | REQ | DRAFT_FOR_AGREEMENT | System requirements | Must merge with existing requirements |
| DOC-ARCH-001 | SYSTEM_ARCHITECTURE_BASELINE.md | ARCH | DRAFT_FOR_AGREEMENT | Architecture baseline | Must link existing ARCH-DEC records |
| DOC-DES-001 | SYSTEM_DESIGN_DESCRIPTION.md | DES | DRAFT_FOR_AGREEMENT | Detailed design | Allocation pending |
| DOC-VER-002 | VERIFICATION_PLAN.md | VER | DRAFT_FOR_AGREEMENT | Verification planning | Must link existing TEST records |
| DOC-KB-001 | Самолетовождение_Черный_Кораблин_1973_KNOWLEDGE_BASE.md | KB | CONTROLLED_SOURCE_RECORD | Specialized source knowledge | Derived from original source |
| DOC-KB-002 | Navigation Knowledge Map | KB | EXISTING_PROJECT_RECORD | Navigation knowledge navigation | Existing project artefact |
</pre>

<b>Раздел источника:</b> 5. Existing project records
<pre>
## 5. Existing project records
The following classes must be incorporated rather than duplicated:
ARCH-DEC-*
SYS-REQ-*
TEST-*
Navigation Knowledge Map
Navigation Knowledge Review
Navigation State Model
Navigation Rules
Navigation Algorithm
Navigation Verification Model
Existing System Traceability
Existing design / safety records
Their exact inventory must be established from the project repository before final baseline.
</pre>

<b>Раздел источника:</b> 6. Authoritative record rule
<pre>
## 6. Authoritative record rule
→ ARCH-DEC record
</pre>

<b>Раздел источника:</b> 7. Status model
<pre>
## 7. Status model
DRAFT
UNDER REVIEW
AGREED
BASELINED
SUPERSEDED
ARCHIVED
Regulatory/authority acceptance is recorded separately.
</pre>

<b>Раздел источника:</b> 8. Duplicate control
<pre>
## 8. Duplicate control
</pre>

<b>Раздел источника:</b> 9. Document change control
<pre>
## 9. Document change control
Any material change requires:
Document
→ Change ID
→ Impact Assessment
→ Review
→ Verification if required
→ Baseline revision
</pre>

<b>Раздел источника:</b> 10. Obsidian
<pre>
## 10. Obsidian
Obsidian is the navigation/knowledge presentation layer.
Recommended:
00_PROJECT
├── Master Document Index
├── Master Requirements Register
├── Source Register
├── Hazard Log
├── Traceability
├── Verification
├── Configuration
└── Change Control
Obsidian notes should link to controlled records rather than become a second independent source of truth.
</pre>

<b>Раздел источника:</b> 11. Current gaps
<pre>
## 11. Current gaps
MDI-GAP-001 Exact repository inventory not imported into master index
MDI-GAP-002 Existing ARCH-DEC inventory requires linkage
MDI-GAP-003 Existing SYS-REQ inventory requires consolidation
MDI-GAP-004 Existing TEST inventory requires linkage
MDI-GAP-005 Final authority/status assignments pending
MDI-GAP-006 Official regulatory source verification pending
</pre>

<b>Раздел источника:</b> 12. Baseline rule
<pre>
## 12. Baseline rule
This index becomes the entry point for certification documentation once reviewed.
**Status: DRAFT_FOR_AGREEMENT**
</pre>

</details>
