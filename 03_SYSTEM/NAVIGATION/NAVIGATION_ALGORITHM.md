---
id: NAVIGATION-ALGORITHM-001
type: navigation_algorithm
status: draft_for_agreement
version: 0.2
parent: NAVIGATION-STATE-MODEL-001
authority: NAVIGATION-RULES-001; NAVIGATION-STATE-MODEL-001; NAVIGATION-MATH-SPEC-001
---

# Navigation Algorithm

## 1. Назначение

Документ описывает логический алгоритм Navigation на основе действующей модели состояния и правил. Он не является программной реализацией и не создаёт новую независимую базу требований.

## 2. Document relationships

```text
Knowledge
  ↓
Navigation State Model
  ↓
Navigation Rules
  ↓
Navigation Algorithm
  ↓
Navigation Mathematical Specification
  ↓
Module Specifications
  ↓
Verification Model / Test Vectors
```

Системная граница и authority берутся из `02_ARCHITECTURE/SYSTEM/AVIATION_SYSTEM_DEFINITION.md`. Идентичность требований берётся из `01_REQUIREMENTS/SYSTEM/MASTER_REQUIREMENTS_REGISTER.md`.

## 3. Algorithm boundary

```text
INPUT SOURCES
    ↓
SOURCE VALIDATION
    ↓
NAVIGATION STATE
    ↓
REFERENCE FRAME
    ↓
PLANNED ROUTE / ACTIVE WP
    ↓
WIND / ENVIRONMENT
    ↓
COURSE / TRACK / HEADING RELATION
    ↓
DERIVED NAVIGATION VALUES
    ↓
DEVIATION / FEASIBILITY
    ↓
QUALITY ASSESSMENT
    ↓
REVALIDATION
    ↓
NAVIGATION OUTPUT
```

Navigation output является входом validation/planning и не является execution authority.

## 4. Input acquisition

Собираются доступные:

```text
Position
Altitude
Heading
Track
Airspeed
Groundspeed
Wind
Time
Route
Active WP
Mission state
Communication state
Resource / energy state
Navigation source metadata
```

Наличие поля не означает его validity.

## 5. Source validation

Для критического значения определяются:

```text
Source
Timestamp
Freshness
Validity
Confidence
```

Классы качества:

```text
VALID
DEGRADED
STALE
INVALID
UNAVAILABLE
```

## 6. Reference frame

Перед сравнением направлений определяется reference frame:

```text
TRUE
MAGNETIC
COMPASS
```

Преобразование между frame должно быть явным.

## 7. Navigation state construction

Состояние строится в существующей модели:

```text
PLANNED
ACTUAL
DERIVED
QUALITY
```

При необходимости допускается отдельное `SIMULATED` состояние; оно не становится `ACTUAL` без фактического подтверждения.

## 8. Intended path

Для активного сегмента:

```text
Current Position
+
Active WP
+
Next WP / Route Geometry
→ Intended Course
```

Точная геометрия определяется соответствующей Route/Geometry спецификацией, а не этим документом.

## 9. Wind relationship

При валидном Wind:

```text
Desired Course
+
Wind Vector
+
Airspeed
→ Wind Correction
→ Heading
→ Resulting Track / Groundspeed
```

Базовое векторное соотношение и математические определения принадлежат `NAVIGATION-MATH-SPEC-001`.

## 10. Actual navigation state

Определяются фактические:

```text
Position
Heading
Track
Airspeed
Groundspeed
```

Измеренные, оценочные и производные значения сохраняют соответствующую provenance.

## 11. Deviation

```text
ACTUAL
↔
PLANNED
```

Могут рассчитываться:

```text
Cross Track Error
Along Track Position
Course / Track Difference
Heading / Intended Direction Difference
Altitude Deviation
Speed Deviation
Time / ETA Deviation
```

Точные формулы и знаковые соглашения определяются `NAVIGATION-MATH-SPEC-001`.

## 12. Navigation quality

Качество оценивается отдельно от геометрии.

```text
VALID
DEGRADED
STALE
INVALID
UNAVAILABLE
```

Критические изменения качества передаются в соответствующий impact/revalidation контур.

## 13. Route feasibility

Оценка выполняется с учётом доступных:

