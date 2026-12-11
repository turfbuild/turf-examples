# turf-examples

Reference Terraform/HCL examples and agent integrations for
[Turf](https://github.com/turfbuild/turf) — a drop-in replacement for Terraform
with agentic superpowers, exposed as an infrastructure MCP server.

Every artifact here consumes the Turf MCP server only through the MCP protocol or
through ordinary Terraform HCL — there are no Go imports of Turf internals.

## Layout

```
terraform/        Standard Terraform/HCL configurations
  kubernetes/
    kind-crd/       kind cluster → CustomResourceDefinition → custom resource
    kind-helm/      kind cluster → Helm release (podinfo)
    hpa-walkthrough/  php-apache + HorizontalPodAutoscaler on an existing cluster
    node-maintenance/  a set of nodes held in maintenance, the runbook's steps
                    as actions (kubectl + kubewait + the agent)
    in-cluster/     a namespace, a ConfigMap and a Job from the pod's service account;
                    published as a configuration image
  aws/
    lambda-fleet/   a fleet of Lambda functions, patched in place by one variable
  azure/
    avm-resourcegroup/   multi-instance Azure resource groups via a published AVM module
  gcp/
    gke-demo/       GKE Autopilot cluster with custom VPC networking
  language/         Terraform language & feature demos
    actions/        Terraform Actions — action blocks + lifecycle.action_trigger
    two-phase/      staged-then-commit convergence (stretch/advanced)
    replace-ordering/  replacement teardown ordering + infectious create-before-destroy

use-cases/        End-to-end stacks for a real domain, composed from local modules
  datacenter/
    ngc-stack/      NVIDIA GPU Cloud — GPU Operator + NIM Operator + cert-manager
                    + ExternalDNS on a kind cluster with no GPU
    aicr-stack/     NVIDIA AI Cluster Runtime — 16 Helm releases generated from
                    one AICR recipe, deployed as the dependency graph it declares
    aicr-workload-cluster/  the same bundle on a cluster that already exists,
                    by name, with a question for a person before the GPU Operator
    aicr-eks-certification/  spec: EKS (ported from mchmarny/cluster) + the AICR
                    stack + an NVCRE certification, waits as Terraform actions
    ansible-k3s/    EC2 hosts made a k3s cluster by an Ansible playbook action,
                    then a CRD and an object of its kind on that cluster
    slinky-stack/   NVIDIA's Slurm-in-Run:ai tutorial as one graph: Slinky + KAI
                    Scheduler + GPU Operator on kind, waits as kubewait actions

integrations/     How to drive turf-mcp-server from different agent runtimes
  kagent/             Points to turfbuild/turf-kagent: Turf in kagent 1.0, the
                      engine on Knative, state in the cluster
  turf-cli/           Configuring the standalone Turf CLI (.turf/): user skills
                      + model config (turf.yaml — first-available, named, local)
  kubernetes-backend/ Store Turf state in-cluster via the kubernetes state backend
  scalr/              Turf tailored for Scalr: remote backend, setup-as-code,
                      OPA policy, module registry, and MCP read-back
```

## Running the examples

Every example runs the same way. Turf plans and applies through an engine that runs on your
machine: the server starts it when a tool first needs it, and it keeps running, so a rollout
keeps going when the client or the conversation that started it ends.

**Add Turf to your agent and accept its license:**

```bash
npx add-mcp@2 @turfbuild/turf-mcp-server --name turf -g
# the first start downloads Turf: about a minute
npx -y @turfbuild/turf-mcp-server license accept
```

The first line registers Turf's MCP server with the agents on your machine (Claude Code,
Claude Desktop, Cursor, Codex, Gemini CLI, VS Code) and lets you pick. It needs Node 18 or
later, on macOS or Linux, arm64 or x64. In Claude Code and Claude Desktop, Turf runs on your
Claude subscription, no model API key.

