# Symfony Conventions & Structure Review

Reviews how well a project follows Symfony's recommended conventions: structure, services,
autowiring, routing, dependency injection, events, Messenger, forms, validation, and caching.

Scan `src/`, `config/`, and `templates/`. Exclude `vendor/` and `var/`.

---

## 1. Directory structure and naming

**Check.** Confirm the standard layout (`src/Controller`, `src/Entity`, `src/Repository`,
`src/Service` or domain folders, `config/packages`, `templates/`). Use
`find_files_by_glob(globPattern: "src/**/*.php")` and `search_symbol` for `*Controller`,
`*Repository`.

**Why it matters.** Symfony's flat, predictable structure lets autowiring and auto-registration
work without manual configuration. Non-standard placement forces explicit service wiring and
confuses newcomers. See Symfony *Best Practices* — "Use the Default Directory Structure".

**Example fix.** Move a service out of `src/Controller/` into `src/Service/`; controllers should
only orchestrate.

---

## 2. Controllers: thin and typed

**Check.** Controllers should extend `AbstractController`, return `Response`, and delegate logic
to services. Flag controllers with business logic, direct SQL, or missing return types.

```
search_structural(pattern: "class $name$Controller extends AbstractController { $body$ }", fileType: "PHP")
```

Also run `get_inspections` on each controller for missing return types and unused injections.

**Why it matters.** Fat controllers are hard to test and reuse. Symfony recommends controllers
stay thin and push logic into services (*Best Practices* — "Controllers").

**Example fix.**

```php
// Before: logic in the controller
#[Route('/orders', methods: ['POST'])]
public function create(Request $request): Response
{
    $order = new Order();
    // 30 lines of parsing + persistence...
}

// After: delegate to a service
public function create(Request $request, OrderFactory $factory): Response
{
    $order = $factory->createFromRequest($request);
    return $this->json($order, Response::HTTP_CREATED);
}
```

---

## 3. Services, autowiring, and dependency injection

**Check.**
- Read `config/services.yaml`. The default block should enable `autowire: true`,
  `autoconfigure: true`, and register `App\` from `src/`.
- Flag constructor injection replaced by `$this->get(...)` / service locators pulled without need.
- Prefer constructor **property promotion** for dependencies (PHP 8+).
- Flag public services declared only to fetch them manually.

```
get_file_text_by_path(pathInProject: "config/services.yaml")
search_regex(pattern: "->get\\(['\"]", ...)   # service-locator smell in app code
```

**Why it matters.** Autowiring by type-hint is the idiomatic path; manual wiring and public
services increase coupling and defeat the container's compile-time checks. See *Service Container*
and *Best Practices* — "Use Autowiring".

**Example fix.**

```php
// Idiomatic constructor injection with promotion
public function __construct(
    private readonly OrderRepository $orders,
    private readonly MessageBusInterface $bus,
) {}
```

---

## 4. Routing

**Check.** Prefer PHP attributes on controllers over scattered YAML. Every route should have an
explicit `name` and `methods`. Look for duplicate paths and missing HTTP methods.

```
search_regex(pattern: "#\\[Route\\(", ...)
```

Cross-check with `php bin/console debug:router` (suggest it; do not run automatically).

**Why it matters.** Attribute routing keeps the URL next to its action and is the current Symfony
default. Explicit `methods` prevents a `GET` handler from silently accepting `POST`.

**Example fix.**

```php
#[Route('/users/{id<\d+>}', name: 'user_show', methods: ['GET'])]
public function show(User $user): Response { /* ... */ }
```

---

## 5. Configuration

**Check.** Environment-specific values belong in `.env` / secrets, not hardcoded. Parameters in
`config/services.yaml` should be typed and documented. Flag `config/packages/*.yaml` overrides
that duplicate framework defaults.

**Why it matters.** Config-as-code with env vars enables the same build to run across
environments (12-factor). Hardcoded values leak between prod and dev.

**Example fix.** Replace a hardcoded API host with `%env(API_HOST)%` and document it in `.env`.

---

## 6. Events and EventSubscribers

**Check.** Prefer `EventSubscriberInterface` (self-describing, versionable) over listeners wired
in YAML. Confirm subscribers live in `src/EventSubscriber/` and return correct event maps.

```
search_symbol(query: "EventSubscriber")
```

**Why it matters.** Subscribers keep the event→method mapping in the class itself, which is
easier to discover and test than YAML `kernel.event_listener` tags.

**Example fix.**

```php
public static function getSubscribedEvents(): array
{
    return [KernelEvents::EXCEPTION => 'onKernelException'];
}
```

---

## 7. Messenger

**Check.** Messages should be simple, immutable DTOs; handlers use `#[AsMessageHandler]`. Verify
`config/packages/messenger.yaml` routes commands to a transport (async) rather than handling
everything synchronously. Flag handlers with side effects that are not idempotent.

**Why it matters.** Offloading slow work (email, exports) to an async transport keeps requests
fast and resilient. Idempotent handlers survive retries. See *Messenger* docs.

**Example fix.**

```yaml
# config/packages/messenger.yaml
framework:
    messenger:
        routing:
            'App\Message\SendWelcomeEmail': async
```

---

## 8. Forms and validation

**Check.** Form types belong in `src/Form/`; validation lives as `#[Assert\*]` attributes on the
entity/DTO, not inside controllers. Confirm forms set `data_class` and CSRF stays enabled.

```
search_regex(pattern: "Assert\\\\", ...)
```

**Why it matters.** Centralizing constraints on the model means every entry point (form, API,
command) validates consistently. See *Validation* and *Forms* docs.

**Example fix.**

```php
#[Assert\NotBlank]
#[Assert\Email]
private string $email;
```

---

## 9. Caching

**Check.** Application cache should use the PSR-6/PSR-16 `CacheInterface` via autowiring, with
explicit pools in `config/packages/cache.yaml`. Flag static arrays or `apcu_*` calls used as an
ad-hoc cache.

**Why it matters.** The cache component gives you stampede protection, taggable invalidation, and
swappable adapters (filesystem→Redis) without code changes. See *Cache* docs.

**Example fix.**

```php
public function getRates(): array
{
    return $this->cache->get('rates', function (ItemInterface $item) {
        $item->expiresAfter(3600);
        return $this->fetchRates();
    });
}
```

---

## Report

Produce the standard **Symfony Review** report (see `SKILL.md` → Phase 2). Weight the score
toward controllers/services/DI (structural), then routing/config, then forms/cache (polish).

## External References

- Symfony Best Practices: https://symfony.com/doc/current/best_practices.html
- Service Container: https://symfony.com/doc/current/service_container.html
- Routing: https://symfony.com/doc/current/routing.html
- Messenger: https://symfony.com/doc/current/messenger.html
- Validation: https://symfony.com/doc/current/validation.html
- Cache: https://symfony.com/doc/current/cache.html