```text
Position
Altitude
Track
Groundspeed
Wind
Energy
Communication
Environment
Constraints
Mission state
```

Результат:

```text
FEASIBLE
DEGRADED
NOT FEASIBLE
UNKNOWN
```

## 14. Material change and revalidation

```text
STATE CHANGE
→ IMPACT ASSESSMENT
→ REVALIDATION when required
```

При необходимости адаптации:

```text
GENERATE OPTIONS
→ SIMULATE / ANALYZE
→ VALIDATE
→ SELECT / APPROVE
→ EXECUTE
```

Authority chain определяется системной архитектурой и не переопределяется Navigation.

## 15. Navigation outputs

```text
Current Navigation State
Route Deviation
Navigation Quality
Wind / Drift Information
WCA
Track / Course Relationship
Route Feasibility
Return Feasibility
Revalidation Trigger
```

Выходы сохраняют provenance и quality.

## 16. Dynamic Return

```text
CURRENT NAVIGATION STATE
+
ENERGY / RESOURCE STATE
+
COMMUNICATION
+
ENVIRONMENT
+
MISSION CONSTRAINTS
→ RETURN FEASIBILITY
```

При существенном ухудшении:

```text
DETECT
→ CLASSIFY
→ REVALIDATE
→ UPDATE RETURN PLAN
```

## 17. Multi-UAV

Для каждого БВС сохраняется:

```text
UAV[i].NavigationState
```

Fleet coordination потребляет индивидуальные состояния и не уничтожает их provenance.

## 18. Failure / degraded handling

Различаются:

```text
Missing
Stale
Invalid
Conflicting
Degraded
```

Критическое отсутствие/недостоверность приводит к impact assessment, а не к молчаливой подстановке.

## 19. Algorithm invariants

1. `PLANNED ≠ ACTUAL`.
2. `SIMULATED ≠ ACTUAL`.
3. `Course ≠ Heading ≠ Track`.
4. `Airspeed ≠ Groundspeed`.
5. Reference frame explicit.
6. Derived values retain derived provenance.
7. Invalid/stale data is not silently treated as valid.
8. Navigation State is not execution authority.
9. Safety constraints cannot be overridden by optimization.
10. AI proposal cannot independently authorize material execution.
11. Individual UAV states remain distinct.
12. Material state changes can require revalidation.

## 20. Mathematical authority

Не дублировать здесь окончательные формулы. Использовать:

`03_SYSTEM/NAVIGATION/NAVIGATION_MATHEMATICAL_SPECIFICATION_001.md`

Открытые параметры остаются там в статусе `TBD` до отдельного решения.

## 21. Verification authority

Проверка алгоритма выполняется через:

`05_VERIFICATION/NAVIGATION/NAVIGATION_VERIFICATION_MODEL.md`

и существующие test vectors:

`05_VERIFICATION/NAVIGATION/TEST_VECTORS/NAVIGATION_TEST_VECTORS_001.md`

Новая проверка создаётся только при отсутствии существующего покрытия.

## 22. Requirements / architecture linkage

Requirements identity:

`01_REQUIREMENTS/SYSTEM/MASTER_REQUIREMENTS_REGISTER.md`

System boundary / functional architecture:

`02_ARCHITECTURE/SYSTEM/AVIATION_SYSTEM_DEFINITION.md`

Navigation requirement candidates `NAV-REQ-*` не становятся baseline автоматически; allocation выполняется через reconciliation.

## 23. Safety boundary

```text
NAVIGATION
    ↓
MISSION VALIDATION
    ↓
READINESS
    ↓
SAFETY GATE
    ↓
AUTHORIZATION
    ↓
C++ CORE
    ↓
EXECUTION
```

Navigation не обходит Mission Validation, Readiness, Safety Gate или требуемое approval.

## 24. External aviation reference

Для терминологической сверки используется FAA PHAK Chapter 16. Этот внешний материал является сравнительным техническим источником и не заменяет российскую certification basis проекта.

## 25. Status

**DRAFT_FOR_AGREEMENT**

Следующий этап — закрытие математических TBD, точное requirement allocation и formal verification allocation; затем переход к Software Design.

<details>
<summary>Уникальный текст исходной версии — не согласован с baseline</summary>

