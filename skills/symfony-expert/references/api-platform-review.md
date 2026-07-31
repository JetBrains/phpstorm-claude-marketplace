# API Platform Review

Reviews API Platform (v3+) usage: resources, DTOs, state providers/processors, filters,
serialization groups, validation, pagination, OpenAPI/Hydra documentation, and security.

Only run this review if `api-platform/core` (or `api-platform/api-pack`) is present — confirm via
`get_composer_dependencies(nameFilter: "api-platform/*")`. Scan `src/Entity/`, `src/ApiResource/`,
`src/State/`, and `src/Dto/`.

---

## 1. Resources

**Check.** Resources are declared with `#[ApiResource]` on an entity or a dedicated resource
class. Verify explicit `operations` (Get/GetCollection/Post/Put/Patch/Delete) rather than exposing
everything by default. Flag entities exposed directly with no thought to which operations are safe.

```
search_regex(pattern: "#\\[ApiResource", ...)
```

**Why it matters.** Auto-exposing all operations on a persistence entity leaks internal fields and
unwanted write paths. Declare only the operations you intend. See API Platform *Operations*.

**Example fix.**

```php
#[ApiResource(operations: [new Get(), new GetCollection(), new Post()])]
class Book { /* ... */ }
```

---

## 2. DTOs vs entities

**Check.** For non-trivial APIs, prefer input/output **DTOs** decoupled from Doctrine entities
(`input:`/`output:` on the operation). Flag APIs where the persistence model *is* the public
contract and changes would break clients.

**Why it matters.** Coupling the API contract to the database schema means every migration risks
breaking consumers. DTOs give you a stable, intentional contract. See *DTO / Data Transfer Objects*.

**Example fix.**

```php
#[ApiResource(operations: [new Post(input: CreateBookInput::class, output: BookOutput::class)])]
```

---

## 3. State providers & processors

**Check.** Custom read logic belongs in a `ProviderInterface`; custom write logic in a
`ProcessorInterface`. Flag business logic stuffed into entities, controllers, or serializer
listeners instead. Confirm processors delegate persistence to the decorated Doctrine processor.

**Why it matters.** Providers/processors are API Platform's official extension points; using them
keeps the request lifecycle predictable and testable. See *State Providers* / *State Processors*.

**Example fix.**

```php
final class BookProcessor implements ProcessorInterface
{
    public function __construct(private ProcessorInterface $persistProcessor) {}
    public function process(mixed $data, Operation $op, array $uriVars = [], array $ctx = []): mixed
    {
        // domain logic...
        return $this->persistProcessor->process($data, $op, $uriVars, $ctx);
    }
}
```

---

## 4. Filters

**Check.** Collection endpoints that need querying should declare filters
(`SearchFilter`, `OrderFilter`, `RangeFilter`, `DateFilter`). Flag hand-rolled query parsing in
providers where a built-in filter exists, and unindexed filtered fields (see `doctrine-review.md`).

**Why it matters.** Built-in filters are documented in OpenAPI automatically and reuse Doctrine
safely. See *Filters*.

**Example fix.**

```php
#[ApiFilter(SearchFilter::class, properties: ['title' => 'partial', 'author' => 'exact'])]
```

---

## 5. Serialization groups

**Check.** Every resource should define read/write groups (`normalizationContext`,
`denormalizationContext`) so responses expose only intended fields and writes accept only allowed
ones. Flag resources with no groups (full-object exposure) and sensitive fields in read groups.

**Why it matters.** Without groups, internal fields (password hashes, flags) can leak or be
mass-assigned. Groups are the primary field-level contract. See *Serialization*.

**Example fix.**

```php
#[ApiResource(
    normalizationContext: ['groups' => ['book:read']],
    denormalizationContext: ['groups' => ['book:write']],
)]
class Book {
    #[Groups(['book:read', 'book:write'])] public string $title;
    #[Groups(['book:read'])] public \DateTimeImmutable $createdAt; // read-only
}
```

---

## 6. Validation

**Check.** Input validation uses `#[Assert\*]` on the resource/DTO, run automatically by API
Platform before the processor. Flag manual validation inside processors that duplicates
constraints, and missing constraints on required inputs.

**Why it matters.** Declarative constraints validate consistently and surface as structured
`422` violations (and in OpenAPI). See *Validation*.

**Example fix.**

```php
#[Assert\NotBlank]
#[Assert\Isbn]
#[Groups(['book:write'])]
public string $isbn;
```

---

## 7. Pagination

**Check.** Collection operations should keep pagination enabled with a sane `itemsPerPage` and a
`maximum_items_per_page` cap. Flag `paginationEnabled: false` on large collections and uncapped
client-controlled page sizes.

**Why it matters.** Unpaginated or uncapped collections let a single request hydrate an entire
table — a memory and DoS risk. See *Pagination*.

**Example fix.**

```php
#[ApiResource(paginationItemsPerPage: 30, paginationMaximumItemsPerPage: 100)]
```

---

## 8. OpenAPI & Hydra documentation

**Check.** Operations should have meaningful descriptions/summaries; custom operations declare
their `openapi` context. Verify `/docs` (Swagger UI) and the JSON-LD/Hydra output are coherent.
Flag undocumented custom endpoints.

**Why it matters.** The generated OpenAPI/Hydra docs are the API's contract for consumers and
tooling; gaps make the API hard to consume correctly. See *OpenAPI Specification Support*.

**Example fix.** Add `openapiContext: ['summary' => 'Publish a book']` to a custom operation.

---

## 9. Security

**Check.** Use `security:` / `securityPostDenormalize:` expressions on operations and
per-property security where needed. Confirm the API firewall is `stateless: true` (see
`security-review.md`). Flag write operations with no security expression.

**Why it matters.** API Platform's `security` attribute integrates with the Security voter system
at the operation level — the right place to authorize API access. See *Security*.

**Example fix.**

```php
#[ApiResource(operations: [
    new Post(security: "is_granted('ROLE_EDITOR')"),
    new Delete(security: "is_granted('DELETE', object)"),
])]
```

---

## Report

Produce the standard report with a **Risk level** (unauthenticated writes, field leakage, and
uncapped pagination are P0/high). Cross-reference `security-review.md` and `doctrine-review.md`
rather than repeating them.

## External References

- API Platform docs: https://api-platform.com/docs/
- Operations: https://api-platform.com/docs/core/operations/
- State Providers: https://api-platform.com/docs/core/state-providers/
- State Processors: https://api-platform.com/docs/core/state-processors/
- Filters: https://api-platform.com/docs/core/filters/
- Serialization: https://api-platform.com/docs/core/serialization/
- Security: https://api-platform.com/docs/core/security/
- Pagination: https://api-platform.com/docs/core/pagination/
