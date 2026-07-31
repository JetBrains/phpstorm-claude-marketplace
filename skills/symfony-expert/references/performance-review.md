# Performance Review

Reviews runtime performance across the stack: HTTP cache, Doctrine cache, OPcache, the profiler,
Twig, assets, the Composer autoloader, and Messenger offloading. Classify every optimization by
**impact** (High / Medium / Low).

Read `config/packages/*.yaml`, `composer.json`, and templates. For query-level performance see
`doctrine-review.md` — do not duplicate it here; reference it.

---

## 1. Doctrine (usually the biggest win)

**Check.** Run the `doctrine-review.md` checklist. At minimum confirm: no N+1, indexes on filter
columns, `EXTRA_LAZY` on counted collections, and result-cache/query-cache configured for hot
read paths.

**Why it matters.** Database round-trips dominate response time in most Symfony apps. Fixing N+1
and adding indexes typically dwarfs every other optimization. **Impact: High.**

**Example fix.** Enable the Doctrine result cache for a read-heavy query:

```php
->getQuery()->enableResultCache(3600, 'active_products');
```

---

## 2. HTTP cache

**Check.** Cacheable responses (public GET pages, API reads) should set `Cache-Control`, `ETag`,
or `Last-Modified`. Look for the reverse-proxy / `HttpCache` kernel or a CDN in front. Flag
`no-store` on genuinely cacheable content.

**Why it matters.** Serving from an HTTP cache avoids hitting PHP entirely for repeat requests.
See *HTTP Cache*. **Impact: High** for read-heavy public traffic.

**Example fix.**

```php
$response->setPublic();
$response->setMaxAge(3600);
$response->setEtag(md5($response->getContent()));
```

---

## 3. OPcache & preloading

**Check.** Confirm production runs with `opcache.enable=1`, a sufficient
`opcache.memory_consumption`, `opcache.validate_timestamps=0` in prod, and — for PHP 8+ — a
Symfony preload file (`var/cache/prod/App_KernelProdContainer.preload.php`).

**Why it matters.** OPcache removes per-request compilation; preloading loads hot classes into
shared memory once. See Symfony *Performance*. **Impact: High**, near-zero code change.

**Example fix.** Set in `php.ini` (prod): `opcache.preload=/app/var/cache/prod/...preload.php`.

---

## 4. Composer autoloader

**Check.** Production deploy should run:

```
composer dump-autoload --no-dev --classmap-authoritative --optimize
```

Flag `dev` dependencies shipped to prod and a non-optimized autoloader.

**Why it matters.** An authoritative classmap skips filesystem `stat` calls on every class load.
See *Performance* — "Optimize Composer Autoloader". **Impact: Medium.**

---

## 5. Profiler & debug in production

**Check.** `symfony/web-profiler-bundle` and `APP_DEBUG=1` must be **off** in production. Confirm
`framework.profiler` and `web_profiler` are only enabled in `config/packages/dev/`.

**Why it matters.** The profiler collects data on every request and the debug container disables
caching — both are large, silent prod slowdowns and an information-disclosure risk.
**Impact: High** if currently on in prod.

**Example fix.** Ensure profiler config lives under `config/packages/dev/` only; set
`APP_DEBUG=0` and `APP_ENV=prod`.

---

## 6. Twig

**Check.** Templates are compiled and cached in prod (`var/cache/prod/twig`). Flag heavy logic in
templates, uncached expensive functions, and missing `{% cache %}` (Twig fragment cache) on
costly partials.

**Why it matters.** Logic in templates re-runs on every render and is hard to cache. Move it to
services/view models; cache expensive fragments. See *Twig* + *Performance*. **Impact: Medium.**

**Example fix.** Precompute a value in the controller/view model instead of calling a repository
inside the template.

---

## 7. Assets

**Check.** Assets should be built and versioned (AssetMapper or Webpack Encore), served with
long-lived cache headers, and not rebuilt per request. Flag inline uncompressed assets and
missing `asset()` versioning.

**Why it matters.** Versioned, cacheable assets cut bandwidth and let the browser/CDN cache
aggressively. See *Asset Management*. **Impact: Medium** (front-end latency).

---

## 8. Messenger offloading

**Check.** Slow, non-critical work (email, notifications, exports, webhooks) should be routed to
an **async** transport, not handled inline. See `symfony-review.md` §Messenger.

**Why it matters.** Moving slow work out of the request cycle is often the biggest *perceived*
latency win. **Impact: High** for endpoints that currently send mail/call APIs synchronously.

**Example fix.** Route `SendInvoiceEmail` to the `async` transport and run a worker.

---

## Report

Produce the standard report, but present findings **grouped by impact**:

```
High impact
- <optimization>   (est. effort: S/M/L)
Medium impact
- ...
Low impact
- ...
```

Never run `composer`, cache warmup, or benchmarks automatically — suggest the exact commands.

## External References

- Symfony Performance: https://symfony.com/doc/current/performance.html
- HTTP Cache: https://symfony.com/doc/current/http_cache.html
- Cache Component: https://symfony.com/doc/current/cache.html
- Asset Management: https://symfony.com/doc/current/frontend.html
- Messenger: https://symfony.com/doc/current/messenger.html
