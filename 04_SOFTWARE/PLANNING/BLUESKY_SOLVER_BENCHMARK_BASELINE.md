# BlueSky PRO — Solver Benchmark Baseline

**Status:** IMPLEMENTATION BASELINE — P0

## Purpose

Measure solver performance and solution quality on the same normalized planning problem. The benchmark is an engineering measurement tool for the orchestrator; it is not a safety approval mechanism.

## A* comparison modes

A* shall be measured with:

1. zero heuristic — correctness/reference mode;
2. spatial admissible heuristic — performance mode.

The spatial heuristic is admissible only when the graph cost model guarantees that edge cost is not less than the corresponding geometric lower bound.

## Dijkstra baseline

Dijkstra is the optimal-cost reference for non-negative edge costs. Its result is used to verify that A* with an admissible heuristic preserves optimality on the benchmark graph.

## Metrics

For each solver run record:

- wall-clock time;
- nodes expanded;
- edges evaluated;
- candidate generation time;
- route cost;
- route length where available;
- estimated energy;
- estimated reserve;
- feasibility state;
- timeout/cancellation state.

## Test classes

The benchmark shall include at least:

- small graph — functional correctness;
- medium graph — normal planning workload;
- large graph — scalability;
- constrained graph — obstacle/restricted-edge filtering;
- sparse graph;
- dense graph;
- repeated start/goal pairs;
- cases where the heuristic strongly reduces search;
- cases where the heuristic provides little benefit.

## Acceptance

A benchmark run shall verify:

- A* and Dijkstra return the same optimal route cost where the A* heuristic is admissible;
- zero-heuristic A* agrees with Dijkstra on route cost;
- spatial-heuristic A* agrees with Dijkstra on route cost under its admissibility condition;
- the spatial heuristic reduces or does not materially increase search work for applicable graphs;
- timeout and cancellation do not produce a false `Feasible` result;
- results remain reproducible for identical inputs and solver versions.

## Orchestrator use

Benchmark measurements feed solver-selection metadata and performance models. They must not override hard constraints or final safety validation.

The orchestrator may prefer A* over Dijkstra when measured performance is better for the current problem class, while retaining Dijkstra as a reference/fallback where appropriate.

<details>
<summary>Уникальный текст исходной версии — не согласован с baseline</summary>

Источник: <code>04_SOFTWARE/PLANNING/tests/BLUESKY_SOLVER_BENCHMARK_BASELINE.md</code>; снимок GitHub-коммита <code>380657de</code>. Фрагменты сохранены для сверки и не меняют статус канонического текста.

<b>Раздел источника:</b> BlueSky PRO — Solver Benchmark Baseline
<pre>
**Status:** VERIFICATION BASELINE — P0
</pre>

<b>Раздел источника:</b> Purpose
<pre>
Provide a repeatable first benchmark for solvers implementing the common Solver Contract.
</pre>

<b>Раздел источника:</b> First benchmark
<pre>
## First benchmark
The initial test compares **A*** and **Dijkstra** on the same normalized planning graph, with identical start and goal nodes.
The test verifies:
- both solvers are eligible for the same point-to-point problem;
- both return a feasible candidate;
- both produce the same route cost;
- both produce the same route on the deterministic test graph;
- both respect the common execution budget;
- the common candidate evaluator can select an admissible result.
</pre>

<b>Раздел источника:</b> Important interpretation
<pre>
## Important interpretation
The benchmark is a **correctness and integration test**, not yet a production performance claim. Runtime measured on a small synthetic graph cannot establish which solver is faster for operational missions.
</pre>

<b>Раздел источника:</b> Production benchmark requirements
<pre>
## Production benchmark requirements
Future benchmark sets shall vary:
- graph size;
- obstacle density;
- route complexity;
- mission geometry;
- number of vehicles;
- wind scenarios;
- energy constraints;
- solver time budgets.
Metrics shall include:
- wall-clock preparation time;
- nodes/edges evaluated;
- memory consumption;
- candidate quality;
- energy estimate;
- reserve margin;
- feasibility rate;
- timeout rate;
- reproducibility.
</pre>

<b>Раздел источника:</b> Decision rule
<pre>
## Decision rule
Benchmark data informs solver selection and orchestration, but never overrides hard safety constraints. Solver selection is workload-dependent; no global statement that one algorithm is universally best is permitted.
</pre>

<b>Раздел источника:</b> Current test
<pre>
## Current test
Source:
`astar_dijkstra_benchmark.cpp`
Expected result:
`Benchmark: PASS`
The first implementation uses a zero heuristic for A*, making it equivalent to Dijkstra in search ordering. This is intentional for the initial shared-correctness test; a subsequent benchmark shall use an admissible spatial heuristic to measure the expected A* advantage on suitable route graphs.
</pre>

</details>
