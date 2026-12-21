# nixk3s

`nixk3s` is the cluster-orchestration repository of an interoperating set of
`nix*` repositories. It provides a NixOS module for a bare-metal k3s host,
nixidy modules that render Argo CD projects, workloads and platform surfaces as
plain manifests, a band-based addressing guard, and a library that translates a
software catalogue into the app grammar. Workloads are declared in Nix,
rendered by [nixidy](https://github.com/arnarg/nixidy), committed as YAML, and
reconciled by Argo CD.

The repository owns mechanism rather than a general application catalogue.
Apart from the cockpit catalogue (the platform's own faces) and the
folded-in naming recipe, it ships no application modules. Single-host
containers and full virtual machines belong to sibling repositories.

## Flake outputs

The flake is evaluated on every system for its modules; only `checks` and
`formatter` are system-scoped, and only for `x86_64-linux`.

| Output | Name | What it is |
|---|---|---|
| `nixosModules` | `k3s-host` | The NixOS host module (`nixk3s.host`). |
| `nixosModules` | `fra-handover` | Parameterized k3s airgap image module (`nixk3s.fraHandover`). |
| `nixosModules` | `flux` | Parameterized Flux controllers k3s manifest module (`nixk3s.flux`). |
| `nixosModules` | `manifests-prune` | Removal of undeclared k3s add-on links (`nixk3s.manifestsPrune`). |
| `nixosModules` | `image-mirror` | Containerd registry mirrors via `hosts.toml` (`nixk3s.imageMirror`). |
| `nixosModules` | `flux-mcp` | Hardened read-only Flux MCP server backed by a k3s ServiceAccount token (`nixk3s.fluxMcp`). |
| `nixosModules` | `cilium-datapath` | Cilium datapath prerequisite sysctls, `rp_filter = 0` (`nixk3s.ciliumDatapath`). |
| `nixosModules` | `default` | Alias for `nixosModules.k3s-host`. |
| `nixidyModules` | `apps` | The app grammar (`nixk3s.apps`, `nixk3s.appPlatform`). |
| `nixidyModules` | `tenancy` | The Argo CD AppProject tenancy model (`nixk3s.tenancy`). |
| `nixidyModules` | `addressing` | The band model (`nixk3s.addressing`). |
| `nixidyModules` | `cockpit` | The platform-surface catalogue (`nixk3s.cockpit`); imports `apps`. |
| `nixidyModules` | `recipes.naming` | The naming application recipe (`nixapps.apps.naming`). |
| `nixidyModules` | `nixos-assertions` | Opt-in bridge that forwards top-level `assertions` into `nixidy.assertions`; not part of `nixidyModules.default`. |
| `nixidyModules` | `default` | Imports `apps`, `tenancy` and `addressing` together. It does **not** import `cockpit`, `recipes.naming` or `nixos-assertions`. |
| `lib` | `mkConsumerModule` | The catalogue-to-grammar translator function. |
| `checks.x86_64-linux` | see below | Rendering, refusal and NixOS-composition checks. |
| `formatter.x86_64-linux` | — | `nixfmt-rfc-style`. |

The flake inputs are `nixpkgs` and `nixidy`; the modules themselves take
`pkgs` and `lib` from the consuming evaluation.

## Modules and options

### `nixk3s.host` — `nixosModules.k3s-host`

Runs k3s on a NixOS node and renders the module's settings into
`services.k3s`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.host.enable` | bool | `false` | Enable the declarative k3s host. |
| `nixk3s.host.role` | enum `"server"`, `"agent"` | `"server"` | Run the control plane or join as a worker. |
| `nixk3s.host.nodeLabels` | attrsOf str | `{ }` | Node labels, rendered as `--node-label=<key>=<value>`. |
| `nixk3s.host.airgapImages` | listOf package | `[ ]` | Image tarballs assigned to `services.k3s.images`. |
| `nixk3s.host.disableComponents` | listOf str | `[ "traefik" "servicelb" "local-storage" ]` | k3s components to disable; rendered only when `role = "server"`. |
| `nixk3s.host.memorySwap` | nullOr (enum `"NoSwap"`, `"LimitedSwap"`) | `null` | Kubelet `memorySwap.swapBehavior` drop-in under `kubelet.conf.d/` when set; `null` writes nothing. Does not inject `--kubelet-arg=fail-swap-on=false`. |
| `nixk3s.host.memorySwapDropInName` | str | `"10-nixk3s-memory-swap.conf"` | Drop-in filename in `kubelet.conf.d/`; non-empty, no slashes when `memorySwap` is set. |
| `nixk3s.host.importImagesOnSwitch.enable` | bool | `false` | Import declared `services.k3s.images` into containerd on switch via the `k3s-agent-images-import` oneshot, without restarting k3s; only created when images are declared. |
| `nixk3s.host.importImagesOnSwitch.postImportUnit` | nullOr str | `null` | Optional unit restarted (`systemctl --no-block restart`) after importing. |
| `nixk3s.host.importImagesOnSwitch.waitAttempts` | positive int | `60` | `k3s ctr version` probes before importing. |
| `nixk3s.host.importImagesOnSwitch.waitIntervalSeconds` | positive int | `5` | Seconds between probes. |
| `nixk3s.host.importImagesOnSwitch.timeoutStartSec` | positive int | `600` | `TimeoutStartSec` of the import unit. |
| `nixk3s.host.extraFlags` | listOf str | `[ ]` | Raw flags appended to `services.k3s.extraFlags`. |

`nodeLabels` are applied by k3s only at first node registration; the option
does not change a live node object after registration.

### `nixk3s.fraHandover` — `nixosModules.fra-handover`

Builds a layered container image from a caller-supplied `fra-handover` package
with `pkgs.dockerTools.buildLayeredImage` and registers it in
`services.k3s.images`. No image tag is hardcoded, so the tag is derived from
the image content.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.fraHandover.enable` | bool | `false` | Enable the airgap container image for the node-maintenance handover controller. |
| `nixk3s.fraHandover.package` | package | required when enabled | Prebuilt package providing `fra-handover` (via `meta.mainProgram` or `bin/fra-handover`). |
| `nixk3s.fraHandover.imageName` | str | `"corbet/fra-handover"` | Repository name passed to `pkgs.dockerTools.buildLayeredImage`; must not be empty. |
| `nixk3s.fraHandover.user` | str | `"65534:65534"` | Numeric `uid:gid` configured in the container image; must not be empty. |
| `nixk3s.fraHandover.extraContents` | listOf package | `[ ]` | Extra packages included in the image alongside `package` and `pkgs.cacert`. |
| `nixk3s.fraHandover.extraEnv` | listOf str | `[ ]` | Extra `KEY=VALUE` entries appended to `Env` after `SSL_CERT_FILE`. |
| `nixk3s.fraHandover.image` | package (read-only) | built image | Exposes the built layered image derivation (for example, `image.imageTag`). |

### `nixk3s.flux` — `nixosModules.flux`

Renders the Flux controllers (source-controller, kustomize-controller and
source-watcher, plus one kustomize-controller per shard) from a
caller-supplied upstream Flux `install.yaml` by running the prebuilt
`fluxcut` binary, and registers the result under
`services.k3s.manifests`. The module compiles no Rust and invokes no
Python; the caller pins the `fluxcut` package, the upstream manifest, the
three controller images and any shards.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.flux.enable` | bool | `false` | Enable Flux controllers rendered as a k3s auto-deploy manifest via fluxcut. |
| `nixk3s.flux.fluxcutPackage` | package | required when enabled | Prebuilt package providing `fluxcut` (via `meta.mainProgram` or `bin/fluxcut`). |
| `nixk3s.flux.version` | str | required when enabled | Flux release version used in the derivation name `flux-<version>.yaml`; must not be empty. |
| `nixk3s.flux.upstreamManifest` | package or path | required when enabled | Caller-supplied upstream Flux `install.yaml`, passed unchanged as the first `fluxcut` argument. |
| `nixk3s.flux.sourceImage` | str | required when enabled | Pinned `source-controller` image reference; must not be empty. |
| `nixk3s.flux.kustomizeImage` | str | required when enabled | Pinned `kustomize-controller` image reference; must not be empty. |
| `nixk3s.flux.watcherImage` | str | required when enabled | Pinned `source-watcher` image reference; must not be empty. |
| `nixk3s.flux.shards` | listOf str | `[ ]` | Extra kustomize-controller shards, each `"<shard>"` or `"<shard>:<manager>,..."`; entries must not be empty. |
| `nixk3s.flux.manifestName` | str | `"flux"` | Key under `services.k3s.manifests` for the rendered manifest; must not be empty. |
| `nixk3s.flux.manifest` | package (read-only) | built manifest | Exposes the rendered `flux-<version>.yaml` derivation, also registered as `services.k3s.manifests.<manifestName>.source`. |
| `nixk3s.flux.signers.enable` | bool | `false` | Enable the Flux signer keyring Secret rendered as a k3s auto-deploy manifest via `fluxkeys`. |
| `nixk3s.flux.signers.fluxkeysPackage` | package | required when `signers.enable` | Prebuilt package providing `fluxkeys` (via `meta.mainProgram` or `bin/fluxkeys`). |
| `nixk3s.flux.signers.keyringFile` | package, path or `null` | `null` | Caller-supplied keyring ConfigMap YAML passed to `fluxkeys --from-keyring`; exactly one of `keyringFile` or `workloadsDir` must be set when enabled. |
| `nixk3s.flux.signers.workloadsDir` | package, path or `null` | `null` | Caller-supplied workloads directory passed as the positional `<workloads-dir>` argument to `fluxkeys`; exactly one of `keyringFile` or `workloadsDir` must be set when enabled. |
| `nixk3s.flux.signers.namespace` | str | `"flux-system"` | Kubernetes namespace for the rendered Secret; must not be empty when enabled. |
| `nixk3s.flux.signers.secretName` | str | `"${config.nixk3s.flux.signers.namespace}-signers"` | Kubernetes `metadata.name` for the rendered Secret; must not be empty when enabled. |
| `nixk3s.flux.signers.manifestName` | str | `"${config.nixk3s.flux.signers.namespace}-signers"` | Key under `services.k3s.manifests` for the rendered manifest; must not be empty and must differ from `nixk3s.flux.manifestName` when enabled. |
| `nixk3s.flux.signers.manifest` | package (read-only) | built manifest | Exposes the rendered signers manifest derivation when `signers.enable` is `true`, also registered as `services.k3s.manifests.<signers.manifestName>.source`. |

The `signers` subunit uses a caller-supplied `fluxkeys` package with zero
compilation and zero Python: `fluxkeys --flux-secret` renders the Secret
that Flux verifies Git commits against, either from a keyring file
(`--from-keyring <keyringFile>`) or from a workloads directory
(positional `<workloadsDir>`).

### `nixk3s.manifestsPrune` — `nixosModules.manifests-prune`

Removes every symlink directly in the k3s auto-deploy manifests directory
whose name nothing in the configuration declares. `systemd-tmpfiles` never
deletes a link that is no longer declared, so a dropped manifest entry
otherwise leaves a stale or dangling symlink that k3s re-applies or fails
its deploy scan on. Declared names are computed from tmpfiles settings and
rules and, when present, `sops` template and secret paths. Regular files
and directories are never touched. The unit runs before k3s, after
tmpfiles has linked the declared entries.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.manifestsPrune.enable` | bool | `false` | Enable removal of undeclared k3s add-on links. |
| `nixk3s.manifestsPrune.manifestsDir` | str | `"/var/lib/rancher/k3s/server/manifests"` | The k3s auto-deploy manifests directory; must be absolute with no trailing slash. |
| `nixk3s.manifestsPrune.declared` | listOf str (read-only) | computed | Declared manifest file names kept in `manifestsDir`. |

### `nixk3s.imageMirror` — `nixosModules.image-mirror`

Writes one containerd `certs.d/<registry>/hosts.toml` per upstream registry,
pointing pulls through a pull-through mirror first
(`<scheme>://<host>:<port>/v2/<registry>`, `override_path = true`) and falling
back to the upstream registry (`server`) automatically. Containerd reads
`hosts.toml` at every pull, so a change never restarts `k3s.service`; the unit
is `partOf = [ "k3s.service" ]` because k3s rewrites `certs.d` on start, so
the files are re-created whenever k3s restarts. When `tokenFile` is set, the
script adds a Basic `Authorization` header for the mirror host only and writes
the files under `umask 077`; when it is not set, no header block is written.
Each file is written to a temporary directory and renamed into place.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.imageMirror.enable` | bool | `false` | Enable containerd registry mirrors via `hosts.toml`. |
| `nixk3s.imageMirror.host` | str | required when enabled | Hostname or IP of the mirror endpoint as in its certificate; must not be empty. |
| `nixk3s.imageMirror.port` | port | `5000` | Port of the mirror endpoint. |
| `nixk3s.imageMirror.scheme` | enum `"https"`, `"http"` | `"https"` | Scheme of the mirror endpoint; `"http"` only for loopback or same-host mirrors. |
| `nixk3s.imageMirror.address` | nullOr str | `null` | Optional IP address written to `networking.hosts` for `host` when cluster DNS is not the node resolver. |
| `nixk3s.imageMirror.caPem` | nullOr str | `null` | Optional PEM CA certificate for verifying the mirror's TLS certificate. |
| `nixk3s.imageMirror.user` | str | `"reader"` | Username for Basic auth when `tokenFile` is set; must not be empty then. |
| `nixk3s.imageMirror.tokenFile` | nullOr path | `null` | Optional runtime path holding the single-line mirror read token; when `null`, omits the `Authorization` header section. |
| `nixk3s.imageMirror.registries` | listOf str | `[ "docker.io" "ghcr.io" "quay.io" "lscr.io" "registry.k8s.io" "codeberg.org" "docker.angie.software" ]` | Upstream registries mirrored under `/v2/<registry>`; entries must be non-empty hostnames without slashes. |
| `nixk3s.imageMirror.certsDir` | str | `"/var/lib/rancher/k3s/agent/etc/containerd/certs.d"` | Containerd `certs.d` directory; must be absolute with no trailing slash. |
| `nixk3s.imageMirror.containerdSocket` | str | `"/run/k3s/containerd/containerd.sock"` | Containerd socket the script waits for before writing; must be absolute. |
| `nixk3s.imageMirror.waitAttempts` | positive int | `150` | Number of attempts to wait for the containerd socket. |
| `nixk3s.imageMirror.waitIntervalSeconds` | positive int | `2` | Delay in seconds between socket wait attempts. |

### `nixk3s.fluxMcp` — `nixosModules.flux-mcp`

Deploys the upstream `flux-operator-mcp` server (the nixpkgs package
`fluxcd-operator-mcp`) as a hardened systemd unit reachable only from loopback
peers. A non-blocking helper unit (`<unitName>-kubeconfig`) waits for the
ServiceAccount token Secret, renders a `0700`-protected runtime kubeconfig
from the k3s server CA, and starts the server with
`systemctl start --no-block`; the server unit runs as a dynamic user, receives
the kubeconfig only via `LoadCredential`, and is gated on the kubeconfig
existing. Host-specific loopback addresses, reverse-proxy and certificate
configuration stay in the caller.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.fluxMcp.enable` | bool | `false` | Enable the read-only Flux MCP server backed by a k3s ServiceAccount token. |
| `nixk3s.fluxMcp.package` | package | `pkgs.fluxcd-operator-mcp` | Package providing `flux-operator-mcp`. |
| `nixk3s.fluxMcp.unitName` | str | `"flux-mcp"` | Base name for the server and kubeconfig systemd units; must not be empty. |
| `nixk3s.fluxMcp.namespace` | str | `"flux-system"` | Kubernetes namespace holding the ServiceAccount token Secret; must not be empty. |
| `nixk3s.fluxMcp.serviceAccount` | str | `"flux-mcp"` | ServiceAccount name written into the generated kubeconfig; must not be empty. |
| `nixk3s.fluxMcp.tokenSecretName` | str | `"${config.nixk3s.fluxMcp.serviceAccount}-token"` | Kubernetes Secret holding the ServiceAccount token; must not be empty. |
| `nixk3s.fluxMcp.contextName` | str | `"k3s"` | Kubeconfig cluster and context name; must not be empty. |
| `nixk3s.fluxMcp.apiServer` | str | `"https://127.0.0.1:6443"` | Kubernetes API server URL written into the kubeconfig; must not be empty. |
| `nixk3s.fluxMcp.serverCaFile` | path | `"/var/lib/rancher/k3s/server/tls/server-ca.crt"` | Path to the k3s cluster CA certificate. |
| `nixk3s.fluxMcp.port` | port | `8419` | Loopback HTTP port passed to `--port`. |
| `nixk3s.fluxMcp.readOnly` | bool | `true` | Pass `--read-only` to the server when true. |
| `nixk3s.fluxMcp.maskSecrets` | bool | `true` | Pass `--mask-secrets=true` or `--mask-secrets=false`. |
| `nixk3s.fluxMcp.kubeconfigPath` | str (read-only) | `"/run/${config.nixk3s.fluxMcp.unitName}-kubeconfig/kubeconfig"` | Path of the rendered runtime kubeconfig. |

### `nixk3s.tenancy` — `nixidyModules.tenancy`

Renders every AppProject, and any anchored Namespace, in one nixidy
Application at a low sync-wave.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.tenancy.enable` | bool | `false` | Enable the tenancy model. |
| `nixk3s.tenancy.argoNamespace` | str | `"argocd"` | Namespace holding Argo CD and the AppProject CRs. |
| `nixk3s.tenancy.destinationServer` | str | `"https://kubernetes.default.svc"` | Cluster API endpoint in every generated destination. |
| `nixk3s.tenancy.appName` | str | `"projects"` | Name of the Application that carries the rendered projects and namespaces. |
| `nixk3s.tenancy.syncWave` | str | `"-2"` | Sync-wave annotation on that Application. |
| `nixk3s.tenancy.projects` | attrsOf submodule | `{ }` | The projects, keyed by name. |
| `nixk3s.tenancy.projects.<name>.description` | str | required | Human-readable purpose of the project. |
| `nixk3s.tenancy.projects.<name>.destinationNamespaces` | listOf str | `[ ]` | Namespaces this project's Applications may deploy into. |
| `nixk3s.tenancy.projects.<name>.sourceRepos` | listOf str | `[ "*" ]` | Git repositories this project's Applications may source from. |
| `nixk3s.tenancy.projects.<name>.clusterResourceWhitelist` | listOf submodule | `[ { group = "*"; kind = "*"; } ]` | Cluster-scoped kinds the project may manage. |
| `nixk3s.tenancy.projects.<name>.namespaceResourceWhitelist` | listOf submodule | `[ { group = "*"; kind = "*"; } ]` | Namespaced kinds the project may manage. |
| `nixk3s.tenancy.projects.<name>.namespaces` | attrsOf submodule | `{ }` | Namespaces this project anchors as real Namespace objects. |
| `...clusterResourceWhitelist.*.group` | str | required | API group to allow (`"*"` for all). |
| `...clusterResourceWhitelist.*.kind` | str | required | Kind to allow (`"*"` for all). |
| `...namespaceResourceWhitelist.*.group` | str | required | API group to allow. |
| `...namespaceResourceWhitelist.*.kind` | str | required | Kind to allow. |
| `...namespaces.<name>.protected` | bool | `true` | Stamp `argocd.argoproj.io/sync-options: Prune=false`. |
| `...namespaces.<name>.labels` | attrsOf str | `{ }` | Extra labels on the Namespace. |
| `...namespaces.<name>.annotations` | attrsOf str | `{ }` | Extra annotations; these win over the automatic ones. |
| `...namespaces.<name>.syncWave` | nullOr str | `null` | Optional intra-Application sync-wave for the Namespace. |

When the module is enabled it adds three config-side projects (`management`,
`advanced`, `apps`) with `mkDefault` descriptions; consumer definitions extend
them attribute by attribute. Namespace names must be unique across all
projects.

### `nixk3s.appPlatform` — `nixidyModules.apps`

Fleet-side values the app grammar reads.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.appPlatform.defaultProject` | str | `"apps"` | AppProject used when an app does not name one. |
| `nixk3s.appPlatform.labelPrefix` | str | `"nixk3s.dev"` | Prefix for the grammar's own labels (`exposure`, `scaling`, `wake`, `gpu`, `node-pinned`, `runs-as-root`). |
| `nixk3s.appPlatform.gpuResourceName` | nullOr str | `null` | Extended resource the cluster advertises for its GPU; required when an app sets `gpu = true`. |
| `nixk3s.appPlatform.hostPathNodeSelector` | attrsOf str | `{ }` | Node selector stamped on apps with node-path state. |
| `nixk3s.appPlatform.identities` | attrsOf submodule | `{ }` | Identity registry: role name to numeric uid/gid. |
| `nixk3s.appPlatform.identities.<name>.uid` | ints.unsigned | required | Numeric user id for the role. |
| `nixk3s.appPlatform.identities.<name>.gid` | ints.unsigned | required | Numeric group id for the role. |
| `nixk3s.appPlatform.identities.<name>.fsGroup` | ints.unsigned | the role's `gid` | fsGroup rendered only when a volume asks for it. |
| `nixk3s.appPlatform.rawEscapeHatchApps` | listOf str (read-only) | enabled apps with a non-empty `raw` | Countable list of apps using the `raw` escape hatch. |
| `nixk3s.appPlatform.multiContainerApps` | listOf str (read-only) | enabled apps with companions or init containers | Countable list of multi-container apps. |

### `nixk3s.apps` — `nixidyModules.apps`

Each attribute is one app. The grammar renders an Argo CD Application, an
optional Namespace, a Deployment and, when any container publishes a port, a
Service.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.apps.<name>.enable` | bool | `true` | Render the app; set false to park the declaration. |
| `nixk3s.apps.<name>.name` | str | the attribute name | Name of the app and its objects. |
| `nixk3s.apps.<name>.namespace` | str | the attribute name | Namespace the app lands in. |
| `nixk3s.apps.<name>.createNamespace` | bool | `false` | Create the namespace, always stamped `Prune=false`. |
| `nixk3s.apps.<name>.project` | str | `nixk3s.appPlatform.defaultProject` | AppProject the Application belongs to. |
| `nixk3s.apps.<name>.image` | str | required | Image for the app's own container. |
| `nixk3s.apps.<name>.command` | listOf str | `[ ]` | Entrypoint override. |
| `nixk3s.apps.<name>.args` | listOf str | `[ ]` | Entrypoint arguments. |
| `nixk3s.apps.<name>.env` | attrsOf str | `{ }` | Plain environment variables; scanned for IP literals. |
| `nixk3s.apps.<name>.ports` | attrsOf port | `{ }` | Named ports the app's own container listens on. |
| `nixk3s.apps.<name>.companions` | attrsOf companion | `{ }` | Additional long-lived containers in the same pod. |
| `nixk3s.apps.<name>.init` | listOf initContainer | `[ ]` | Ordered containers that run to completion before the app's containers. |
| `nixk3s.apps.<name>.exposure` | enum `"internal"`, `"nb"`, `"public"` | `"internal"` | Reachability class, recorded as a label. |
| `nixk3s.apps.<name>.scaling` | enum `"always"`, `"scale-to-zero"` | `"always"` | Whether the app owns a replica count or idles to zero. |
| `nixk3s.apps.<name>.wake` | nullOr enum `"keda"`, `"sablier"` | `null` | Wake front for a scale-to-zero app; null picks by `gpu`. |
| `nixk3s.apps.<name>.gpu` | bool | `false` | Request one GPU device on the app's own container. |
| `nixk3s.apps.<name>.replicas` | ints.positive | `1` | Replica count while running; only valid with `scaling = "always"`. |
| `nixk3s.apps.<name>.singleWriter` | bool | `false` | Force `Recreate` even without durable state. |
| `nixk3s.apps.<name>.identity` | nullOr str | `null` | Identity role the pod runs as; `"root"` is reserved. |
| `nixk3s.apps.<name>.identityEnv.user` | nullOr str | `null` | Environment variable name carrying the user id. |
| `nixk3s.apps.<name>.identityEnv.group` | nullOr str | `null` | Environment variable name carrying the group id. |
| `nixk3s.apps.<name>.security.allowPrivilegeEscalation` | nullOr bool | `null` | Container field; only `false` is accepted. |
| `nixk3s.apps.<name>.security.readOnlyRootFilesystem` | nullOr bool | `null` | Container read-only root filesystem. |
| `nixk3s.apps.<name>.security.capabilitiesDrop` | listOf str | `[ ]` | Capabilities to drop. |
| `nixk3s.apps.<name>.security.runAsNonRoot` | nullOr bool | `null` | Pod-level refusal to run as uid 0. |
| `nixk3s.apps.<name>.security.seccomp` | nullOr enum `"RuntimeDefault"`, `"Unconfined"` | `null` | Pod-level seccomp profile. |
| `nixk3s.apps.<name>.resources.requests` | attrsOf str | `{ }` | Scheduler requests for the app's container. |
| `nixk3s.apps.<name>.resources.limits` | attrsOf str | `{ }` | Ceilings for the app's container. |
| `nixk3s.apps.<name>.probes.readiness` | nullOr probe | `null` | Readiness probe for the app's container. |
| `nixk3s.apps.<name>.probes.liveness` | nullOr probe | `null` | Liveness probe for the app's container. |
| `nixk3s.apps.<name>.probes.startup` | nullOr probe | `null` | Startup probe for the app's container. |
| `nixk3s.apps.<name>.state` | attrsOf stateEntry | `{ }` | Volumes the app needs, keyed by volume name. |
| `nixk3s.apps.<name>.secrets` | attrsOf secretEntry | `{ }` | Existing Secrets the app consumes. |
| `nixk3s.apps.<name>.rendersService` | bool (read-only) | whether any container publishes a port | The single authority on whether the app has an in-cluster address. |
| `nixk3s.apps.<name>.adopt` | bool | `false` | Render with server-side apply and diff for taking over existing objects. |
| `nixk3s.apps.<name>.raw` | listOf str | `[ ]` | Whole YAML objects passed through untyped; every use warns. |
| `nixk3s.apps.<name>.origin` | nullOr str | `null` | Declaring module set, when `addressing` is composed. |
| `nixk3s.apps.<name>.slot` | nullOr ints.unsigned | `null` | Position inside the origin's band, when `addressing` is composed. |

#### Port entries — `nixk3s.apps.<name>.ports.<port>`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `number` | port | required | Container-side port number. |
| `protocol` | enum `"TCP"`, `"UDP"`, `"SCTP"` | `"TCP"` | IP protocol. |
| `servicePort` | nullOr port | `null` | Service-side port when it differs from `number`. |
| `publish` | bool | `true` | Whether the Service publishes this port. |

#### Probe entries — `...probes.<kind>` and companion/init probe fields

| Option | Type | Default | Purpose |
|---|---|---|---|
| `port` | str | required | Name of a port the same container declares. |
| `path` | nullOr str | `null` | HTTP path to GET; null probes TCP. |
| `initialDelaySeconds` | ints.unsigned | `0` | Delay before the first probe. |
| `periodSeconds` | ints.positive | `10` | Interval between probes. |
| `failureThreshold` | ints.positive | `3` | Consecutive failures before the verdict is acted on. |
| `timeoutSeconds` | ints.positive | `1` | Maximum duration of one probe. |

#### Mount entries — `...mountPath`/`mounts` and container `mounts`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `mountPath` | str | required | Absolute path inside the container. |
| `subPath` | nullOr str | `null` | Relative path within the volume. |
| `readOnly` | bool | `false` | Mount read-only; ORed with the volume's own `readOnly`. |

#### Companion containers — `nixk3s.apps.<name>.companions.<name>`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `image` | str | required | Image for this companion. |
| `command` | listOf str | `[ ]` | Entrypoint override. |
| `args` | listOf str | `[ ]` | Entrypoint arguments. |
| `env` | attrsOf str | `{ }` | Plain environment; scanned for IP literals. |
| `ports` | attrsOf port | `{ }` | Named ports this container listens on. |
| `mounts` | attrsOf (listOf mount) | `{ }` | This container's mounts, keyed by volume name. |
| `resources.requests` | attrsOf str | `{ }` | Scheduler requests. |
| `resources.limits` | attrsOf str | `{ }` | Ceilings. |
| `probes.readiness` | nullOr probe | `null` | Readiness probe. |
| `probes.liveness` | nullOr probe | `null` | Liveness probe. |
| `probes.startup` | nullOr probe | `null` | Startup probe. |
| `security.allowPrivilegeEscalation` | nullOr bool | `null` | Container field; only `false` is accepted. |
| `security.readOnlyRootFilesystem` | nullOr bool | `null` | Read-only root filesystem. |
| `security.capabilitiesDrop` | listOf str | `[ ]` | Capabilities to drop. |

#### Init containers — `nixk3s.apps.<name>.init[]`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `name` | str | required | Container name, unique across the pod. |
| `image` | str | required | Image for this init container. |
| `command` | listOf str | `[ ]` | Entrypoint override. |
| `args` | listOf str | `[ ]` | Entrypoint arguments. |
| `env` | attrsOf str | `{ }` | Plain environment; scanned for IP literals. |
| `mounts` | attrsOf (listOf mount) | `{ }` | This container's mounts, keyed by volume name. |
| `resources.requests` | attrsOf str | `{ }` | Scheduler requests. |
| `resources.limits` | attrsOf str | `{ }` | Ceilings. |
| `security.allowPrivilegeEscalation` | nullOr bool | `null` | Container field; only `false` is accepted. |
| `security.readOnlyRootFilesystem` | nullOr bool | `null` | Read-only root filesystem. |
| `security.capabilitiesDrop` | listOf str | `[ ]` | Capabilities to drop. |

Init containers declare no ports and no probes.

#### State entries — `nixk3s.apps.<name>.state.<volume>`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `claim` | nullOr str | `null` | Name of an existing PersistentVolumeClaim. |
| `hostPath` | nullOr str | `null` | Path on the node; pins the pod to that node. |
| `hostPathType` | enum `"Directory"`, `"DirectoryOrCreate"`, `"File"`, `"FileOrCreate"`, `"Socket"`, `"CharDevice"`, `"BlockDevice"` | `"Directory"` | `hostPath.type`, valid only with a `hostPath` backing. |
| `configMap` | nullOr str | `null` | Name of an existing ConfigMap. |
| `secret` | nullOr str | `null` | Name of an existing Secret, mounted as a volume. |
| `emptyDir` | bool | `false` | Writable scratch directory discarded with the pod. |
| `items` | attrsOf str | `{ }` | Key-to-relative-filename projection for a ConfigMap or Secret backing. |
| `ownership` | enum `"site-curated"`, `"kubelet"` | `"site-curated"` | Whether the kubelet applies the identity's `fsGroup`. |
| `mountPath` | nullOr str | `null` | Single mount path inside the app's own container. |
| `mounts` | listOf mount | `[ ]` | Several mounts from this one volume. |
| `readOnly` | bool | `false` | Mount read-only; ORed with each mount's own `readOnly`. |

Exactly one of the five backings (`claim`, `hostPath`, `emptyDir`,
`configMap`, `secret`) must be chosen per entry. Durable backings are `claim`
and `hostPath`.

#### Secret entries — `nixk3s.apps.<name>.secrets.<name>`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `secret` | str | the attribute name | Name of the existing Secret. |
| `envFrom` | bool | `false` | Inject every key as an environment variable. |
| `env` | attrsOf str | `{ }` | Variables sourced from named keys, as `VAR = "key"`. |
| `mountPath` | nullOr str | `null` | Mount the whole Secret as a directory in the app's own container. |
| `containers` | nullOr (listOf str) | `null` | Containers that receive `envFrom`/`env`; null means the app's own. |
| `optional` | bool | `false` | Allow the pod to start when the Secret is missing. |

### `nixk3s.addressing` — `nixidyModules.addressing`

The band model: an origin binds a band, apps take slots inside it, and a slot
outside the band fails eval. The module governs numbers; it renders nothing
from them.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.addressing.enable` | bool | `false` | Enable the band model. |
| `nixk3s.addressing.bands` | attrsOf submodule | `{ }` | Bands, keyed by name. |
| `nixk3s.addressing.bands.<name>.base` | ints.unsigned | required | First slot in the band. |
| `nixk3s.addressing.bands.<name>.size` | ints.positive | `16` | Number of slots the band holds. |
| `nixk3s.addressing.bands.<name>.description` | str | `""` | What the band is for. |
| `nixk3s.addressing.bindings` | attrsOf str | `{ }` | Origin to band name; every origin using a slot must appear. |
| `nixk3s.addressing.reservations` | attrsOf submodule | `{ }` | Positions held by workloads this module does not render. |
| `nixk3s.addressing.reservations.<name>.slot` | ints.unsigned | required | The reserved position. |
| `nixk3s.addressing.reservations.<name>.origin` | str | required | Origin whose band the position is drawn from. |
| `nixk3s.addressing.reservations.<name>.note` | str | required | What holds the position. |
| `nixk3s.addressing.gpuBand` | nullOr str | `null` | Band an app takes when it burns the GPU, overriding its origin's band. |
| `nixk3s.addressing.fallbackBand` | nullOr str | `null` | Band an origin is advised to bind when no category fits; never applied automatically. |
| `nixk3s.addressing.warnFreeAtOrBelow` | ints.unsigned | `2` | Warn when a band has this many free slots or fewer; `0` disables. |
| `nixk3s.addressing.report` | attrsOf submodule (read-only) | computed | Occupancy report per band. |
| `nixk3s.addressing.report.<band>.base` | ints.unsigned (read-only) | computed | First slot in the band. |
| `nixk3s.addressing.report.<band>.last` | ints.unsigned (read-only) | computed | Last slot in the band. |
| `nixk3s.addressing.report.<band>.size` | ints.positive (read-only) | computed | Number of slots in the band. |
| `nixk3s.addressing.report.<band>.taken` | attrsOf str (read-only) | computed | Occupied slots, as slot to app name. |
| `nixk3s.addressing.report.<band>.free` | listOf ints.unsigned (read-only) | computed | Free slots, ascending. |
| `nixk3s.addressing.report.<band>.nextFree` | nullOr ints.unsigned (read-only) | computed | Lowest free slot, or null when full. |
| `nixk3s.addressing.report.<band>.origins` | listOf str (read-only) | computed | Origins bound to the band. |

The module also adds `origin` and `slot` to every app (see the app grammar
table). Bands must not overlap.

### `nixk3s.cockpit` — `nixidyModules.cockpit`

The platform's own surfaces, translated into the app grammar. The module
imports `apps`; `apps` does not import it. It is not part of
`nixidyModules.default`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixk3s.cockpit.origin` | str | `"nixk3s"` | Origin the surfaces are addressed under. |
| `nixk3s.cockpit.project` | str | `"management"` | Delivery project used unless a surface says otherwise. |
| `nixk3s.cockpit.surfaces` | attrsOf submodule | `{ }` | Surfaces, keyed by a name of the consumer's choosing. |
| `nixk3s.cockpit.emptyStartAccepted` | listOf str (read-only) | computed | Directories allowed to start empty against a catalogue refusal. |
| `nixk3s.cockpit.slots` | attrsOf ints.unsigned (read-only) | computed | Surface to claimed slot. |
| `nixk3s.cockpit.clusterSlots` | attrsOf ints.unsigned (read-only) | computed | Every declared surface that claims a slot. |
| `nixk3s.cockpit.renderedByGrammar` | listOf str (read-only) | computed | Surfaces rendered through the app grammar. |
| `nixk3s.cockpit.renderedDirectly` | listOf str (read-only) | computed | Surfaces delivered as opaque manifests. |
| `nixk3s.cockpit.notRendered` | listOf str (read-only) | computed | Surfaces that deliberately render nothing. |

#### Surfaces — `nixk3s.cockpit.surfaces.<name>`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `enable` | bool | `true` | Render the surface; set false to park it. |
| `face` | enum from the catalogue (`"homarr"`) | required | Which catalogued face this surface runs. |
| `version` | str | required | Image tag. |
| `image` | nullOr str | `null` | Whole image reference, overriding repository and version. |
| `namespace` | str | required | Namespace the surface lands in. |
| `createNamespace` | bool | `false` | Anchor the namespace. |
| `project` | str | `nixk3s.cockpit.project` | Delivery project. |
| `slot` | nullOr ints.unsigned | `null` | Position in the fleet's identity space. |
| `exposure` | enum `"internal"`, `"nb"`, `"public"` | `"internal"` | Reachability class. |
| `scaling` | enum `"always"`, `"scale-to-zero"` | `"always"` | Whether the surface may idle to zero. |
| `wake` | nullOr enum `"keda"`, `"sablier"` | `null` | Wake front for a scale-to-zero surface. |
| `adopt` | bool | `false` | Render with server-side apply and diff. |
| `posixIdentity` | nullOr submodule | `null` | Numeric uid/gid the image drops to, when the catalogue says it does. |
| `posixIdentity.uid` | ints.unsigned | required | User id the entrypoint drops to. |
| `posixIdentity.gid` | ints.unsigned | required | Group id. |
| `state` | attrsOf submodule | `{ }` | Backing for each directory the catalogue says the face writes. |
| `state.<dir>.claim` | nullOr str | `null` | Existing PersistentVolumeClaim, by name. |
| `state.<dir>.hostPath` | nullOr str | `null` | Directory on the node. |
| `state.<dir>.hostPathType` | enum `"Directory"`, `"DirectoryOrCreate"` | `"Directory"` | Whether the node path must already exist. |
| `state.<dir>.emptyStartAccepted` | nullOr str | `null` | Reason for accepting the catalogue's empty-start refusal. |
| `probes` | attrsOf submodule | `{ }` | Patience budget for each probe the catalogue warrants. |
| `probes.<kind>.initialDelaySeconds` | ints.unsigned | `0` | Delay before the first probe. |
| `probes.<kind>.periodSeconds` | ints.positive | required | Interval between probes. |
| `probes.<kind>.failureThreshold` | ints.positive | required | Failures tolerated before acting. |
| `probes.<kind>.timeoutSeconds` | ints.positive | required | Maximum duration of one probe. |
| `env` | attrsOf str | `{ }` | Extra environment, merged over the catalogue's. |
| `secrets` | attrsOf submodule | `{ }` | Secrets the surface consumes, keyed by Secret name. |
| `secrets.<name>.env` | attrsOf str | `{ }` | `VAR = "key"` references rendered as `secretKeyRef`. |

The catalogue lives in `lib/cockpit.nix`. State keys must match the
catalogue's directory names, probe keys must match the probes it warrants, and
the catalogue's own environment variables and refused probes cannot be
overridden.

### `nixapps.apps.naming` — `nixidyModules.recipes.naming`

A recipe that declares the naming application as six apps through
`nixk3s.apps`. It must be composed with `nixidyModules.apps` and
`nixidyModules.addressing`, and it reads identities from
`nixk3s.appPlatform.identities` and a band binding for origin `"nixapps"`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixapps.apps.naming.enable` | bool | `false` | Enable the recipe. |
| `nixapps.apps.naming.namespace` | str | required | Namespace for every naming workload. |
| `nixapps.apps.naming.webImage` | str | required | Digest-pinned web image. |
| `nixapps.apps.naming.workerImage` | str | required | Digest-pinned image holding the API, migration and queue binaries. |
| `nixapps.apps.naming.snapshotClaimName` | str | required | Existing claim read by the snapshot worker. |
| `nixapps.apps.naming.databaseHost` | str | required | Host of the existing PostgreSQL service. |
| `nixapps.apps.naming.databasePort` | port | `5432` | PostgreSQL port. |
| `nixapps.apps.naming.databaseName` | str | `"naming"` | Database name. |
| `nixapps.apps.naming.databaseUser` | str | `"naming"` | Database user. |
| `nixapps.apps.naming.databaseSecretName` | str | required | Secret holding the database password. |
| `nixapps.apps.naming.databasePasswordKey` | str | `"password"` | Key inside that Secret. |
| `nixapps.apps.naming.cursorSecretName` | str | required | Secret holding the cursor signing key. |
| `nixapps.apps.naming.cursorSecretKey` | str | `"key"` | Key inside that Secret. |
| `nixapps.apps.naming.agentAccounts` | listOf attrs | `[ ]` | Native account definitions. |
| `nixapps.apps.naming.accountQueueSecretName` | nullOr str | `null` | Secret holding the account queue key. |
| `nixapps.apps.naming.agentStateClaimName` | nullOr str | `null` | Claim holding native account state. |
| `nixapps.apps.naming.githubTokenSecretName` | nullOr str | `null` | Secret holding a GitHub token. |
| `nixapps.apps.naming.githubTokenKey` | str | `"token"` | Key inside that Secret. |
| `nixapps.apps.naming.webSlot` | ints.between 1 254 | required | Slot for the web app. |
| `nixapps.apps.naming.apiSlot` | ints.between 1 254 | required | Slot for the API app. |
| `nixapps.apps.naming.allowedHosts` | listOf str | required | Allowed HTTP hosts. |
| `nixapps.apps.naming.allowedOrigins` | listOf str | required | Allowed HTTP origins. |
| `nixapps.apps.naming.modelCatalogue` | attrs | required | Operator model catalogue, serialized for the API and model worker. |
| `nixapps.apps.naming.modelPhasePolicy` | attrs | required | Deadline and token policy per model phase. |
| `nixapps.apps.naming.modelSecrets` | attrsOf submodule | `{ }` | Serving-door credentials, keyed by name; each has a required `secret` (str) and `env` (attrsOf str). |
| `nixapps.apps.naming.databaseSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.queueSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.admissionSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.apiSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.modelWorkerSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.contractWorkerSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.snapshotWorkerSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.revalidationWorkerSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |
| `nixapps.apps.naming.migrationSettings.<setting>` | ints.positive | required | Values for `NAMING_<setting>`. |

### `nixidyModules.nixos-assertions`

An opt-in bridge for portable modules shared between NixOS, system-manager
and nixidy. Those modules emit the conventional top-level `assertions`
option, whereas nixidy evaluates `nixidy.assertions`; importing this module
forwards the top-level list into `config.nixidy.assertions` so the checks
stay live during manifest rendering. It is deliberately not part of
`nixidyModules.default`: importing it adds a top-level `assertions` option
to the environment, so taking it is a deliberate line.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `assertions` | listOf submodule (`assertion`, `message`) | `[ ]` | NixOS-style assertions forwarded into `nixidy.assertions`. |

The generated setting names are:

| Group | Setting names |
|---|---|
| `databaseSettings` | `DB_STATEMENT_TIMEOUT_MS`, `DB_LOCK_TIMEOUT_MS`, `DB_IDLE_TIMEOUT_MS` |
| `queueSettings` | `MODEL_QUEUE_CAPACITY`, `WORK_QUEUE_CAPACITY`, `PARTITION_EXECUTION_TIMEOUT_SECONDS` |
| `admissionSettings` | `WORKER_MAX_CALIBRATION_PROBES`, `WORKER_MAX_EXACT_CARDINALITY`, `WORKER_MAX_PARTITIONS`, `WORKER_MAX_PARTITION_CANDIDATES`, `WORKER_MAX_RULE_EVALUATIONS_PER_PARTITION`, `WORKER_MAX_REGISTRY_CHECKS_PER_PARTITION`, `WORKER_MAX_REGISTRY_TARGETS` |
| `apiSettings` | `DATABASE_POOL_SIZE`, `CONTROL_HEARTBEAT_SECONDS`, `HEARTBEAT_STALE_SECONDS`, `FINAL_VERIFICATION_EXECUTION_TIMEOUT_SECONDS`, `CHAT_CONTEXT_MESSAGES`, `CHAT_CONTEXT_BYTES`, `MAX_SYNCHRONOUS_MODEL_WAITERS` |
| `modelWorkerSettings` | `MODEL_WORKER_POOL_SIZE`, `SEMANTIC_BATCH_CANDIDATES`, `SEMANTIC_BATCH_PAIRS`, `RANKING_EXECUTION_TIMEOUT_SECONDS`, `MODEL_WORKER_HEARTBEAT_SECONDS`, `MODEL_WORKER_POLL_MILLISECONDS`, `MODEL_WORKER_LEASE_SECONDS`, `MODEL_WORKER_RETRY_DELAY_SECONDS`, `MODEL_WORKER_PRIORITY_AGING_SECONDS`, `MODEL_WORKER_INTERACTIVE_BURST`, `MODEL_WORKER_MAX_ACTIVE_TOTAL`, `MODEL_WORKER_MAX_ATTEMPTS` |
| `contractWorkerSettings` | `WORKER_POLL_SECONDS`, `WORKER_LEASE_SECONDS`, `WORKER_MAX_ATTEMPTS`, `WORKER_MAX_PARTITION_WORKING_SET_BYTES` |
| `snapshotWorkerSettings` | `SNAPSHOT_WORKER_POLL_SECONDS`, `SNAPSHOT_WORKER_LEASE_SECONDS`, `SNAPSHOT_WORKER_MAX_ATTEMPTS`, `SNAPSHOT_WORKER_TIMEOUT_SECONDS` |
| `revalidationWorkerSettings` | `REGISTRY_REVALIDATION_WORKER_POLL_SECONDS`, `REGISTRY_REVALIDATION_WORKER_LEASE_SECONDS`, `REGISTRY_REVALIDATION_WORKER_MAX_ATTEMPTS`, `REGISTRY_REVALIDATION_WORKER_TIMEOUT_SECONDS` |
| `migrationSettings` | `MIGRATION_STATEMENT_TIMEOUT_MS`, `MIGRATION_LOCK_TIMEOUT_MS` |

### `lib.mkConsumerModule`

`mkConsumerModule` is the published catalogue-to-grammar translator. It is a
function, not a fixed module: the option paths below are relative to the
`optionPath` the caller chooses (by default `[ namespace ]`).

Constructor arguments:

| Argument | Type | Default | Purpose |
|---|---|---|---|
| `namespace` | str | required | Stable label used in diagnostics. |
| `optionPath` | listOf str | `[ namespace ]` | Where the generated options are placed. |
| `catalogue` | attrs | `null` | One catalogue; mutually exclusive with `roots`. |
| `roots` | attrs | `null` | Several catalogue roots; mutually exclusive with `catalogue`. |
| `root` | str | `"applications"` | Root name in the one-catalogue form. |
| `selector` | str | `"app"` | Option naming the selected catalogue entry. |
| `platformOption` | str | `"clusterPlatform"` | Name of the published platform options. |
| `publishPlatformOptions` | bool | `true` | Publish the platform option node. |
| `platformOf` | function | `null` | Resolves platform values when publication is suppressed. |
| `originOptionPath` | listOf str | option path plus platform `origin` | Where diagnostics read the origin. |
| `extraPlatformOptions` | attrs | `{ }` | Additional platform options. |
| `extraNamespaceOptions` | attrs | `{ }` | Additional options beside the roots. |
| `extraOptions` | attrs | `{ }` | Additional or replacement per-declaration options. |
| `extend` | function | identity | Hook that refines the rendered app per entry. |
| `extraAssertions` | function | none | Additional assertions over all workloads. |
| `extraWarnings` | function | none | Additional warnings over all workloads. |
| `extraConfig` | function | none | Additional config derived from all workloads. |

Generated options (relative to `<optionPath>`):

| Option | Type | Default | Purpose |
|---|---|---|---|
| `<optionPath>.clusterPlatform.namespace` | str | required | Namespace workloads land in, when a root exposes `namespace`. |
| `<optionPath>.clusterPlatform.project` | str | required | Delivery project workloads belong to. |
| `<optionPath>.clusterPlatform.origin` | nullOr str | `null` | Declaring origin, read by the band model. |
| `<optionPath>.clusterSlots` | attrsOf ints.unsigned (read-only) | computed | Workload to claimed slot. |
| `<optionPath>.renderedByGrammar` | listOf str (read-only) | computed | Enabled entries dispatched to `app`. |
| `<optionPath>.renderedDirectly` | listOf str (read-only) | computed | Enabled `manifest` entries with at least one object. |
| `<optionPath>.notRendered` | listOf str (read-only) | computed | Enabled `reference` entries. |
| `<optionPath>.<root>.<name>.<selector>` | enum of catalogue entries | entry-dependent | Selected catalogue entry; absent on fixed-entry roots. |

Declaration options available per root (a root may enable or disable the
common ones; `enable` is always present):

| Option | Type | Default | Purpose |
|---|---|---|---|
| `<name>.enable` | bool | `true` | Render the workload. |
| `<name>.version` | nullOr str | `null` | Version, used as the catalogue image's tag. |
| `<name>.image` | nullOr str | `null` | Whole image reference, replacing repository plus version. |
| `<name>.manifests` | listOf str | `[ ]` | Opaque YAML for `manifest` entries. |
| `<name>.companionImages` | attrsOf str | `{ }` | Images for companions that have their own. |
| `<name>.companionResources` | attrsOf submodule | `{ }` | Resource scalars per companion. |
| `<name>.initImages` | attrsOf str | `{ }` | Images for init steps that have their own. |
| `<name>.objectName` | nullOr str | `null` | Name for the rendered objects when the live ones differ. |
| `<name>.replicas` | nullOr ints.unsigned | `null` | Replica count. |
| `<name>.namespace` | str | platform namespace | Namespace the workload lands in. |
| `<name>.createNamespace` | bool | `false` | Anchor the namespace. |
| `<name>.project` | str | platform project | Delivery project. |
| `<name>.slot` | nullOr ints.unsigned | `null` | Position in the fleet's identity space. |
| `<name>.exposure` | enum `"internal"`, `"nb"`, `"public"` | `"internal"` | Reachability class. |
| `<name>.scaling` | enum `"always"`, `"scale-to-zero"` | `"always"` | Whether the workload may idle to zero. |
| `<name>.wake` | nullOr enum `"keda"`, `"sablier"` | `null` | Wake front. |
| `<name>.adopt` | bool | `false` | Take over existing objects with server-side apply and diff. |
| `<name>.harden` | bool | `true` | Stamp the catalogue's hardening classes. |
| `<name>.state` | attrsOf backing | `{ }` | Backing for each directory the catalogue says it writes. |
| `<name>.probes` | attrsOf probeBudget | `{ }` | This cluster's probe budgets. |
| `<name>.resources.cpuRequest` | nullOr str | `null` | CPU request. |
| `<name>.resources.memoryRequest` | nullOr str | `null` | Memory request. |
| `<name>.resources.cpuLimit` | nullOr str | `null` | CPU limit. |
| `<name>.resources.memoryLimit` | nullOr str | `null` | Memory limit. |
| `<name>.credentials.secret` | nullOr str | `null` | Secret delivering the catalogue's credential variables. |
| `<name>.credentials.keys` | attrsOf str | `{ }` | Per-variable key overrides. |
| `<name>.credentials.secrets` | attrsOf str | `{ }` | Per-variable Secret overrides. |
| `<name>.requires.<service>.endpoint` | str | required | URL of a service the workload needs. |
| `<name>.publicUrl` | nullOr str | `null` | URL the workload is reached at, for self-referential links. |
| `<name>.identity` | nullOr str | `null` | Identity role. |
| `<name>.env` | attrsOf str | `{ }` | Extra plain environment. |
| `<name>.args` | listOf str | `[ ]` | Extra entrypoint arguments. |

Backing entries (`<name>.state.<dir>`):

| Option | Type | Default | Purpose |
|---|---|---|---|
| `claim` | nullOr str | `null` | Existing PersistentVolumeClaim, by name. |
| `hostPath` | nullOr str | `null` | Directory on the node. |
| `configMap` | nullOr str | `null` | Existing ConfigMap, by name. |
| `secret` | nullOr str | `null` | Existing Secret, by name. |
| `emptyDir` | bool | `false` | Scratch directory discarded with the pod. |
| `ownership` | enum `"site-curated"`, `"kubelet"` | `"site-curated"` | Whether the kubelet applies the identity's `fsGroup`. |
| `volumeName` | nullOr str | `null` | Rendered volume name when the live object differs. |
| `hostPathType` | enum `"Directory"`, `"DirectoryOrCreate"`, `"File"`, `"FileOrCreate"`, `"Socket"`, `"CharDevice"`, `"BlockDevice"` | `"Directory"` | `hostPath.type`. |
| `readOnly` | bool | `false` | Mount read-only. |
| `sharedWith` | nullOr str | `null` | Another state key whose physical backing this one shares. |
| `subPath` | nullOr str | `null` | Relative directory within a shared backing. |
| `mountOrder` | nullOr ints.unsigned | `null` | Position in the rendered mount list for a shared backing. |

Probe budgets (`<name>.probes.<kind>`):

| Option | Type | Default | Purpose |
|---|---|---|---|
| `periodSeconds` | nullOr ints.positive | `null` | Interval; null takes the catalogue's. |
| `failureThreshold` | nullOr ints.positive | `null` | Failures tolerated; null takes the catalogue's. |
| `timeoutSeconds` | nullOr ints.positive | `null` | Timeout; null takes the catalogue's. |
| `initialDelaySeconds` | nullOr ints.unsigned | `null` | Delay before the first probe. |

## Usage

### NixOS host

```nix
{
  inputs.nixk3s.url = "git+https://git.corbet.ch/corbet-nix/nixk3s-corbet-ch.git";

  outputs = { self, nixpkgs, nixk3s, ... }:
    let
      system = "x86_64-linux";
    in {
      nixosConfigurations.host-a = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          nixk3s.nixosModules.k3s-host
          {
            nixk3s.host = {
              enable = true;
              role = "server";
              nodeLabels.gpu = "amd";
            };
          }
        ];
      };
    };
}
```

### nixidy environment

```nix
{
  inputs.nixk3s.url = "git+https://git.corbet.ch/corbet-nix/nixk3s-corbet-ch.git";
  inputs.nixidy.url = "github:arnarg/nixidy";

  outputs = { self, nixpkgs, nixidy, nixk3s, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in {
      nixidyEnvs.${system} = nixidy.lib.mkEnvs {
        inherit pkgs;
        envs.example.modules = [
          nixk3s.nixidyModules.default
          {
            nixidy.target.repository = "https://example.org/example-org/gitops.git";
            nixidy.target.branch = "main";

            nixk3s.tenancy = {
              enable = true;
              projects.apps.destinationNamespaces = [ "example-apps" ];
            };

            nixk3s.apps.example-web = {
              namespace = "example-apps";
              image = "registry.example.org/example/web:1.2.3@sha256:0000000000000000000000000000000000000000000000000000000000000000";
              ports.http.number = 8080;
              exposure = "internal";
            };
          }
        ];
      };
    };
}
```

The rendered tree is then committed and reconciled by Argo CD; the pattern is
described in [docs/SPINE.md](docs/SPINE.md).

### Consumer catalogue

```nix
nixk3s.lib.mkConsumerModule {
  namespace = "nixexample";
  catalogue = (import ./catalogue.nix { }).entries;
}
```

This produces `nixexample.clusterPlatform` and `nixexample.applications`.
The general form passes `roots` instead of `catalogue`; see
[docs/CONSUMER.md](docs/CONSUMER.md).

## Integration with sibling repositories

This repository takes no sibling `nix*` repository as a flake input. Its only
non-nixpkgs input is `nixidy`.

The following sibling repositories list this repository as a flake input:
`nixapps`, `nixci`, `nixcloud`, `nixcreative`, `nixdb`, `nixdev`, `nixhome`,
`nixmsg`, `nixnotes`, `nixoffice`, `nixrecord`, `nixshare`, `nixvault`,
`nixwatch`.

The naming recipe (`nixidyModules.recipes.naming`) was folded in from the
nixapps repository; the recipe's option path remains `nixapps.apps.naming`.

## Checks and tests

`nix flake check` evaluates every check under `checks.x86_64-linux`. Only
`x86_64-linux` is declared, because the checks build real nixidy environments
whose manifest reads are import-from-derivation. CI selects checks through
`.ci/ccid.toml` and runs them with `.ci/run-cached.sh`; the per-push job runs
the native and list selections, and the manually triggered heavy job runs the
`all-systems` selection.

| Check | What it verifies |
|---|---|
| `tenancy-renders` | Renders the tenancy module together with the app grammar, the addressing module and the examples in `examples/all`, producing a nixidy environment package. |
| `apps-render` | Parses the manifests the grammar produced and asserts fields: selectors match pods, Service ports resolve, state backings and node pins appear, secrets are references, init order is preserved, scale-to-zero omits replicas, created namespaces are protected, and a private overlay lands on the rendered objects. |
| `apps-fail-closed` | Renders one otherwise-valid declaration for each app-grammar guard with exactly one violation and asserts refusal; control declarations must render, and guard refusals are read back by message. |
| `addressing` | Renders in-band declarations and asserts the report; asserts eval failure for out-of-band slots, unbound origins, unknown bands, duplicate claims, overlapping bands and a full band; asserts the refusal text names the app, number and bands; checks the grammar with the model enabled and disabled. |
| `cockpit-eval` | Resolves an example surface in two environments and asserts every cockpit guard refuses a declaration that violates it, with message checks for assertion-shaped failures. |
| `cockpit-render` | Reads the rendered cockpit tree and asserts the catalogue-supplied port, probe pages, paths and identity reach the manifests, the declaration supplies probe budgets, a refused probe is absent, and `adopt` changes only the Application's apply behaviour (read from two renders). |
| `consumer-eval` | Asserts each consumer-factory guard refuses a declaration with exactly one violation, by message, against a control that renders. |
| `consumer-render` | Reads the factory's rendered manifests and asserts the knowledge/value split and the accepted catalogue spellings (ports, mounts, probes, credentials, hardening). |
| `consumer-multi-root` | Asserts the multi-root factory's guards and messages, including dispatch by entry kind and slot publication for manifest and reference entries. |
| `consumer-multi-root-renders` | Produces the rendered nixidy environment package for the multi-root example. |
| `host-module-evaluates` | Composes `nixosModules.k3s-host` into a NixOS system and forces the configuration's derivation path, evaluating every option, assertion and type check without building the system. |
| `host-module-eval` | Evaluates `nixk3s.host` disabled-by-default, with `LimitedSwap`, with image import (via `airgapImages` and via external `services.k3s.images`), and with invalid drop-in / post-import-unit values refused by assertion. |
| `fra-handover-module-eval` | Evaluates `nixosModules.fra-handover` disabled, enabled with a stub binary, and with empty `imageName`/`user` assertions, then inspects the built image tarball config JSON for `RepoTags`, `Entrypoint`, `User`, `SSL_CERT_FILE`, and `extraEnv`. |
| `flux-module-eval` | Evaluates `nixosModules.flux` disabled, enabled with a stub `fluxcut` (with and without shards, verifying every argument position and the no-shard arity), and with empty `sourceImage`/shard assertions. |
| `manifests-prune-module-eval` | Evaluates `nixosModules.manifests-prune` disabled and enabled, asserts the declared set from tmpfiles settings, rules and `sops` paths and the unit ordering, refuses a relative or trailing-slash `manifestsDir`, and runs the real prune script against stales, dangling and dotfile links while keeping declared links, regular files and directories. |
| `image-mirror-module-eval` | Evaluates `nixosModules.image-mirror` disabled, enabled over https with Basic auth and over http without, asserts the `networking.hosts` entry and unit ordering, refuses an empty host, empty or slashed registries, an empty user with a token file and a relative `certsDir`, and runs the real script against real Unix sockets to verify the generated `hosts.toml` files, their permissions and the missing-socket failure. |
| `flux-mcp-module-eval` | Evaluates `nixosModules.flux-mcp` disabled, enabled with defaults and with a custom unit, asserts the kubeconfig and server unit hardening and flags, derives the token Secret name, refuses empty unit, namespace, service account and API server values, and verifies the generated kubeconfig script waits for the derived Secret and starts the server without blocking. |
| `cilium-datapath-module-eval` | Evaluates `nixosModules.cilium-datapath` enabled, disabled and absent; enabled sets `net.ipv4.conf.default.rp_filter` and `net.ipv4.conf.all.rp_filter` to `0`, and neither disabled nor absent sets either sysctl. |
| `nixos-assertions-eval` | Evaluates `nixidyModules.nixos-assertions` with no assertions, with two passing entries that must merge into `nixidy.assertions` and render, and with a false entry that must appear in `nixidy.assertions` and stop the render. |

The host check evaluates the configuration; it does not boot a machine. The
example host configuration uses a `tmpfs` root and exists only to type-check
the module.

## Roadmap

- Support for Flux as the reconciler, event-driven and with caching for slow uplinks.
- Support for policy rules defined once in Nix and enforced both in CI and as admission policy.

## Licence

Outbound licence is `MIT OR Apache-2.0`. See `LICENSE-MIT` and `LICENSE-APACHE`; every source file carries `SPDX-License-Identifier: MIT OR Apache-2.0`.
