# Modules

| Module | Class | What it is |
|---|---|---|
| [`k3s-host/`](k3s-host) | `nixosModules.k3s-host` | The NixOS side: k3s server defaults, declarative node labels, airgap image import, disabled bundled components, extra server flags. |
| [`manifests-prune/`](manifests-prune) | `nixosModules.manifests-prune` | Removes symlinks in the k3s auto-deploy manifests directory that the configuration no longer declares; regular files and directories are left alone. |
| [`image-mirror/`](image-mirror) | `nixosModules.image-mirror` | Writes containerd `certs.d/<registry>/hosts.toml` files pointing pulls through a pull-through mirror first and falling back to upstream automatically. |
| [`flux-mcp/`](flux-mcp) | `nixosModules.flux-mcp` | Hardened read-only Flux MCP server backed by a k3s ServiceAccount token, restricted to loopback peers. |
| [`cilium-datapath/`](cilium-datapath) | `nixosModules.cilium-datapath` | Sets `net.ipv4.conf.{all,default}.rp_filter = 0` when enabled; unnumbered pod veths require the reverse-path filter off. |
| [`tenancy/`](tenancy) | `nixidyModules.tenancy` | The Argo CD AppProject tenancy model and its allowed-destination conventions. |
| [`apps/`](apps) | `nixidyModules.apps` | The app grammar: apps declare what they NEED, this renders the Application, Namespace, Deployment and Service. |
| [`addressing/`](addressing) | `nixidyModules.addressing` | The band model: a repository binds a band, its apps take slots inside it, and a slot outside it fails eval. |
| [`cockpit/`](cockpit) | `nixidyModules.cockpit` | The platform's own faces: a catalogue of the surfaces you open to see whether the platform is working, translated into the app grammar. |
| [`nixos-assertions/`](nixos-assertions) | `nixidyModules.nixos-assertions` | Opt-in bridge forwarding top-level `assertions` into `nixidy.assertions` so portable NixOS/system-manager modules keep their checks live in nixidy; not part of `nixidyModules.default`. |

The nixidy environment pattern and Argo CD bootstrap live in
[docs/SPINE.md](../docs/SPINE.md) as a document rather than a module — it is a
wiring pattern for a consumer's flake, not something to import.

`nixidyModules.default` carries the first three together: each works alone, but
importing them together is what makes the interlocks checkable — an app whose
namespace is missing from its project's destinations fails eval instead of
failing to sync, and an app whose slot is outside its repository's band fails
eval instead of colliding in every address space that number feeds.

**The cockpit is deliberately not in the default.** The other three are
mechanism and know nothing about what kind of apps you have; the cockpit is the
one catalogue of particular software here, and it is allowed to exist only
because nothing in it is an app you *have* — a face belongs there only if it
would still be worth running on a cluster with no apps in it. Importing
"everything" must not hand a consumer an opinion about which dashboards exist,
so taking it is its own line. The dependency runs one way: the cockpit imports
the grammar, the grammar cannot see the cockpit, and the check that renders the
grammar composes it without one.
