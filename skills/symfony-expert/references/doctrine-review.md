# Doctrine ORM & Query Review

Reviews Doctrine usage for correctness and performance: N+1 queries, fetch strategy, lazy
loading, indexes, relations, cascades, query builder, and repository design.

Scan `src/Entity/`, `src/Repository/`, and any service issuing queries. Read
`config/packages/doctrine.yaml`.

---

## 1. N+1 queries (highest impact)

**Check.** Look for entity access inside loops without an eager `JOIN`. The classic smell is
iterating a collection and touching a lazy relation per item.

```
search_structural(pattern: "foreach ($items$ as $item$) { $body$ }", fileType: "PHP")
```

Inspect each match: does `$body$` call a getter that crosses a relation
(`$item->getCustomer()->getName()`)? That triggers one query per row.

**Why it matters.** N+1 turns one list view into hundreds of queries — the single most common
Doctrine performance bug. See Doctrine *Improving Performance* and Symfony *Doctrine* docs.

**Example fix.**

```php
// Before: 1 + N queries
$orders = $repo->findAll();
foreach ($orders as $order) {
    echo $order->getCustomer()->getName(); // lazy load per order
}

// After: single query with a fetch join
public function findAllWithCustomer(): array
{
    return $this->createQueryBuilder('o')
        ->addSelect('c')
        ->join('o.customer', 'c')
        ->getQuery()
        ->getResult();
}
```

---

## 2. Fetch strategy and lazy loading

**Check.** Confirm relations use the default `fetch: LAZY` unless a relation is *always* needed
(then `EXTRA_LAZY` for large collections, or an explicit fetch join at the query level). Flag
`fetch: EAGER` on associations that are rarely used — it loads data on every hydration.

```
search_regex(pattern: "fetch:\\s*['\"]?EAGER", ...)
```

**Why it matters.** `EAGER` associations are joined on *every* query for that entity, even when
you do not need them. Prefer LAZY + targeted fetch joins where the data is actually used.

**Example fix.** Remove `fetch: EAGER` from `#[ORM\ManyToOne]` and add `addSelect('c')->join(...)`
only in the queries that render the customer.

---

## 3. `EXTRA_LAZY` for large collections

**Check.** For one-to-many collections that you only `count()` or paginate, use `EXTRA_LAZY`.

**Why it matters.** Without it, `$user->getOrders()->count()` hydrates every order to count them.
`EXTRA_LAZY` issues a `SELECT COUNT(...)` instead. See Doctrine *Extra Lazy Associations*.

**Example fix.**

```php
#[ORM\OneToMany(mappedBy: 'user', targetEntity: Order::class, fetch: 'EXTRA_LAZY')]
private Collection $orders;
```

---

## 4. Indexes

**Check.** Every column used in a `WHERE`, `ORDER BY`, or as a foreign key / lookup should be
indexed. Read entities for `#[ORM\Index]` and compare against repository query filters. Flag
`findBy(['email' => ...])`-style lookups on unindexed columns.

**Why it matters.** Missing indexes cause full-table scans that degrade non-linearly as data
grows. Suggest `php bin/console doctrine:schema:validate` and a migration.

**Example fix.**

```php
#[ORM\Entity]
#[ORM\Index(name: 'idx_user_email', columns: ['email'])]
class User { /* ... */ }
```

---

## 5. Relations and ownership

**Check.** Bidirectional relations must declare the owning side (`inversedBy`/`mappedBy`)
correctly. Flag missing inverse sides, and setters that don't keep both sides in sync.

**Why it matters.** Doctrine only persists changes on the **owning** side. A mismatched or
one-sided relation leads to silent data loss on flush. See Doctrine *Association Mapping*.

**Example fix.**

```php
public function addOrder(Order $order): void
{
    if (!$this->orders->contains($order)) {
        $this->orders->add($order);
        $order->setCustomer($this); // keep the owning side in sync
    }
}
```

---

## 6. Cascades and orphan removal

**Check.** Review `cascade: ['persist', 'remove']` and `orphanRemoval: true`. Flag broad
`cascade: ['all']` and cascades on ManyToMany that could delete shared rows.

**Why it matters.** Over-broad cascades delete more than intended; missing `orphanRemoval` leaves
orphan rows. Be explicit about which operations cascade.

**Example fix.** Replace `cascade: ['all']` with the minimal set actually needed, e.g.
`cascade: ['persist']` and `orphanRemoval: true` for a true parent→child aggregate.

---

## 7. Query builder & DQL hygiene

**Check.**
- Parameters must be bound (`setParameter`), never concatenated — see `security-review.md` §SQL.
- Select only what you need; use partial hydration or DTO `NEW` expressions for read models.
- Paginate large result sets with `Doctrine\ORM\Tools\Pagination\Paginator`.
- Use `->getResult()` vs `->getOneOrNullResult()` intentionally.

**Why it matters.** Hydrating full entities for a read-only list wastes memory; unpaginated
`findAll()` on a growing table eventually exhausts memory.

**Example fix.**

```php
// Read model via DTO — no entity hydration
$qb->select('NEW App\Dto\OrderSummary(o.id, o.total, c.name)')
   ->from(Order::class, 'o')->join('o.customer', 'c');
```

---

## 8. Repository design

**Check.** Query logic belongs in repositories (extending `ServiceEntityRepository`), not in
controllers or services. Method names should describe intent (`findActiveByCustomer`). Flag
`EntityManager` used directly for reads in application code.

**Why it matters.** Centralizing queries makes them testable, reusable, and optimizable in one
place. See Symfony *Doctrine* — "Querying with the Repository".

**Example fix.** Move an inline `createQueryBuilder` from a controller into a named repository
method and inject the repository.

---

## Report

Produce the standard report with a **Risk level** line (query performance risk). Rank N+1 and
missing indexes as P0/P1 — they dominate real-world impact. Suggest, but do not run,
`doctrine:schema:validate` and any generated migration.

## External References

- Doctrine — Improving Performance: https://www.doctrine-project.org/projects/doctrine-orm/en/current/reference/improving-performance.html
- Doctrine — Association Mapping: https://www.doctrine-project.org/projects/doctrine-orm/en/current/reference/association-mapping.html
- Doctrine — Extra Lazy Associations: https://www.doctrine-project.org/projects/doctrine-orm/en/current/tutorials/extra-lazy-associations.html
- Symfony — Databases and Doctrine: https://symfony.com/doc/current/doctrine.html
