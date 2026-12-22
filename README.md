# Home Assistant

A generic, configurable Helm chart for deploying [Home Assistant](https://www.home-assistant.io/)
on Kubernetes. It has no dependency on any particular secret manager, cloud
provider, or cluster topology, so it can be reused as-is or wrapped by a
site-specific chart.

By default, only the Home Assistant container itself is enabled. Every
optional sidecar (backup shipper, Matter hub, Matter controller) and every
ingress/persistence knob defaults to off or empty, so `helm install` gives you
a minimal, working Home Assistant deployment that you then opt into extra
features from.

## Installation

```sh
helm install home-assistant oci://ghcr.io/dominik-ba/charts/home-assistant --version <version> -n home-assistant --create-namespace
```

Or from source:

```sh
git clone https://github.com/dominik-ba/helm-home-assistant.git
helm install home-assistant ./helm-home-assistant -n home-assistant --create-namespace
```

## Optional integrations

Install HACS from inside the container:

```sh
kubectl -n home-assistant exec -it statefulset/home-assistant -c home-assistant -- bash -c "wget -O - https://get.hacs.xyz | bash -"
```

## Key values

- `persistence.enabled`, `persistence.size`, and `persistence.storageClassName` control the PVC backing the Home Assistant config directory. Leave `storageClassName` empty to use your cluster's default storage class.
- `hostNetwork` is enabled by default because Home Assistant commonly relies on host-level networking for mDNS, SSDP, and multicast-based discovery on local networks. Set it to `false` if you don't need LAN device discovery.
- `ingress.enabled` is `false` by default. Set it to `true` and configure `ingress.className`, `ingress.host`, `ingress.annotations`, and `ingress.tls` to expose Home Assistant outside the cluster.
- `backupShipper.enabled` (default `false`) turns on a sidecar that mirrors Home Assistant's own `.tar` backup archives out of `/config/backups` into a second volume, controlled by `backupLocation.*`. Requires `backupLocation.enabled: true` as well. `backupPolicy.retention.keep` controls how many archives are kept at the destination.
- `matter.enabled` (default `false`) toggles the [home-assistant-matter-hub](https://github.com/t0bst4r/home-assistant-matter-hub) sidecar, which exposes Home Assistant entities as Matter devices to other ecosystems. It needs a long-term Home Assistant access token: set `matter.existingSecret` to the name of a Secret you create yourself (via 1Password Operator, External Secrets Operator, a plain `kubectl create secret`, etc.) with the token under the key named by `matter.existingSecretKey` (default `HAMH_HOME_ASSISTANT_ACCESS_TOKEN`). This chart does not create that Secret for you. Bridges and pairings are stored in their own PVC (`matter.persistence.*`) mounted at `/data`.
- `pythonMatterServer.enabled` (default `false`) toggles an additional [python-matter-server](https://github.com/matter-js/python-matter-server) sidecar — a Matter *controller* consumed by Home Assistant's built-in Matter integration, distinct from the matter-hub sidecar above. It relies on the pod's `hostNetwork: true` for mDNS/Thread and gets its own PVC (`pythonMatterServer.persistence.*`) for `/data`.

## Upgrading

### To 2.0.0

Home Assistant 2026.8 to 2026.12. Values and resource names are unchanged.

- **Security:** all versions before 2026.12.2 use orjson with
  [critical vulnerabilities](https://www.home-assistant.io/blog/2026/12/11/critical-security-update-in-home-assistant-2026-12-2/).
- Take a backup first; going back needs it.
- HACS is migrated to the built-in Marketplace on the first start.
- Read "Backward-incompatible changes" of
  [2026.9](https://www.home-assistant.io/blog/2026/09/02/release-20269/),
  [2026.10](https://www.home-assistant.io/blog/2026/10/07/release-202610/),
  [2026.11](https://www.home-assistant.io/blog/2026/11/04/release-202611/) and
  [2026.12](https://www.home-assistant.io/blog/2026/12/02/release-202612/).

### To 1.0.0

Home Assistant 2026.7 to 2026.8. The chart major marks a monthly Home Assistant release
(see "Releases" in `AGENTS.md`); existing resource names are unchanged.

- Take a backup first. Home Assistant migrates its storage files on the first start, so
  going back to 2026.7 needs that backup.
- The migration can take longer than the default startup probe allows (about 5 minutes).
  On slow hardware raise `probes.startup.failureThreshold` for the first start.
- An `http:` block in `configuration.yaml` (for example `trusted_proxies`) is imported
  into the UI once and ignored afterwards. Check Settings > System > Network, then remove
  the block.
- With `matter.enabled`, the Matter Hub now stores `/data` (bridges and pairings) in a new
  PVC `<fullname>-matter-hub`, configured under `matter.persistence`. Before, that data was
  lost whenever the pod was recreated. The new volume starts empty: export a full backup
  including identity in the Matter Hub UI before upgrading and restore it afterwards. Set
  `matter.persistence.enabled: false` to keep the old behavior.
- Read the [2026.8 release notes](https://www.home-assistant.io/blog/2026/08/05/release-20268/),
  section "Backward-incompatible changes".

### To 0.3.0

The sidecar image settings moved under an `image:` block, like the Home Assistant image:

| Before (< 0.3.0) | Since 0.3.0 |
|---|---|
| `backupShipper.repository`, `.tag`, `.pullPolicy` | `backupShipper.image.repository`, `.tag`, `.pullPolicy` |
| `matter.repository`, `.tag`, `.pullPolicy` | `matter.image.repository`, `.tag`, `.pullPolicy` |
| `pythonMatterServer.repository`, `.tag`, `.pullPolicy` | `pythonMatterServer.image.repository`, `.tag`, `.pullPolicy` |

Rendering fails with a message naming the new key if your values still use an old one.
Nothing else changes; with the default image values the rendered manifests are identical
apart from the chart version label.

## Site-specific setup

This chart is intentionally free of any site-specific configuration (fixed
hostnames, node pinning, secret manager integration, storage classes tied to
a particular NAS, etc.). How you add yours depends on whether you only
configure the chart or also need extra Kubernetes resources.

### Configuration only: a values file

`nodeSelector`, `ingress.host`, `persistence.storageClassName`, sidecar
toggles, the name of an existing Secret for `matter.existingSecret`:
everything the chart exposes in `values.yaml` goes into your own values file.
No wrapper chart is needed.

```sh
helm install home-assistant oci://ghcr.io/dominik-ba/charts/home-assistant \
  --version <version> -n home-assistant --create-namespace -f my-values.yaml
```

With ArgoCD, keep the values file in your own Git repository and reference it
from a multi-source `Application`:

```yaml
spec:
  sources:
    - chart: home-assistant
      repoURL: ghcr.io/dominik-ba/charts
      targetRevision: <version>
      helm:
        valueFiles:
          - $values/home-assistant/values.yaml
    - repoURL: https://github.com/<you>/<your-config-repo>.git
      targetRevision: main
      ref: values
```

### Additional resources: a wrapper chart

If you need resources this chart does not render, such as a secret-manager
object (1Password `OnePasswordItem`, External Secrets `ExternalSecret`) that
creates the Secret for `matter.existingSecret`, static PVs, an extra ingress
or middleware, create a small wrapper chart that depends on this one and adds
them in its own `templates/`. Values for this chart then go under the
`home-assistant:` key of the wrapper's `values.yaml`.

```yaml
# Chart.yaml
dependencies:
  - name: home-assistant
    version: "<version>"
    repository: "oci://ghcr.io/dominik-ba/charts"
```

Commit `Chart.lock` and let `helm dependency build` (or ArgoCD) fetch the
chart; don't commit the downloaded `charts/*.tgz`.

## Releases

Releases are driven by the `version:` in `Chart.yaml`. When `main` holds a
version that has not been released yet, the `release` workflow publishes it to
`oci://ghcr.io/dominik-ba/charts/home-assistant`, tags the commit `vX.Y.Z` and
creates a GitHub Release. To release, bump the version in a PR and merge it.

Renovate bumps the chart version together with every image update, so image
updates are released without manual steps: a major image update or a monthly
Home Assistant release becomes a new chart major version, every other update a
patch version. CI fails a PR that changes the chart while keeping a version
that is already released.

Released versions are immutable: the workflow never re-pushes a version that
already has a tag or an OCI artifact.

## Pull requests from forks

CI runs on PRs from forks with a read-only token and without secrets.
Workflows from first-time and outside contributors need approval before they
run.
