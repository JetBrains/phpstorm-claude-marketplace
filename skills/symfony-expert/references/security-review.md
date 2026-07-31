# Security Review

Reviews the Symfony Security component and common web risks: authentication, authorization,
voters, firewalls, SQL injection, XSS, CSRF, password hashing, JWT/API security, secrets, and
CORS.

Read `config/packages/security.yaml`, scan `src/Security/`, `src/Controller/`, and Twig
templates. Produce a **Risk level** (low/medium/high) alongside the score.

---

## 1. SQL Injection

**Check.** Every query must use bound parameters. Flag string concatenation or interpolation in
DQL/SQL.

```
search_regex(pattern: "->where\\(.*\\$", ...)        # variable interpolated into a where clause
search_regex(pattern: "executeQuery\\(.*\\.\\s*\\$", ...)
```

**Why it matters.** Concatenated user input is the classic SQLi vector. Doctrine parameter binding
escapes values safely. See Symfony *Security* and Doctrine *Query Builder*.

**Example fix.**

```php
// Before
->where("u.email = '" . $email . "'")
// After
->where('u.email = :email')->setParameter('email', $email)
```

---

## 2. XSS

**Check.** Twig auto-escaping must stay on. Flag `|raw`, `{% autoescape false %}`, and any HTML
built by string concatenation in PHP that reaches a response.

```
search_regex(pattern: "\\|\\s*raw", ...)
```

**Why it matters.** `|raw` disables Twig's automatic output escaping and re-opens XSS. Only use it
on content you have explicitly sanitized. See Twig *Autoescape*.

**Example fix.** Remove `|raw`; if the value is trusted HTML, sanitize it (e.g. HTML Purifier)
before rendering, or use `|escape('html')` explicitly.

---

## 3. CSRF

**Check.** Forms should keep CSRF protection enabled (default). For non-form POST endpoints and
logout, verify a CSRF token is validated. Flag `csrf_protection: false`.

**Why it matters.** CSRF lets a third-party site trigger authenticated state changes. Symfony
forms embed and validate a token automatically. See *Security — CSRF*.

**Example fix.**

```php
if (!$this->isCsrfTokenValid('delete_user', $request->request->get('_token'))) {
    throw $this->createAccessDeniedException();
}
```

---

## 4. Authentication

**Check.** Read `security.yaml`: password hasher should be `auto`, firewalls scoped correctly,
and `remember_me` (if used) signed with a real secret. Flag `security: false` on sensitive
firewalls and plaintext or `md5`/`sha1` hashers.

**Why it matters.** `auto` selects the strongest available algorithm (currently bcrypt/argon2) and
upgrades hashes over time. Weak hashers make credential theft catastrophic. See
*Security — Passwords*.

**Example fix.**

```yaml
security:
    password_hashers:
        Symfony\Component\Security\Core\User\PasswordAuthenticatedUserInterface: 'auto'
```

---

## 5. Authorization, voters, and access control

**Check.**
- Centralize complex rules in Voters (`src/Security/Voter/`), not scattered `if` checks.
- Confirm `access_control` in `security.yaml` protects sensitive paths.
- Use `#[IsGranted]` on controllers/actions; flag actions with no authorization at all.

```
search_symbol(query: "Voter")
search_regex(pattern: "access_control", ...)
```

**Why it matters.** Voters keep authorization logic testable and consistent; missing
`access_control`/`#[IsGranted]` leaves endpoints open. See *Security — Voters*.

**Example fix.**

```php
#[IsGranted('EDIT', subject: 'post')]
public function edit(Post $post): Response { /* ... */ }
```

---

## 6. Firewalls

**Check.** `dev` firewall must exclude profiler/assets only; the `main` firewall should define a
provider and authenticators. Flag overlapping firewall patterns and a stateless firewall that
still uses sessions.

**Why it matters.** Misordered or overlapping firewalls can leave routes matched by the wrong
firewall (or none). Stateless APIs should not create sessions.

**Example fix.** Set `stateless: true` on the API firewall and ensure `pattern: ^/api`.

---

## 7. Password hashing at rest

**Check.** Entities implementing `PasswordAuthenticatedUserInterface` must store the hashed
password and never log or serialize it. Flag `__toString`/serialization exposing credentials.

**Why it matters.** Accidental logging of the password field defeats hashing. Implement
`__serialize`/`eraseCredentials` to keep secrets out of the session payload.

---

## 8. JWT & API security

**Check.** For token auth (e.g. `lexik/jwt-authentication-bundle`): keys are outside the repo,
tokens have a sane TTL, and refresh tokens are revocable. API firewall is `stateless: true`.
Flag long-lived tokens and secrets committed to VCS.

**Why it matters.** Leaked or non-expiring tokens grant standing access. Keys belong in secrets,
not the repository. See the bundle docs and *Security*.

**Example fix.** Move `JWT_SECRET_KEY`/passphrase into Symfony secrets (`bin/console
secrets:set`) and reference via `%env()%`.

---

## 9. Secrets management

**Check.** No credentials in `.env` committed to VCS or in `config/*.yaml`. Use the Secrets Vault
(`config/secrets/`) for prod. Scan for likely leaks.

```
search_regex(pattern: "(SECRET|PASSWORD|API_KEY)\\s*=\\s*['\"][^'\"]+", ...)
```

**Why it matters.** Committed secrets are the leading cause of breaches from public repos. The
vault encrypts values and decrypts them at runtime. See *Secrets*.

**Example fix.** Replace a hardcoded key with `%env(APP_SECRET)%` and store it via
`bin/console secrets:set APP_SECRET`.

---

## 10. CORS

**Check.** If `nelmio/cors-bundle` is present, verify `allow_origin` is an explicit allowlist, not
`*`, for credentialed endpoints. Flag wildcard origins with `allow_credentials: true`.

**Why it matters.** `Access-Control-Allow-Origin: *` combined with credentials exposes
authenticated responses to any site. See NelmioCorsBundle docs.

**Example fix.**

```yaml
nelmio_cors:
    defaults:
        allow_origin: ['%env(CORS_ALLOW_ORIGIN)%']
        allow_credentials: true
```

---

## Report

Produce the standard report with a prominent **Risk level**. Any confirmed SQLi, XSS via `|raw`
on user input, disabled CSRF on state-changing routes, or committed secret is **P0 / high risk**.
Do not attempt exploitation — report location, impact, and the fix.

## External References

- Symfony Security: https://symfony.com/doc/current/security.html
- Voters: https://symfony.com/doc/current/security/voters.html
- Passwords & Hashing: https://symfony.com/doc/current/security/passwords.html
- CSRF: https://symfony.com/doc/current/security/csrf.html
- Secrets: https://symfony.com/doc/current/configuration/secrets.html
- Twig Autoescape: https://twig.symfony.com/doc/3.x/api.html#escaper-extension