Источник: <code>PROJECT_KNOWLEDGE_IMPORT/00_PROJECT/NAVIGATION_ALGORITHM.md</code>; снимок GitHub-коммита <code>380657de</code>. Фрагменты сохранены для сверки и не меняют статус канонического текста.

<b>Раздел источника:</b> Introduction / metadata
<pre>
authority: derived_from_agreed_navigation_rules
</pre>

<b>Раздел источника:</b> 1. Status
<pre>
## 1. Status
Базовые навигационные положения и различение Course / Heading / Track / Drift / Airspeed / Groundspeed согласованы как основа модели.
Этот документ описывает **логический алгоритм**, а не программную реализацию.
Современный внешний источник FAA подтверждает wind-triangle relationship: desired course, heading/airspeed, wind и actual ground track/groundspeed являются различными элементами. urlFAA PHAK Chapter 16 — Navigationhttps://www.faa.gov/sites/faa.gov/files/18_phak_ch16.pdf
</pre>

<b>Раздел источника:</b> 2. Algorithm boundary
<pre>
## 2. Algorithm boundary
Navigation output is an input to validation and planning components. It is not direct execution authority.
</pre>

<b>Раздел источника:</b> 3. Step 1 — Acquire inputs
<pre>
## 3. Step 1 — Acquire inputs
Collect available:
No value is assumed valid merely because a field exists.
</pre>

<b>Раздел источника:</b> 4. Step 2 — Validate source data
<pre>
## 4. Step 2 — Validate source data
For every critical value determine:
Classify:
Invalid or unavailable data shall not silently be substituted with an assumed value.
</pre>

<b>Раздел источника:</b> 5. Step 3 — Establish reference frame
<pre>
## 5. Step 3 — Establish reference frame
Before comparing directional values, determine the applicable reference frame.
Do not compare or combine values from different reference frames without an explicit transformation.
</pre>

<b>Раздел источника:</b> 6. Step 4 — Establish navigation state
<pre>
## 6. Step 4 — Establish navigation state
Construct:
</pre>

<b>Раздел источника:</b> Planned
<pre>
### Planned
Intended Course
Planned Altitude
Planned Speed
</pre>

<b>Раздел источника:</b> Actual
<pre>
### Actual
Navigation Source
</pre>

<b>Раздел источника:</b> Derived
<pre>
### Derived
Drift Angle
Wind Correction Angle
Deviation
ETA
</pre>

<b>Раздел источника:</b> 7. Step 5 — Determine intended path
<pre>
## 7. Step 5 — Determine intended path
For the active route segment:
The exact course definition depends on the route segment and remains subject to the project&apos;s route-generation rules.
</pre>

<b>Раздел источника:</b> 8. Step 6 — Apply wind relationship
<pre>
## 8. Step 6 — Apply wind relationship
Where wind data is valid:
The wind triangle is the conceptual model.
FAA material explicitly distinguishes heading/airspeed, wind, and ground track/groundspeed. urlFAA Chapter 16 Navigationhttps://www.faa.gov/sites/faa.gov/files/18_phak_ch16.pdf
The algorithm must not assume that Course = Heading when wind is present.
</pre>

<b>Раздел источника:</b> 9. Step 7 — Determine actual navigation state
<pre>
## 9. Step 7 — Determine actual navigation state
From available actual sources determine:
Actual Position
Actual Heading
Actual Track
Actual Airspeed
Actual Groundspeed
If a value is estimated or derived rather than measured, preserve that provenance.
</pre>

<b>Раздел источника:</b> 10. Step 8 — Calculate navigation deviations
<pre>
## 10. Step 8 — Calculate navigation deviations
Compare:
Potential outputs:
Heading / Desired Direction Difference
The exact sign convention and numerical formulas are not fixed in this document until the corresponding project geometry and coordinate rules are approved.
</pre>

<b>Раздел источника:</b> 11. Step 9 — Evaluate navigation quality
<pre>
## 11. Step 9 — Evaluate navigation quality
Navigation quality is evaluated separately from navigation geometry.
Example:
VALID + small deviation
→ normal navigation
DEGRADED + acceptable deviation
→ continue with degraded status if permitted
STALE / INVALID / UNAVAILABLE critical data
→ determine operational impact
→ revalidation or other defined response
No automatic safety conclusion is made solely from one navigation field.
</pre>

