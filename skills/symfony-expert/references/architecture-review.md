# Architecture Review

Reviews design quality independent of framework mechanics: SOLID, DDD, CQRS, coupling, cohesion,
event-driven boundaries, naming, and modularity.

Scan `src/` as a whole. Use `search_symbol` and `search_structural` to reason about structure,
not just individual files.

---

## 1. SOLID

**Check.**
- **SRP** — classes with many unrelated dependencies or "Manager"/"Helper" god-objects. A
  constructor pulling 6+ collaborators is a smell.
- **OCP** — long `switch`/`match` on a type that grows with each new case (candidate for
  strategy + tagged services).
- **LSP** — subtypes that throw on inherited methods or narrow return types incompatibly.
- **ISP** — fat interfaces forcing empty implementations.
- **DIP** — high-level services depending on concrete infrastructure instead of interfaces.

```
search_structural(pattern: "class $name$ { public function __construct($args$) { $body$ } }", fileType: "PHP")
```

**Why it matters.** SOLID violations concentrate change and risk. In Symfony, DIP + tagged
services are the idiomatic way to keep high-level code open for extension. See *DI Tags*.

**Example fix.** Replace a growing `switch ($type)` with an interface + `#[AutoconfigureTag]`
strategies injected as an iterable, resolved by a locator.

---

## 2. DDD tactical patterns (when the domain warrants it)

**Check.** For non-trivial domains, look for: entities vs value objects, aggregates with a clear
root, and domain logic living in the model rather than in services (anemic-model smell). Do **not**
impose DDD on a simple CRUD app.

**Why it matters.** An anemic model pushes invariants into services where they get duplicated and
bypassed. Rich models keep invariants next to the data. Match ceremony to domain complexity.

**Example fix.** Move validation of "an order total cannot be negative" from `OrderService` into
the `Order` entity's `addLine()` method.

---

## 3. CQRS (proportionate use)

**Check.** If the app already uses Messenger, note whether commands (writes) and queries (reads)
are separated. Read models can bypass the ORM via DTO projections. Flag heavyweight CQRS scaffolding
on a simple app (over-engineering is a finding too).

**Why it matters.** Separating reads from writes lets each side scale and optimize independently —
but only pays off past a certain complexity. See Symfony *Messenger* (command bus).

**Example fix.** Introduce a `Query`/`QueryHandler` pair returning a DTO for a heavy dashboard,
while leaving simple CRUD untouched.

---

## 4. Coupling

**Check.** Look for cross-module reach-through: a controller in module A newing up module B's
internals, static calls to concrete classes, and use of the container as a service locator.

```
search_regex(pattern: "new\\s+App\\\\", ...)     # direct instantiation of app services
```

**Why it matters.** Tight coupling makes modules impossible to change or test in isolation.
Depend on interfaces and inject them. See *Service Container*.

**Example fix.** Replace `new App\Billing\Invoicer()` with a constructor-injected
`InvoicerInterface`.

---

## 5. Cohesion & modularity

**Check.** Prefer feature/domain-oriented folders (`src/Billing/`, `src/Catalog/`) over purely
technical layering once the app grows. Flag "junk drawer" namespaces (`src/Service/` with 50
unrelated classes) and circular dependencies between modules.

**Why it matters.** High cohesion (related code together) plus low coupling (modules independent)
is the core of maintainability. Symfony's autowiring works fine with domain-oriented structure.

**Example fix.** Group `PriceCalculator`, `Discount`, and `TaxRate` under `src/Pricing/` with a
single public entry point.

---

## 6. Event-driven boundaries

**Check.** Cross-module side effects (email after registration, cache invalidation) should flow
through domain events / Messenger, not direct calls across modules. Flag synchronous cross-module
calls that create hidden coupling.

**Why it matters.** Events decouple the trigger from the reaction, so modules evolve independently.
See *EventDispatcher* and *Messenger*.

**Example fix.** Dispatch `UserRegistered` and let a subscriber in the mail module react, instead
of calling `Mailer` from the registration controller.

---

## 7. Naming

**Check.** Consistent, intention-revealing names: `*Controller`, `*Repository`, `*Voter`,
`*Handler`, `*Subscriber`, `*Factory`. Flag vague `Manager`, `Helper`, `Util`, `Data`, and
booleans/methods that don't read as intent.

**Why it matters.** Names are the primary documentation. Role suffixes let both humans and
autoconfigure/tagging find the right class. See *Best Practices* — naming.

**Example fix.** Rename `UserUtil` → `UserPasswordUpdater` (or split it) to reflect its single job.

---

## Report

Produce the standard report with a **note/grade**, the concrete design problems (with file
references), and a **refactoring plan** ordered from smallest safe change to largest. Explicitly
call out **over-engineering** as well as under-design — both hurt maintainability.

## External References

- Symfony Best Practices: https://symfony.com/doc/current/best_practices.html
- Service Container & DI Tags: https://symfony.com/doc/current/service_container/tags.html
- EventDispatcher: https://symfony.com/doc/current/components/event_dispatcher.html
- Messenger (command/query bus): https://symfony.com/doc/current/messenger.html