From release 1.5 Turf is proprietary software under the
[Turf Community Edition License](https://turf.build/license/v1/), and no Turf binary does
any work until its terms are accepted. The second line accepts them and records it in
`~/.turf/license.json`, which the MCP server and the engine read: no restart is needed.
`TURF_ACCEPT_EULA=yes` in a process's environment accepts for that process instead (CI,
containers), but it does not reach the Homebrew service from your shell. Every way to accept:
https://turf.build/docs/start/install/#accept-the-license.

The engine outlives your agent. Two commands manage it:

```bash
npx -y @turfbuild/turf-mcp-server engine status
npx -y @turfbuild/turf-mcp-server engine stop
```

**The Turf CLI comes with Homebrew**, or with the
[install script](https://turf.build/docs/start/install/). Two examples configure the CLI itself
and need it:
[`integrations/turf-cli`](integrations/turf-cli/) and
[`integrations/scalr/chat`](integrations/scalr/chat/). So does every `turf -C <dir> up` line in
the other READMEs, which is the CLI's way to run what `/turf:up <dir>` runs from your agent.

```bash
brew install restatedev/tap/restate-server turfbuild/tap/turf
turf license accept
npx add-mcp@2 "$(command -v turf-mcp-server)" --name turf -g
brew services start turf        # optional: the engine at every login
```

With Homebrew the engine commands are `turf-mcp-server engine status` and
`turf-mcp-server engine stop`. The service is the same engine, started at login, and it takes
over one a server started.

**Run an example** from your agent — in Claude Code, opened at this repo's root — or from the
Turf CLI, which brings its own model and needs an API key:

```
/turf:up terraform/kubernetes/kind-crd    # Claude Code
turf -C terraform/kubernetes/kind-crd up        # the Turf CLI
```

The MCP tools are Terraform's commands. `init` registers an example's directory and
installs its modules and providers, `open` binds its state, and `up` starts a
convergence, which runs in **rounds**. Each round stops twice: at its plan gate, where
`plan` plans it (`refresh: false`, and on an `up`'s round `replace`, are its options),
and at its approval point, with its plan as a resource (`plan.uri`, OpenTofu's JSON
plan, exactly as `tofu show -json` prints it; `show` reads it). `apply` with that plan's
`plan.digest` approves it: it applies the round and stops at the next round's plan gate,
until the configuration has converged. `apply` with `decline` declines the plan. A call
that returns `planning` or `applying` (`ended: false`) reached the server's deadline:
call the same tool again with only the `convergence_id` (the result's `next` names the
call). `destroy` tears down the same way. A value known only after an apply, such as a
new cluster's endpoint, defers whatever reads it to the next round. That is how several
examples here go from nothing to a running stack in one convergence. `up` with
`plan_only` makes the run plan-only: its `plan` ends it `planned` and keeps the plan as
a planfile, which `apply` can apply later, from another server if you like.

**A remote engine.** `TURF_RESTATE_URL` points the CLI or the server at an engine
running elsewhere, such as in a cluster ([turfbuild/turf-kagent](https://github.com/turfbuild/turf-kagent)),
instead of the local engine.

**What the providers see.** Provider plugins run inside the engine, not in your shell or
your agent's session. Credentials in their usual files work with nothing set: the default
profile in `~/.aws/config`, `~/.kube/config`, gcloud's application-default credentials, the
`az` login. Provider arguments in the HCL (`profile`, `config_path`) win over everything below.

- **A variable a provider needs:** name it in the agent's server entry. Two lines in its
  `env`, the variable and `TURF_PROVIDER_ENV` naming it, then restart the agent:

  ```json
  "env": {
    "AWS_PROFILE": "prod",
    "TURF_PROVIDER_ENV": "AWS_PROFILE"
  }
  ```

  The server sends the variables you name, with their values, when a run starts, to
  whichever engine it uses. `PATH` and the engine's own variables are never sent. With the
  Turf CLI the list goes in the shell: `TURF_PROVIDER_ENV=AWS_PROFILE turf -C <dir> up`.
- **A configuration's own settings** (a profile or a kubeconfig path that belongs to that
  directory, the tools its providers run): when [mise](https://mise.jdx.dev) is installed,
  each configuration's providers also get what `mise env` prints in its directory, from a
  committed `mise.toml` and an untracked `mise.local.toml` beside it, over the variables you
  named. Run `mise trust` in the directory once. `TURF_MISE=off` turns this off: in the server
  entry's `env` (reconnect the agent, then stop the engine, so the next call starts it with
  the setting), or in `turf.env` for the service.
- **What the engine itself needs** (a proxy, a `PATH` with extra tools): an engine the server
  started has a small fixed environment (your home directory, the `TURF_*` settings, and a
  `PATH` of Homebrew's and the system's directories). For more, run the Homebrew service: it
  has launchd's environment, with Homebrew's `PATH`, plus what `~/.homebrew/services/turf.env`
  sets (`KEY=value` lines; run `brew services restart turf` after editing it).
- **The state backend's credentials and `TF_VAR_*` variables** come from the session:
  the environment you started the CLI or the MCP client in, or the `env` of the agent's
  server entry.

**Where providers come from.** The registry, unless OpenTofu's CLI configuration says
otherwise: the engine and the server read it as `tofu` does, from `~/.tofurc` (with
`~/.terraform.d/*.tfrc`) or the one file `TF_CLI_CONFIG_FILE` names. A
`provider_installation` block there serves providers from a mirror:

```hcl
# ~/.tofurc
provider_installation {
  filesystem_mirror {
    path    = "/Users/you/provider-mirror"   # absolute: the engine has no working directory of yours
    include = ["registry.opentofu.org/hashicorp/*"]
  }
  direct {
    exclude = ["registry.opentofu.org/hashicorp/*"]
  }
}
```

The engine and the server each read it once, at start, and must find the same block,
since the engine checks what `init` locked. So after an edit, stop the engine (`engine stop`
above, and the next call starts it again; `brew services restart turf` for the service)
and restart your agent's connection to the server. `TF_CLI_CONFIG_FILE` in the agent's
server entry works too (and in `turf.env`, for the service), but it replaces your whole CLI
configuration for those two processes, `tofu login` credentials included. A configuration
in error, such as a file that does not parse or a mirror without its `path`, stops the
engine and the server at start, where `tofu` would warn and carry on: `engine status` and
`~/.turf/engine/supervisor.log` say why (for the service, `brew services list` shows it in
error, and its log says why). This needs a Turf release later than 1.0.1, which
reads the file for registry credentials alone.

**A provider you are building.** `dev_overrides` points Turf at a local build, as it
does `tofu`. Say you are changing [kubewait](https://github.com/turfbuild/terraform-provider-kubewait)
and trying it on [`kubernetes/node-maintenance`](terraform/kubernetes/node-maintenance/):

```sh
cd ~/src/terraform-provider-kubewait && make build   # ./terraform-provider-kubewait
```

```hcl
# ~/.tofurc
provider_installation {
  dev_overrides {
    # The address as the configuration spells it. node-maintenance names the
    # host; a bare "turfbuild/kubewait" means registry.opentofu.org.
    "registry.terraform.io/turfbuild/kubewait" = "/Users/you/src/terraform-provider-kubewait"
  }
  direct {}
}
```

Restart both, as above. `init` installs and locks the published version, as `tofu init`
does, and its entry for the provider warns that the override is in effect. Every plan
and apply then launches your build instead, unversioned and unchecked against the lock
file. After each rebuild, stop the engine (or run `brew services restart turf`): it keeps
a provider it has started. Remove the entry when you are done, and restart both. The lock file still holds the
published version, so there is nothing to undo, unlike kubewait's own `make mirror`,
which serves each rebuild as a new checksum the lock file must record.

Each example's README says what else it needs.

## Terraform examples

Each `terraform/<...>` directory is a self-contained, ordinary Terraform configuration —
plain `.tf` files. Drive it from your agent (`/turf:up <dir>` in Claude Code, or the
MCP tools: `init` against the directory, then `up`, `plan` and `apply`) or with the Turf CLI (`turf -C <dir> up`),
as [Running the examples](#running-the-examples) describes. See each example's
`README.md` for prerequisites, usage, and cleanup. An example may carry a
`*.turf.hcl` file beside its `.tf`: Turf actions — steps the agent driving Turf
performs, a check, a notice or a question for the user — that tofu and terraform
ignore and Turf lays over the configuration at every plan.

| Example                        | Providers                     | Local? | Notes                                              |
|--------------------------------|-------------------------------|--------|----------------------------------------------------|
| `kubernetes/kind-crd`          | tehcyx/kind, hashicorp/kubernetes | ✅ | CRD-then-CR convergence in one run                 |
| `kubernetes/kind-helm`         | tehcyx/kind, hashicorp/helm (v3+) | ✅ | Helm release on a local kind cluster               |
| `kubernetes/hpa-walkthrough`   | hashicorp/kubernetes          | ⎈ | HPA walkthrough — `ignore_changes` on replicas     |
| `kubernetes/node-maintenance`  | hashicorp/kubernetes, hashicorp/local, turfbuild/kubewait | ⎈ | nodes in maintenance as a set, every step of the runbook an action — cordon, drain, confirm, repair, re-certify, uncordon; Terraform 1.16+ runs the kubectl half, Turf the whole runbook |
| `kubernetes/in-cluster`        | hashicorp/kubernetes          | ⎈ | a namespace, a ConfigMap and a Job through a local module, from the pod's own service account, with a turf action that waits for the Job; runs from the [examples image](#configuration-images) or [package](#configuration-packages), and published as an image of its own |
| `aws/lambda-fleet`             | hashicorp/aws                 | ☁️ AWS | fleet of Lambdas patched in place (`count`), a public URL each, with a turf action that fetches every one; runs from the [examples image](#configuration-images) or [package](#configuration-packages) |
| `azure/avm-resourcegroup`      | hashicorp/azurerm + AVM module | ☁️ Azure | multi-instance keyed modules (`for_each`/`count`) |
| `gcp/gke-demo`                 | hashicorp/google              | ☁️ GCP | GKE Autopilot + custom VPC                         |
| `language/actions`             | hashicorp/tfcoremock, hashicorp/local | ✅ | Terraform Actions (gating invokes)          |
| `language/two-phase`           | hashicorp/tfcoremock          | ✅ | staged-then-commit via actions (advanced)          |
| `language/replace-ordering`    | hashicorp/random              | ✅ | replace teardown ordering + infectious CBD         |
| `language/environments`        | hashicorp/random, hashicorp/tfcoremock | ✅ | one configuration, a workspace per environment, promotion with a gate |
| `modules/podinfo`              | hashicorp/helm (v3+)          | — | podinfo as a child module, to call at a pinned ref  |

✅ = credential-free / local. ☁️ = needs a cloud account. ⎈ = needs an existing
Kubernetes cluster + kubeconfig.

## Configuration images

Configurations can also ship as a versioned OCI image: files at the root of an
otherwise empty image. Mounted read-only where Turf runs (a
Kubernetes [image volume](https://kubernetes.io/docs/tasks/configure-pod-container/image-volumes/),
as [turfbuild/turf-kagent](https://github.com/turfbuild/turf-kagent) does), it is exactly what was tagged, and
nothing needs to be shared between the pods that read it.

**The examples image is this whole repository.** Pushing a tag `vX.Y.Z` publishes it as
`ghcr.io/turfbuild/turf-examples:X.Y.Z`, for linux/amd64 and linux/arm64
(`.github/workflows/examples-image.yml`). Mount it and give Turf a path inside it:

```sh
git tag -s v1.0.0 -m "turf-examples 1.0.0"
git push origin v1.0.0
# → ghcr.io/turfbuild/turf-examples:1.0.0
# mounted at /turf/examples: init({ path: "/turf/examples/terraform/aws/lambda-fleet" })
```

One configuration can also be published alone: a tag `terraform/<path>/vX.Y.Z` publishes
`terraform/<path>` as `ghcr.io/turfbuild/turf-examples/<path, slashes as dashes>:X.Y.Z`
(`.github/workflows/configuration-image.yml`), as `kubernetes-in-cluster` is.

Not every directory in the examples image runs from it. A configuration runs from a
read-only mount when it:

- **writes nothing beside itself at plan time** (no `archive_file` or `local_file`
  under `path.module`; `aws/lambda-fleet` commits its package for this reason);
- **declares no backend**, so whoever runs it names one when it opens a workspace,
  and it must be a remote one, since nothing can write a statefile beside a
  read-only configuration;
- **commits its lock file** (`.terraform.lock.hcl`, with a `!` exception in
  `.gitignore`), complete for every platform it runs on, since nothing can write it
  where the image is mounted:

  ```sh
  tofu -chdir=terraform/kubernetes/in-cluster providers lock \
    -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_arm64 -platform=darwin_amd64
  ```

Today that is `aws/lambda-fleet`, `kubernetes/in-cluster` and
`use-cases/datacenter/aicr-workload-cluster`; another example joins by committing its lock
file.

Turf plans a read-only configuration: the engine installs modules under a data
directory of its own (its per-user cache, or the one `turf-engine --data-dir` names;
one directory per workspace), and the server's own `init` install goes under its
`TF_DATA_DIR`. Pin an image by digest in production; the workflow's summary prints
it.

Each image is signed with cosign, keyless, by the workflow that built it. Verify one
before you mount it (images published before the signing step carry no signature):

```sh
cosign verify ghcr.io/turfbuild/turf-examples:<version> \
  --certificate-identity-regexp '^https://github.com/turfbuild/turf-examples/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

The first publish of a new name creates a **private** package on GHCR: make it
public once in the package's settings (the organization must allow public packages),
or give the pods that mount it an `imagePullSecrets` entry.

## Configuration packages

From Turf 1.6, a configuration can also be named by reference, with nothing mounted:
`init` takes an `oci://` source, and the server and every engine fetch the configuration
for themselves, each into its own cache. What they fetch is an OpenTofu module package,
the artifact `tofu init -from-module=oci://…` reads: an OCI manifest of artifact type
`application/vnd.opentofu.modulepkg` with one `archive/zip` layer, whose root is the
package root.

**The examples package is this whole repository too.** The tag `vX.Y.Z` that publishes
the image also publishes `ghcr.io/turfbuild/turf-examples/package:X.Y.Z`: the image's
files, zipped (`Containerfile.dockerignore` applies to both), pushed with
[oras](https://oras.land) and signed like the image. A tag holds one manifest, so the
package has a repository of its own. By hand, from a directory holding the files:

```sh
zip -r ../module-package.zip . && cd ..
oras push --artifact-type=application/vnd.opentofu.modulepkg \
  ghcr.io/turfbuild/turf-examples/package:X.Y.Z module-package.zip:archive/zip
```

An agent names a configuration by its directory inside the package:

```
init({ source: "oci://ghcr.io/turfbuild/turf-examples/package//terraform/aws/lambda-fleet?tag=X.Y.Z" })
```

`init` resolves the tag to a digest once and reports the digest it pinned; the server
and every engine replica fetch that digest, not the tag. `?digest=sha256:…` in place of
`?tag=` names it exactly; the workflow's summary prints both. Turf keeps the whole
package as published, so the configuration's `.terraform.lock.hcl` comes with it and a
root may call `../../modules/x` inside the package. (`tofu init -from-module` copies the
one directory instead, without its dotfiles, the lock file among them.)

One package serves every configuration in it, each through its `//<directory>`, so a
configuration published alone (`configuration-image.yml`) gets an image and no package
of its own.

The rules are those of a read-only mount, [above](#configuration-images): the lock file
committed, complete for every platform the engine runs on; no backend declared, so
state lives in the backend the workspace names; nothing written beside the
configuration at plan time. The same two examples meet them.

**The engine and the server fetch only from repositories they are given.** The engine's
`--config-sources` (`TURF_ENGINE_CONFIG_SOURCES`) and the server's (`TURF_CONFIG_SOURCES`)
take repository prefixes separated by commas, such as `ghcr.io/turfbuild/turf-examples`,
which admits this package's repository, or `*` for any. Unset, they refuse every source,
except for an engine the server starts on demand on your machine, which admits any. A
configuration runs its providers with the engine's credentials, so the list is the
operator's to name.

**Credentials.** A public package, as this one is, needs none. For a private one, the
server and every engine need registry credentials: `oci_credentials` blocks in
OpenTofu's CLI configuration, or a Docker-style `config.json` (at `~/.docker/config.json`,
or named by `docker_style_config_files` in an `oci_default_credentials` block).
`TF_TOKEN_*` and `DOCKER_CONFIG` do not apply. As with an image, the first publish
creates a private package on GHCR, to be made public once.

Verify the package's signature before you name it:

```sh
cosign verify ghcr.io/turfbuild/turf-examples/package:<version> \
  --certificate-identity-regexp '^https://github.com/turfbuild/turf-examples/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

**Image or package.** With a package, a new version is `init` with the new tag, then
`open` again for each workspace; nothing restarts. With an image, a new version is a
new mount, which rolls the pods. Choose the image when the engine cannot reach a
registry at run time, or in an air gap where images are mirrored for the nodes: the
kubelet pulls the image, and Turf only reads files.

## Use cases

The `use-cases/` tree holds end-to-end stacks for a particular domain: an ordinary
Terraform configuration that composes several local modules under `modules/`, rather
than a single-idea example. Drive them the same way (`/turf:up <dir>`, or `turf -C <dir> up`).

| Example                  | Providers                                | Local? | Notes                                                        |
|--------------------------|------------------------------------------|--------|--------------------------------------------------------------|
| `datacenter/ngc-stack`   | tehcyx/kind, hashicorp/helm (v3+), hashicorp/null | ✅ | NVIDIA NGC operators on a GPU-less cluster — four charts, four modules, zero credentials |
| `datacenter/aicr-stack`  | tehcyx/kind, hashicorp/helm (v3+), built-in `terraform_data` | ✅ | The same idea generated rather than written — 16 releases, 18 `depends_on` edges, from one NVIDIA AICR recipe |
| `datacenter/aicr-workload-cluster` | hashicorp/helm (v3+), built-in `terraform_data` | ⎈ | The AICR bundle installed on a cluster that already exists, named by a variable, its kubeconfig a file where the engine runs; a turf action asks a person before the GPU Operator; runs from the [examples image](#configuration-images) |
| `datacenter/aicr-eks-certification` | hashicorp/aws, hashicorp/kubernetes, hashicorp/helm (v3+) | 📐 | Target-state spec: a real GPU cluster, its stack and its NVCRE certification as one graph; the waits are a specified action |
| `datacenter/ansible-k3s` | hashicorp/aws, ansible/ansible, hashicorp/kubernetes | ☁️ AWS | Hosts by Terraform, k3s by Ansible, a custom resource by Terraform again — one graph, three rounds on Turf |
| `datacenter/slinky-stack` | tehcyx/kind, hashicorp/helm (v3+), turfbuild/kubewait | ✅ | A Slurm cluster in a "Run:ai project" with KAI Scheduler as the open Run:ai — `srun` works, the GPU partition pends; two rounds on Turf |
| `products/data-lake-installer` | hashicorp/aws | ✅ plan | A product's installer: a data lake reference architecture that plans with no credentials, with the installer's own steps as Turf actions |
| `guardrails`             | tehcyx/kind, hashicorp/helm (v3+), hashicorp/random | ✅ | Scan every provider before it runs, pin the workload to a commit, check every plan against policy — and make two of those a step of the apply |

The NGC stack is worth reading for what it proves about NVIDIA's operators: the
GPU Operator and the NIM Operator both install and reach a healthy state with no
NVIDIA GPU and **no NGC API key**, and both then wait on the same Node Feature
Discovery label (`feature.node.kubernetes.io/pci-10de.present`). Only NIM *model*
content needs a credential. See
[`use-cases/datacenter/ngc-stack/README.md`](use-cases/datacenter/ngc-stack/README.md).

The AICR stack is the same subject one order of magnitude up, and nothing in it
was written by hand: a recipe from [NVIDIA AI Cluster Runtime](https://github.com/NVIDIA/aicr)
is generated into sixteen module calls whose `depends_on` edges are the recipe's
own `dependencyRefs`. AICR is explicit that it does not provision clusters, so
every renderer it ships treats the cluster as a precondition — and of those
renderers only Flux carries the full graph; Argo CD and Helmfile flatten it to
barriers. Terraform is the one consumer that can hold the graph *and* create the
cluster underneath it. See
[`use-cases/datacenter/aicr-stack/README.md`](use-cases/datacenter/aicr-stack/README.md).

The Ansible k3s stack is the datacenter cascade with every hand-off inside the
graph: the inventory is a value built from the hosts' outputs, one
`ansible_playbook_run` action installs k3s across them, the playbook fetches the
kubeconfig back to a file that a data source reads, and the `kubernetes`
provider is configured from it. Teardown runs back through the same seam, with
the cluster objects deleted through its API before the hosts and the network.
Turf converges it in one command; plain Terraform needs targeted applies. See
[`use-cases/datacenter/ansible-k3s/README.md`](use-cases/datacenter/ansible-k3s/README.md).

The Slinky stack is NVIDIA's Run:ai tutorial for Slurm, eight imperative steps
across helm, kubectl and the `runai` CLI, as one configuration on a GPU-less kind
cluster: cert-manager, the GPU Operator, KAI Scheduler (the scheduler inside
Run:ai, open-sourced) with the Run:ai project written as a queue, SchedMD's
Slinky operator, and a Slurm cluster whose pods KAI schedules. The tutorial's
`kubectl patch` of a Helm-owned object becomes values. Two releases have nothing
for helm's wait to wait on, KAI because it is operator-shaped and Slurm because
its chart renders only custom resources, so the waits that mean something are
`kubewait_condition` actions: on KAI's own readiness, on Slurm's own count of
IDLE nodes, and on the pods draining before the operator goes. `srun -N2` runs
across both workers; `srun --gres=gpu:1` gets the tutorial's own rejection. See
[`use-cases/datacenter/slinky-stack/README.md`](use-cases/datacenter/slinky-stack/README.md).

📐 = a **spec**: it validates and its mocked `terraform test` suite passes, but
it has never run end to end. Turf supports what it uses except forwarding
`timeouts {}`, which is not verified, and nothing in it has run against a real
cluster. The EKS certification example is one. It takes the Terraform AICR's own UAT uses for
EKS test clusters (ported from `mchmarny/cluster`), the same AICR stack, and an
NVCRE certification of the GPU pools, and writes them as one configuration.
The waits that live in CI shell today become a Terraform action
(`kubewait_condition`, specified in the example), and teardown is the graph in
reverse. See
[`use-cases/datacenter/aicr-eks-certification/README.md`](use-cases/datacenter/aicr-eks-certification/README.md).

## Integrations

### `integrations/kagent/` — Turf in kagent

Moved to its own repository, [turfbuild/turf-kagent](https://github.com/turfbuild/turf-kagent):
Turf with kagent 1.0, the agent in a sandbox, the engine as a Knative service under the Restate
operator, state in Kubernetes Secrets, and a person approving every apply. The agent operates
`terraform/aws/lambda-fleet` from the examples image published from this repository.

### `integrations/turf-cli/` — Turf CLI skill discovery

The standalone [Turf CLI](https://github.com/turfbuild/turf) discovers user skills
from turf-owned locations only — the working dir's `.turf/skills/` and the global
`~/.turf/skills/`. Run the CLI from this directory and it gains a `tagging-policy`
skill, loaded on demand like the server's built-in `skill_*` workflows. See
`integrations/turf-cli/README.md`.

### `integrations/kubernetes-backend/` — Kubernetes state backend

An HCL config that swaps `backend "local"` for `backend "kubernetes"`, so Turf
persists its state in a cluster Secret (`tfstate-<workspace>-demo`) with locking via
a Coordination Lease, rather than a local file. Backend auth comes from the
environment (`KUBE_CONFIG_PATH`, `KUBE_IN_CLUSTER_CONFIG`), independent of the
`kubernetes` provider's own auth. Needs an existing cluster and a `turf-state`
namespace. For the in-cluster (turf-in-a-pod) RBAC that this backend requires when
Turf runs *inside* the cluster, see [turfbuild/turf-kagent](https://github.com/turfbuild/turf-kagent). See
`integrations/kubernetes-backend/README.md`.

### `integrations/scalr/` — Turf tailored for Scalr

Turf as the engine, [Scalr](https://scalr.io) as the control plane: Turf plans and
applies locally while Scalr holds the variables and enforces policy. A `setup/` config
provisions the Scalr side as code with the `scalr` provider (environment, a
**state-storage-only** workspace, a `region` variable, a published registry module, and
an OPA `scalr_policy_group` sourced from this repo). The headline demo, `chat/`,
**composes Scalr's normally remote-only features in a local session**: via a
`turf.yaml` `mcps:` overlay the agent talks to the Scalr and OPA MCP servers, pulling
the workspace variable into the registry module and gating plan-approval on the OPA
policy — governance in the local loop, not a remote run. A `scalr` skill under `.turf/`
teaches the Turf agent these conventions. See `integrations/scalr/README.md`.

### [`turfbuild/turf-agentic-workflows`](https://github.com/turfbuild/turf-agentic-workflows) — Turf in CI/CD on GitHub Agentic Workflows

A repository of its own, since it is a working setup rather than a configuration to
copy: the `aws/lambda-fleet` example delivered by an agent in
[GitHub Agentic Workflows](https://github.github.com/gh-aw/), with no person in the loop
after the merge. Turf's engine and MCP server start on the runner; the agent drives them
from gh-aw's sandbox, under rules the repository keeps in `policy/`. On a pull request the
agent checks the providers against GitHub's Advisory Database (through the GitHub MCP
Server), plans, and posts the plan with its approval verdict. On merge it applies to
staging, performs a `verify` Turf action that fetches every function URL, and compares the
applied plan with the one reviewed; production follows under a stricter rule. GitHub
Environments carry each environment's variables, AWS role and rule. Its pull requests are
the demo: [#4](https://github.com/turfbuild/turf-agentic-workflows/pull/4) rolls a change
out to both environments, [#5](https://github.com/turfbuild/turf-agentic-workflows/pull/5)
is refused at review (a rename that replaces the shared role), and
[#6](https://github.com/turfbuild/turf-agentic-workflows/pull/6) is refused before anything
is planned (a provider with a high-severity advisory).

## Community

Questions, ideas, or something you built with these examples: [Discord](https://turf.build/discord/).
A broken example is an [issue here](https://github.com/turfbuild/turf-examples/issues); a bug in
Turf itself goes to [turfbuild/turf](https://github.com/turfbuild/turf/issues). Release notes by
email: [the newsletter](https://turf.build/newsletter/). Everything else: https://turf.build/community/.

## License

The examples in this repository: Mozilla Public License 2.0. See [LICENSE](./LICENSE).

Turf itself, which runs them, is not covered by that license: from release 1.5 it is
proprietary software under the [Turf Community Edition License 1.0](https://turf.build/license/v1/),
free for individuals, education and small businesses within the Community limits.
Government and larger organizations need a [commercial license](https://turf.build/licensing/).
