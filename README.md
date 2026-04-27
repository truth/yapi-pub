# yapi-pub

Repository-owned Docker image and GitHub Actions workflows for running standard YApi against MongoDB with runtime-only environment injection.

## What this repo provides

- A pinned YApi Docker build based on `YMFE/yapi` tag `v1.9.3`
- Runtime-generated `config.json` from environment variables
- First-run initialization support without baking database secrets into image layers
- Runtime admin password synchronization so `YAPI_ADMIN_PASSWORD` actually takes effect
- GitHub Actions CI for image build + smoke validation
- GitHub Actions publish workflow for GHCR on `master`/`main` and tag pushes

## Image behavior

The image builds YApi source during `docker build`, but it does **not** copy MongoDB credentials into the image.

At container startup it will:

1. Validate required environment variables
2. Generate `/data/yapi/config.json`
3. Symlink that runtime config into the YApi app directory
4. Detect whether YApi has already been initialized
5. Initialize YApi on first run if needed
6. Sync the admin password from `YAPI_ADMIN_PASSWORD`
7. Start `node server/app.js`

This keeps secrets out of image layers while still supporting first-run setup.

## Required environment variables

### Admin

| Variable | Required | Notes |
| --- | --- | --- |
| `YAPI_ADMIN_EMAIL` | Yes | Becomes `adminAccount` in runtime config |
| `YAPI_ADMIN_PASSWORD` | Yes | Applied after initialization so it overrides upstream's default `ymfe.org` |

### MongoDB

Use either a direct connect string or explicit host settings.

| Variable | Required | Notes |
| --- | --- | --- |
| `YAPI_DB_CONNECT_STRING` | Optional | If set, host/port are not required |
| `YAPI_DB_HOST` | Yes* | Required when `YAPI_DB_CONNECT_STRING` is not set |
| `YAPI_DB_PORT` | No | Defaults to `27017` |
| `YAPI_DB_NAME` | Yes* | Required when `YAPI_DB_CONNECT_STRING` is not set |
| `YAPI_DB_USER` | No | Must be paired with `YAPI_DB_PASS` |
| `YAPI_DB_PASS` | No | Must be paired with `YAPI_DB_USER` |
| `YAPI_DB_AUTH_SOURCE` | No | Useful for Mongo root/admin auth, for example `admin` |

### Optional runtime variables

| Variable | Default | Notes |
| --- | --- | --- |
| `YAPI_PORT` | `3000` | Port written into YApi config |
| `YAPI_TIMEOUT` | `120000` | Request timeout in generated config |
| `YAPI_AUTO_INIT` | `true` | Auto-run initialization when `start` is used |
| `YAPI_DATA_DIR` | `/data/yapi` | Stores runtime config, logs, and `init.lock` |

## Commands

The container entrypoint supports three commands:

| Command | Purpose |
| --- | --- |
| `start` | Validate config, initialize if needed, then start YApi |
| `init` | Validate config and initialize if needed, then exit |
| `validate` | Validate environment and render runtime config only |

`start` is the default command.

## Build locally

```bash
docker build -t yapi-pub:local .
```

## Quick start with MongoDB

Create a Docker network and run MongoDB:

```bash
docker network create yapi-net

docker run -d \
  --name yapi-mongo \
  --network yapi-net \
  -p 27017:27017 \
  -e MONGO_INITDB_ROOT_USERNAME=root \
  -e MONGO_INITDB_ROOT_PASSWORD=change-me \
  mongo:6
```

Start YApi with runtime-only configuration:

```bash
docker run -d \
  --name yapi \
  --network yapi-net \
  -p 3000:3000 \
  -v yapi-data:/data/yapi \
  -e YAPI_ADMIN_EMAIL=admin@example.com \
  -e YAPI_ADMIN_PASSWORD=change-me-too \
  -e YAPI_DB_HOST=yapi-mongo \
  -e YAPI_DB_PORT=27017 \
  -e YAPI_DB_NAME=yapi \
  -e YAPI_DB_USER=root \
  -e YAPI_DB_PASS=change-me \
  -e YAPI_DB_AUTH_SOURCE=admin \
  yapi-pub:local
```

If you prefer a two-step initialization flow:

```bash
docker run --rm \
  --name yapi-init \
  --network yapi-net \
  -v yapi-data:/data/yapi \
  -e YAPI_ADMIN_EMAIL=admin@example.com \
  -e YAPI_ADMIN_PASSWORD=change-me-too \
  -e YAPI_DB_HOST=yapi-mongo \
  -e YAPI_DB_NAME=yapi \
  -e YAPI_DB_USER=root \
  -e YAPI_DB_PASS=change-me \
  -e YAPI_DB_AUTH_SOURCE=admin \
  yapi-pub:local init
```

Then start the app normally:

```bash
docker run -d \
  --name yapi \
  --network yapi-net \
  -p 3000:3000 \
  -v yapi-data:/data/yapi \
  -e YAPI_ADMIN_EMAIL=admin@example.com \
  -e YAPI_ADMIN_PASSWORD=change-me-too \
  -e YAPI_DB_HOST=yapi-mongo \
  -e YAPI_DB_NAME=yapi \
  -e YAPI_DB_USER=root \
  -e YAPI_DB_PASS=change-me \
  -e YAPI_DB_AUTH_SOURCE=admin \
  yapi-pub:local start
```

## CI workflow

`.github/workflows/ci.yml` builds the image and runs a smoke test that:

- confirms missing required environment variables fail clearly
- confirms `validate` renders a runtime config file successfully
- confirms rendered MongoDB/admin values match the provided environment

The CI workflow runs on both `push` and `pull_request`, but it never publishes images.

## Publish workflow

`.github/workflows/publish.yml` publishes to:

```text
ghcr.io/<owner>/<repo>
```

Triggers:

- push to `master`
- push to `main`
- push of `v*` tags
- manual `workflow_dispatch`

It uses the built-in `GITHUB_TOKEN`, does not run on pull requests, and reruns the smoke validation job before any push to GHCR.

## Notes

- This repo targets **standard YApi + MongoDB**, not MySQL.
- MongoDB credentials are injected only at runtime.
- If MongoDB already contains a YApi admin with a different email, startup fails clearly instead of mutating an unexpected account.
- Persist `/data/yapi` so `init.lock`, logs, and generated config survive container restarts.
