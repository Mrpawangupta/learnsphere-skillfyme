# LearnSphere: Write-up

**Name:** Pawan Gupta | **Repo:** Mrpawangupta/learnsphere-skillfyme  
**Assignment:** Project 1, LearnSphere Learner Checklist (Phases 1 to 8)  

## 1. Architecture decisions

- **Docker Compose as the main path.** The full stack (10 app services, MongoDB, PostgreSQL, Redis, Elasticsearch, Kafka, Zookeeper, Prometheus, Grafana) runs as 18 containers. Kubernetes (kind) was used as a second, separate verification.
- **One BFF in front of everything.** The browser only talks to `ui-backend` (port 4000), which fans out to the domain services. Auth, the cart and enrichment live there, so the frontend never calls the domain services directly.
- **Polyglot services, data store per service.** MongoDB for course-catalog and live-session, PostgreSQL for learning-path, assessment-engine, enrollment and payment, Redis for the cart, caching and credits.
- **Auth fails closed.** Passwords are hashed with bcryptjs and stored in a PostgreSQL `users` table. The service refuses to start without `JWT_SECRET`. Wrong password returns 401 and a duplicate email returns 409.
- **The server owns the price.** The cart looks up title, price and instructor from course-catalog by `courseId`. It never trusts a price sent by the client.
- **Strict CI, one PR per task.** Every task had its own branch and PR, merged only after green checks. CI runs lint and tests per service, builds all 10 images, pushes them to GHCR, and runs a Trivy scan.
- **Observability.** Each service exposes `/metrics`, Prometheus scrapes them, and Grafana shows request rate, errors and latency.

## 2. Problems I hit and how I solved them

| Problem | Cause | Fix |
|---|---|---|
| No PostgreSQL tables were created | `scripts/postgres-init.sql` used MySQL-only `CREATE DATABASE IF NOT EXISTS`, and `RAISE NOTICE` sat outside a `DO` block | Removed the MySQL syntax and wrapped `RAISE NOTICE` in a `DO` block (PR #1). Now 7 tables are created |
| Seed data had 4 courses, brief says 7 | Incomplete seed | Seed now has 7 courses in 6 categories |
| learning-path health loop failed | `/health` answers with a 307 redirect | Health loop uses `curl -L` |
| assessment-engine build was not reproducible | `go.sum` was missing and the Dockerfile ran `go mod tidy` | Committed `go.sum`, Dockerfile now uses `go mod download` |
| Login accepted any password and every user became `demo-user-001` | Auth was a stub | Real auth with users table, bcrypt, 401/409, `JWT_SECRET` fail-fast. Before/after proof in `docs/proof/task1-auth-*.txt` |
| Trivy findings | Vulnerable dependencies | Fixed python-jose, mongoose and proxy-addr CVEs, re-scanned (`trivy-before/after.txt`) |
| Frontend health check failed on port 3000 | nginx had no `/health` route, so it returned the React `index.html` with HTTP 200 and no JSON | Added `location = /health` returning `{"status":"ok","service":"ui-frontend"}`, validated with `nginx -t`, rebuilt. All 10 ports now report `ok` (PR #18) |
| Checkout showed an empty title and a $0.00 total | `POST /api/cart/items` stored the client body as is. The enroll page sent only `courseId`, so there was no title or price. It also let a client set its own price | Backend looks up the course in course-catalog and stores title, price and instructor (PR #19). Before/after: `ui-08-bug-before.png`, `ui-08-cart-checkout.png`. The full flow was then confirmed in `ui-08b-enrollment-complete.png` |
| Pods restarted 1 to 4 times on Kubernetes startup | Services started before PostgreSQL was ready | **Not fixed.** Pods recovered by themselves through restarts. A readiness wait or init container would be the proper fix |
| HPA targets showed `<unknown>` on kind | metrics-server is not installed in kind | **Not fixed.** The 3 HPA objects exist, but live CPU metrics need metrics-server |
| Dashboard shows "42 Hours Learned" and a "3-day streak" with a new user | Values are hardcoded in the UI | **Not fixed.** Documented as a finding. The course detail curriculum section is also empty |
| Proof file contained invisible terminal characters | VS Code shell-integration escape codes leaked into redirected output | Caught with `grep -c $'\x1b'` and `cat -A`, cleaned. Proof files are also checked for tokens with `grep -c "eyJ"` |

## 3. Results

Environment for load tests: 4 CPUs, all 18 containers on a single Codespace.

| Check | Result |
|---|---|
| Containers | 18 up, MongoDB, PostgreSQL and Redis healthy (`docs/proof/phase8-docker-compose-ps.png`) |
| Health loop | 10 of 10 ports return `ok` (`phase8-health-loop.png`) |
| API checks (Phase 2) | 25 of 25 pass, locally and on Kubernetes |
| Catalog, 10 concurrent | p50 34 ms, p95 60 ms, 1000/1000 HTTP 200 |
| Catalog, 50 concurrent | p50 205 ms, p95 297 ms, 1000/1000 HTTP 200. This is 5 ms above the 200 ms p50 target, on a shared 4-CPU machine |
| Enrollment, 100 concurrent | p50 328 ms, p95 393 ms, 100/100 HTTP 201, zero errors |
| Redis cache (featured courses) | 9.8 ms on first request, 1.6 ms on second, key `courses:featured` |
| CI | Green run with 10 image builds and Trivy: https://github.com/Mrpawangupta/learnsphere-skillfyme/actions/runs/47561032479 |
| GHCR | 10 packages, all public (verified by anonymous pull token, `phase8-ghcr-public-check.txt`) |
| Kubernetes (kind) | 13 pods Running, 3 HPA objects, API checks pass (`phase6-kubectl.txt`). Cluster deleted afterwards |
| Phase 7 required tasks 1 to 7 | Done and merged, one PR each |

## 4. What I did not do

- Stretch tasks 8 to 12 (Kafka saga, Elasticsearch search, Stripe, Alembic, production hardening) were not attempted.
- Kubernetes was verified on kind only, not on a managed cluster.
- The known issues in section 2 marked "Not fixed" are documented, not resolved.