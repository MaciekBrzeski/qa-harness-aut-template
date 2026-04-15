# qa-harness-aut-template

Fixture AUT (Application Under Test) companion to
[`qa-harness-template`](https://github.com/MaciekBrzeski/qa-harness-template).

Fork this, drop your real app's `docker-compose.yml` in, set `HEALTH_URL`
in `.env`, and `./setup.sh` boots it the same way every time. Your CI and
your local dev share one contract — the qa-harness CI workflow checks
this repo out via `vars.APP_DOCKER_REPO`, runs `setup.sh`, then runs the
Playwright suite from the companion repo.

## Out of the box

Cloning this template as-is boots **Swagger Petstore** on `localhost:8080`
so you can drive the full qa-harness-template pipeline against a real API
without touching any production service:

```bash
gh repo create my-aut --template MaciekBrzeski/qa-harness-aut-template
cd my-aut
./setup.sh
curl -s http://localhost:8080/v2/pet/findByStatus?status=available | head -c 200
```

## Adapt it for your own app

Three files to touch:

1. **`docker-compose.yml`** — replace the `petstore` service with your app's services (backend, database, cache, reverse proxy, worker, whatever). Keep the service exposed on a predictable host port.
2. **`.env.example`** — update `HEALTH_URL` to an endpoint your app exposes as "alive" (usually `/health`, `/api/`, `/status`, `/swagger.json`). Optionally set `READY_PATTERN` to a regex that the response body must match before the stack is considered ready (useful when an nginx proxy comes up before the backend is actually answering).
3. **`seed/`** — drop SQL dumps, JSON fixtures, or any artefacts your app needs on first boot. Wire the restore command into `SEED_CMD` in `.env`. `setup.sh` runs it once and drops a `seed/.restored` marker so subsequent `./setup.sh` calls skip it.

Nothing else in `setup.sh` needs changing — it is project-agnostic.

## Commands

```bash
./setup.sh          # boot stack, wait for health, run seed if needed
./setup.sh down     # stop containers, keep volumes (faster restart)
./setup.sh wipe     # stop + remove volumes, reset seed marker
./setup.sh logs     # follow stack logs
./setup.sh status   # compose ps + health probe
```

`setup.sh` auto-detects whether the current user is in the `docker` group
and calls `sudo docker compose …` when it is not, so you do not need to
chmod users or run as root for local dev.

## Wiring into qa-harness-template

In the companion `qa-harness-template` repo (or your fork of it):

1. Fork this aut-template and push to your org, e.g. `my-org/my-aut-docker`
2. In the automation repo, open Settings → Actions → Variables, add:
   - `APP_DOCKER_REPO = my-org/my-aut-docker`
   - `APP_HOSTNAME = myapp.localhost` (or wherever `HEALTH_URL` resolves)
3. On every push, the automation repo's CI will clone your aut repo, run
   `./setup.sh`, wait for the health probe, and run the Playwright suite.

See `.github/workflows/qa.yml` in the qa-harness-template for the exact
checkout + boot steps.

## Contract summary

Anything that implements `./setup.sh up` → boots → health probes GREEN
within `HEALTH_TIMEOUT` seconds is a valid AUT for qa-harness-template.
Use Django + postgres + redis + caddy? Rails + mysql + sidekiq? Go binary
+ no deps? Doesn't matter — the harness only cares that the URL responds.

## License

MIT. Rip, remix, ship.
