---
name: symfony-expert
description: >-
  Expert Symfony review assistant for PhpStorm. Use when reviewing a Symfony
  project's architecture, Doctrine ORM usage, security, performance, or API
  Platform setup, or when asked for Symfony best practices, refactoring plans,
  or an N+1 / query audit. Works with Symfony 6/7 and PHP 8.2+.
---

# Symfony Expert

Structured, senior-level review workflows for Symfony 6/7 projects, powered by PhpStorm
inspections and semantic search. Each review produces a **score**, prioritized findings,
and concrete example fixes that cite official Symfony guidance.

This skill complements `php-project-guide` (foundational PHP/Symfony knowledge) and
`php-code-review` (file-level inspections). Use it when the user wants a **domain-focused
review of a whole Symfony project**, not a single file.

## When to Use

- The project depends on `symfony/framework-bundle` (Symfony 6 or 7).
- The user asks for a review of one of these domains:

  | Trigger phrase (examples) | Review | Reference |
  |---------------------------|--------|-----------|
  | "symfony review", "review my symfony app", "check conventions" | Conventions & structure | `references/symfony-review.md` |
  | "doctrine review", "N+1", "slow queries", "optimize queries" | Doctrine ORM & queries | `references/doctrine-review.md` |
  | "security review", "is my app secure", "check voters/firewalls" | Security | `references/security-review.md` |
  | "performance review", "app is slow", "cache audit" | Performance | `references/performance-review.md` |
  | "architecture review", "SOLID/DDD/CQRS", "coupling" | Architecture | `references/architecture-review.md` |
  | "api platform review", "check my API resources" | API Platform | `references/api-platform-review.md` |

- If the user asks for a broad "full review", run **Conventions**, then offer the other five.

## Phase 0: Detect and scope (always run first)

Before any review, confirm this is a Symfony project and gather context. Reuse the
PhpStorm MCP tools — do not guess versions from memory.

### 1. Confirm framework and versions

```
get_composer_dependencies(nameFilter: "symfony/*")
```

Read `symfony/framework-bundle` for the major version (6 vs 7). Also note `doctrine/orm`,
`api-platform/core` (or `api-platform/api-pack`), `symfony/messenger`, and the test framework.
If `symfony/framework-bundle` is absent, tell the user this skill targets Symfony projects and
stop.

```
get_php_project_config()
```

Confirm the PHP language level (this skill assumes 8.2+; features like readonly classes,
enums, and `#[\Override]` depend on it).

### 2. Map the project

```
find_files_by_glob(globPattern: "src/**/*.php")
```

Exclude `vendor/` and `var/` from every scan. For large projects (>200 files), scope to the
relevant subtree first (e.g. `src/Entity/` for Doctrine, `src/Security/` for security).

### 3. Announce scope

State which review you are running and which directories you will scan, then proceed to the
matching reference. **Do not fix anything during discovery.**

## Phase 1: Run the selected review

Open the matching `references/*.md` file and follow its checklist. Every reference is built the
same way:

1. **What to check** — concrete, tool-driven checks (which MCP tool, which pattern).
2. **Why it matters** — the rule's rationale, with an official Symfony/Doctrine reference.
3. **Example fix** — a minimal before/after.

Use these tools consistently across reviews:

| Tool | Use in reviews for |
|------|--------------------|
| `get_inspections` | Per-file quality/deprecation problems with quick fixes |
| `search_structural` | Semantic patterns (e.g. queries in loops, missing return types) — requires `fileType: "PHP"` |
| `search_regex` | Config/attribute patterns across YAML/PHP (e.g. `#[Route`, `access_control`) |
| `search_symbol` | Locate classes by role (`*Controller`, `*Repository`, `*Voter`) |
| `get_file_text_by_path` | Read `config/packages/*.yaml`, `security.yaml`, `services.yaml` |
| `get_run_configurations` | Discover PHPUnit configs before suggesting a test run |

## Phase 2: Report

Every review ends with the **same structured report** so results are comparable across runs:

```
Symfony <Domain> Review
───────────────────────────────
Scope:        <dirs / files scanned>
Score:        <0–100>  (<grade: A/B/C/D/F>)
Risk level:   <low / medium / high>   # security & performance only

Strengths
- <what the project already does well>

Findings (most impactful first)
[P0] <blocking issue>            file:line
[P1] <should fix>                file:line
[P2] <nice to have>              file:line

Recommendations
- <actionable, prioritized>

Refactoring plan
1. <ordered steps, smallest safe change first>
```

**Scoring rubric** (consistent across domains):

| Score | Grade | Meaning |
|-------|-------|---------|
| 90–100 | A | Idiomatic; only minor polish |
| 75–89  | B | Solid; a few important fixes |
| 60–74  | C | Works, but notable debt |
| 40–59  | D | Structural problems; refactor recommended |
| 0–39   | F | High risk; address before shipping |

## Phase 3: Fix (only on request)

Do **not** modify code during a review. If the user asks you to apply fixes:

1. Process the findings in priority order (P0 → P1 → P2).
2. Prefer `apply_quick_fix` when `get_inspections` offers one; otherwise edit with
   `replace_text_in_file` and re-inspect the file.
3. Re-run the relevant checks and report what changed.
4. Never run `composer update`, migrations, or the test suite automatically — suggest the exact
   command and let the user run it.

## Reference Documents

| Reference | Content |
|-----------|---------|
| `references/symfony-review.md` | Structure, services, autowiring, routing, DI, events, Messenger, forms, validation, cache |
| `references/doctrine-review.md` | N+1, fetch strategy, indexes, relations, cascades, query builder, repository design |
| `references/security-review.md` | AuthN/AuthZ, voters, firewalls, CSRF/XSS, password hashing, secrets, CORS, API security |
| `references/performance-review.md` | HTTP cache, Doctrine cache, OPcache, profiler, Twig, assets, autoloader, Messenger |
| `references/architecture-review.md` | SOLID, DDD, CQRS, coupling/cohesion, naming, modularity |
| `references/api-platform-review.md` | Resources, DTOs, providers/processors, filters, serialization groups, pagination, OpenAPI |