<b>Раздел источника:</b> 12. Step 10 — Evaluate route feasibility
<pre>
## 12. Step 10 — Evaluate route feasibility
Use the current state to evaluate whether the active route remains feasible.
Inputs may include:
Output:
</pre>

<b>Раздел источника:</b> 13. Step 11 — Detect material change
<pre>
## 13. Step 11 — Detect material change
Detect changes in:
- actual position;
- route deviation;
- navigation-source quality;
- wind/environment;
- energy/resource state;
- communication;
- route or WP;
- mission constraints.
Classify the change before deciding what to do.
NO MATERIAL CHANGE
OPERATIONAL
MISSION-IMPACTING
SAFETY-IMPACTING
APPROVAL-REQUIRED
This follows the existing project runtime-adaptation model rather than inventing a separate navigation authority.
</pre>

<b>Раздел источника:</b> 14. Step 12 — Revalidation
<pre>
## 14. Step 12 — Revalidation
For material changes:
→ EVALUATE
If a new route or adaptation is required:
The project already defines this controlled adaptation chain.
</pre>

<b>Раздел источника:</b> 15. Step 13 — Navigation outputs
<pre>
## 15. Step 13 — Navigation outputs
Navigation subsystem may provide:
Outputs must retain provenance and quality information.
</pre>

<b>Раздел источника:</b> 16. Step 14 — Safety boundary
<pre>
## 16. Step 14 — Safety boundary
Navigation does not bypass:
- Mission Validation;
- Readiness;
- Safety Engine;
- operator approval where required.
</pre>

<b>Раздел источника:</b> 17. Dynamic Return branch
<pre>
## 17. Dynamic Return branch
At every relevant state update:
If return feasibility materially degrades:
The return calculation must remain tied to the actual current state of the specific UAV.
</pre>

<b>Раздел источника:</b> 18. Multi-UAV branch
<pre>
## 18. Multi-UAV branch
For each UAV:
is maintained independently.
Fleet-level coordination consumes individual states:
UAV-1 State
UAV-2 State
...
UAV-N State
Fleet Coordination
Fleet state must not erase individual navigation state.
</pre>

<b>Раздел источника:</b> 19. Failure / degraded data handling
<pre>
## 19. Failure / degraded data handling
The algorithm shall distinguish:
A critical missing/invalid value triggers impact assessment rather than silent substitution.
If the resulting state affects mission feasibility or safety:
→ REVALIDATION
</pre>

<b>Раздел источника:</b> 20. Algorithm invariants
<pre>
## 20. Algorithm invariants
The following are invariants:
5. Reference frame must be explicit.
11. Individual UAV states remain distinct in fleet coordination.
</pre>

<b>Раздел источника:</b> 21. Open mathematical specifications
<pre>
## 21. Open mathematical specifications
Not silently fixed here:
- coordinate reference system;
- altitude datum;
- units;
- precision;
- exact WCA formula and applicability;
- exact Drift Angle convention/sign;
- Cross Track Error sign convention;
- source-fusion algorithm;
- navigation-source priority;
- stale thresholds;
- confidence calculation;
- route-segment course definition;
- turn anticipation model.
These belong to the next formal specification layer.
</pre>

<b>Раздел источника:</b> 22. Verification model
<pre>
## 22. Verification model
The algorithm must eventually be verified against at least:
Nominal navigation
Crosswind
Headwind / tailwind
Changing wind
Route deviation
WP transition
Stale navigation data
Invalid navigation data
Missing navigation data
Conflicting navigation sources
Communication degradation
Energy degradation
Dynamic Return degradation
Multi-UAV interaction
Material runtime adaptation
Safety-gate rejection
Verification shall preserve:
INPUT
→ NAVIGATION STATE
→ CALCULATION
→ RESULT
→ VALIDATION
→ DECISION
</pre>

<b>Раздел источника:</b> 23. Status
<pre>
## 23. Status
This is the first logical navigation algorithm derived from the agreed Navigation Knowledge / State / Rules chain.
It is not yet implementation code and does not define unresolved mathematical conventions.
Next formal layer:
NAVIGATION ALGORITHM
→ NAVIGATION VERIFICATION MODEL
→ SOFTWARE DESIGN
→ C++ IMPLEMENTATION
</pre>

</details>
