# Self-hosted client fork

This is a modified version of [Rybbit](https://github.com/rybbit-io/rybbit),
maintained by imaw9. The self-hosted navigation and build changes were added on
2026-11-11. The project remains licensed under [AGPL-3.0](LICENSE.md).

## Available analytics

The client built by this fork exposes Pages, Bots, Performance, Query and
Dashboards in the sidebar and command palette. Web Vitals can also be configured
when creating or editing a web site. Mobile sites continue to hide browser
performance settings.

The build sets `NEXT_PUBLIC_CLOUD=false`. Cloud authentication, billing and subscription rules
remain unchanged. The backend continues to enforce authentication and site
access. Navigation does not enable collection: turn Web Vitals on in the site's
Tracking settings to collect browser performance data.

## Google Search Console

This client exposes Search Console on the main dashboard and the Integrations
tab in Site Settings. Configure Google OAuth on the backend before connecting a
site; displaying the integration does not grant access to Google data.

Create a dedicated Google Cloud project, enable the Search Console API, and
create a Web application OAuth client. Register
`https://your.domain.com/api/gsc/callback` as its authorized redirect URI. Set
`GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` in the compose project's `.env`.
The compose file passes these values to the backend and defaults the callback
URI to `${BASE_URL}/api/gsc/callback`.

For a separately managed backend container, supply these environment variables:

- `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`: the OAuth client credentials.
- `GOOGLE_REDIRECT_URI`: the exact authorized redirect URI.
- `SERVER_URL` and `CLIENT_URL`: the public Rybbit origin, matching `BASE_URL`, so
  the backend's OAuth redirects resolve correctly.

Keep the client secret outside git and recreate the backend container after
updating its environment. In Site Settings > Integrations, connect the Google
account that has access to the site's Search Console property and select that
property. The integration requests read-only Search Console access. Each site
has its own connection; organization and site permissions still control who can
connect it and read its search data.

The image uses same-origin API requests. The backend controls registration.
Allow signup for initial account creation only. Once the administrator exists,
set `DISABLE_SIGNUP=true` in the backend environment and recreate the backend.
The login page shows the signup link only when the server explicitly allows it.

A dashboard behind an access gateway can use a separate public collector.
Use the site's assigned collector host in the installation snippet. Check that
`/api/script.js?siteId=<id>` returns JavaScript and `/api/site/tracking-config/<id>`
returns JSON there. Keep dashboard and management routes private.

## Build and publish

The **Docker Publish** workflow validates pull requests with client tests, lint,
type checking and a production Docker build. Pull requests do not publish images
and receive no package-write permission in this workflow.

After a pull request is merged into `master`, the same validation runs again.
On success, GitHub Actions publishes the client for `linux/amd64` and
`linux/arm64` using the repository's built-in `GITHUB_TOKEN`:

- `ghcr.io/imaw9/rybbit-client:selfhost` tracks the latest validated `master` build.
- `ghcr.io/imaw9/rybbit-client:sha-<full-commit-sha>` identifies its source revision.

Each architecture builds on a native GitHub-hosted runner. The final publishing
job combines both image digests into a multi-platform manifest, so ARM64 builds
do not depend on QEMU emulation.

You can also run **Docker Publish** manually: choose a pull-request branch for
validation only, or `master` to validate and publish. No Docker Hub account or
separate registry secret is required. A newly created GHCR package is private
by default; change its package visibility to public if anonymous pulls are
wanted, or authenticate Docker to pull a private package.

To validate a pull-request branch manually from the CLI:

```sh
gh workflow run docker-publish.yml --repo imaw9/rybbit --ref <branch-name>
```

Publishing does not update the running server. Deploy a reviewed image revision
or digest explicitly, and retain the previous image reference for rollback.

## Updating an existing installation

By default Compose uses the fork's `selfhost` client and the official backend
built at `b312e74`. For production, set `CLIENT_IMAGE` and `BACKEND_IMAGE` to
full image references, preferably immutable registry digests. Verify that both
images match the reviewed source revisions. An explicit legacy `IMAGE_TAG` still
selects the upstream pair unless a service has its own image override. Remove
that variable to switch to the fork.

On a running installation managed from a Git checkout, run `./update.sh`.
The script requires a clean tracked tree and fast-forwards the checkout. With
no overrides it requests the client tagged with the full checkout SHA. Wait
for publishing to finish first. For a docs-only commit without an image, pin
the last validated client explicitly or publish manually from master.

The script checks Compose configuration, pulls both images and waits up to
180 seconds for the application health checks. A failed start triggers a
retry with the previous local image IDs and a nonzero exit status. Review
`docker compose ps` and the application logs before retrying. Restore the
previous pins in your deployment configuration after a rollback. The script
does not revert Git, environment changes or database migrations. Check
backups and migration compatibility before upgrading. Review and apply
database, Redis and proxy updates separately.

For a managed Compose deployment, update the two image references in its
control plane. Keep the existing volumes, networks, proxy and environment.
Record both prior digests for rollback. Check the backend health, login page
and public collector after deployment.

## Corresponding source and upgrades

The image's GitHub footer links point to the exact source commit built by the
workflow. The image also carries source and revision metadata. Keep this source
and its build instructions available to users of the modified version.

When updating from upstream, review the navigation changes, run the checks, and
build a new image before replacing an existing deployment. Use a backend from
the same upstream release series as the client. For example, the 2.10 client
needs a 2.10-compatible backend for raw event export. If an upstream release
image is unavailable, build the backend from the same source revision.
