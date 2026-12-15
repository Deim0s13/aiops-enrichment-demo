# Laptop setup

This guide covers everything on the operator's laptop that must be in place before a demo environment is requested (milestone M0, extended since for the knowledge loop). It is written for macOS with Podman. Linux differences are noted where they matter.

At the end, `00_preflight.yml` passes against your own Vault with the cluster checks skipped.

| Step | What you end up with | Plan task |
|---|---|---|
| 1 | Tools installed and a Podman machine running | M0.4 |
| 2 | Vault running, initialised and configured | M0.5 |
| 3 | Your entitlements, ServiceNow credentials and GitHub tokens in Vault, and optionally the knowledge bot | M0.1 to M0.3, M4.11 |
| 4 | The execution environment built | M0.7 |
| 5 | Preflight passing | M0.6 |

## Before you start

Gather these. Each is your own and is never shared.

- **OpenShift pull secret** from console.redhat.com, under OpenShift > Downloads, saved as a file.
- **AAP subscription manifest** (a .zip) from the Red Hat Customer Portal subscription allocations page, allocated to a subscription you are entitled to use for demos.
- **Automation Hub offline token** from console.redhat.com, under Ansible Automation Platform > Automation Hub > Connect to Hub. Offline tokens expire after 30 days without use.
- **registry.redhat.io credentials.** A registry service account from access.redhat.com/terms-based-registry is better than your personal login, because it can be revoked on its own.
- **ServiceNow PDI** from developer.servicenow.com: the instance URL and the admin password.

## 1 Install the tools

Skip anything you already have.

```bash
brew install podman
podman machine init --cpus 4 --memory 8192    # only if you have no machine yet
podman machine start

# Red Hat registries: execution environment base image and the UBI-based Vault image.
# Use your registry service account for both.
podman login registry.redhat.io
podman login registry.connect.redhat.com

# ansible-core does not yet support Python 3.15, Homebrew's current python3, so pin 3.14
brew install python@3.14
python3.14 -m venv ~/.venvs/aiops-demo
source ~/.venvs/aiops-demo/bin/activate
pip install ansible-core ansible-navigator ansible-builder pre-commit hvac

cd ~/Projects/aiops-enrichment-demo
ansible-galaxy collection install -r collections/requirements-laptop.yml
pre-commit install
```

## 2 Start Vault

`00_secrets.yml` runs Vault Community Edition, using HashiCorp's UBI-based image from Red Hat's partner registry, in a Podman container, with storage on a persistent volume and the API published on `127.0.0.1:8200` only. It runs directly with `ansible-playbook`, not inside the execution environment, because it manages a container on your laptop.

```bash
ansible-playbook playbooks/00_secrets.yml
```

The first run initialises Vault and writes two files to `~/.config/aiops-demo/`, both readable only by you:

| File | Contents | What to do |
|---|---|---|
| `vault-init.json` | Unseal key and root token | Copy both into your password manager, then delete the file |
| `approle.env` | Read-only AppRole credentials for the build, one per secret group | Keep it. Run `source ~/.config/aiops-demo/approle.env` before using `ansible-navigator` |

```bash
cat ~/.config/aiops-demo/vault-init.json    # copy into your password manager
rm ~/.config/aiops-demo/vault-init.json
```

The Vault UI is at http://127.0.0.1:8200/ui if you prefer it to the commands below.

## 3 Load your secrets

Secrets are entered through the `vault` CLI inside the container, reading values from standard input, so they never appear on a command line or in your shell history. Paste each command exactly as written. A command that starts with `read -rs` then waits silently for one secret: paste it there and press Enter. The secret never goes into the command itself, and `-` in `key=-` stays, because it tells Vault to read the value from that input. Set the root token for this session only:

```bash
read -rs VAULT_TOKEN && export VAULT_TOKEN            # paste the root token, then Enter
v() { podman exec -i -e VAULT_TOKEN aiops-demo-vault vault "$@"; }
```

**Entitlements.** Run each command on its own, not pasted together. The first creates the entry with `put`, which **replaces everything already in it**, so run it only when setting up from scratch. The others add or change one value each with `patch` and leave the rest alone: to update one value later (a new manifest, a regenerated token), run only its command.

The manifest command loads the most recently downloaded `manifest_*.zip`, so an older manifest left in Downloads is never picked up by mistake. Before you export a manifest, check in the Customer Portal that its subscription allocation holds the subscription you expect, with the end date you expect: phase 03 reports the name and expiry of what it attached.

First time only:

```bash
v kv put -mount=aiops-demo entitlements pull_secret=- < ~/Downloads/pull-secret.txt
```

The manifest:

```bash
ls -t ~/Downloads/manifest_*.zip | head -1 | xargs base64 -i | v kv patch -mount=aiops-demo entitlements aap_manifest_b64=-
```

The Automation Hub offline token, from console.redhat.com/ansible/automation-hub/token. Nothing shows as you paste it:

```bash
printf 'Automation Hub token: ' && read -rs T && echo && printf %s "$T" | v kv patch -mount=aiops-demo entitlements automation_hub_token=- ; unset T
```

The registry service account's username, from access.redhat.com/terms-based-registry. It looks like `12345678|name`:

```bash
printf 'Registry username: ' && read -r T && printf %s "$T" | v kv patch -mount=aiops-demo entitlements registry_username=- ; unset T
```

The same service account's token. Nothing shows as you paste it:

```bash
printf 'Registry token: ' && read -rs T && echo && printf %s "$T" | v kv patch -mount=aiops-demo entitlements registry_password=- ; unset T
```

**ServiceNow.** Run each command on its own. Each prints a prompt and waits; nothing shows as you paste the password. They use `patch`, so the first time you set up, run `v kv put -mount=aiops-demo servicenow instance_url=placeholder` once first, to create the entry. To change one value later, such as a new PDI or a reset password, run only its command.

The instance address, such as `https://dev123456.service-now.com`, with no trailing slash:

```bash
printf 'Instance URL: ' && read -r T && printf %s "$T" | v kv patch -mount=aiops-demo servicenow instance_url=- ; unset T
```

The admin user name, usually `admin`:

```bash
printf 'Admin user name: ' && read -r T && printf %s "$T" | v kv patch -mount=aiops-demo servicenow admin_username=- ; unset T
```

The admin password:

```bash
printf 'Admin password: ' && read -rs T && echo && printf %s "$T" | v kv patch -mount=aiops-demo servicenow admin_password=- ; unset T
```

**Let `admin` use the API (newer PDIs).** ServiceNow's basic authentication restriction refuses API logins with a user name and password from interactive accounts unless they hold the `snc_basic_auth_api_access` role, even when the same password works in the browser: preflight then reports that ServiceNow did not accept the credentials. The kit's own service identities are web-service-only accounts, which the restriction allows; only `admin`, which the build uses to set the PDI up, needs the role. In the PDI, once per instance:

1. Click your avatar (top right) > **Elevate role**, tick **security_admin** and click **Update**.
2. Open **All** > **User Administration** > **Users**, then `admin`. In the **Roles** tab, click **Edit**, add `snc_basic_auth_api_access` and click **Save**.

If the role cannot be added there, open **All** > **Basic Auth Restriction**, set the decision for `admin` to **Maintain current login** and run it: that grants the same role. This keeps a password login for the build's administrator on a demo instance; a bank would use OAuth for an administrator's API access.

**Source.** AAP syncs this repository as its project with a token that can read it and nothing else (DD16). The repository is public, so it would sync without one, but the token keeps the kit working from a private fork or copy, and it is how AAP reads a bank's source control. In GitHub, open Settings > Developer settings > Personal access tokens > Fine-grained tokens > Generate new token, and set:

- Token name `aiops-demo-aap`, with an expiry that covers your demo period (90 days, say)
- Resource owner: your account; Repository access: Only select repositories, `aiops-enrichment-demo`
- Repository permissions: Contents, Read-only. GitHub adds Metadata, Read-only, by itself. Nothing else

Copy the token (it starts `github_pat_`), then store it:

```bash
read -rs T && printf %s "$T" | v kv put -mount=aiops-demo source github_token=- ; unset T
```

Preflight checks that the token can read the repository, and tries a harmless write (a branch pointing at a commit that does not exist) to confirm it is refused. GitHub reports what your account may do on the repository, not what the token may do, so trying is the only reliable test. When it expires, create a new one and store it the same way.

### The knowledge bot (optional)

Set this up only if you want scenario S6, the knowledge loop (DD33, DD34). You do not need to repeat anything above: the bot's values go into the `source` secret alongside the GitHub token.

When an engineer resolves an incident with Knowledge ticked, `acme-knowledge-bot` opens a pull request with a resolution drafted from their notes. When a person merges it, the App tells AAP, which refreshes the knowledge index, so the next incident of the same kind can use it. It is a GitHub App: its own identity, permissions on this repository only, and tokens that last an hour. Without it, the kit builds as before and S6 is skipped.

**Create the App in GitHub.**

1. Open Settings > Developer settings > GitHub Apps > **New GitHub App**, and set:
   - GitHub App name `acme-knowledge-bot` (names are unique across GitHub, so add a suffix if it is taken)
   - Homepage URL: this repository's address
   - Webhook: tick **Active**, with Webhook URL `https://example.invalid` and no secret. Phase 07 replaces both with the AAP event stream's address and a generated secret, on every build
   - Repository permissions: **Contents**, Read and write; **Pull requests**, Read and write. GitHub adds Metadata, Read-only, by itself. Nothing else
   - Subscribe to events: tick **Push**
   - Where can this GitHub App be installed: **Only on this account**
2. Choose **Create GitHub App**. Note the **App ID** at the top of the App's page (a number such as `1234567`), then under Private keys choose **Generate a private key**: a `.pem` file downloads.
3. Choose **Install App** in the left menu, install it on your account, and choose **Only select repositories**, `aiops-enrichment-demo`.

**Store the App ID and private key in Vault.** Vault must be unsealed, with the root token in `VAULT_TOKEN` and the `v` function defined, as at the start of this step. Run each command on its own, not pasted together.

The App ID. The command prints a prompt, then waits: type or paste the App ID and press Enter.

```bash
printf 'App ID: ' && read -r T && printf %s "$T" | v kv patch -mount=aiops-demo source github_app_id=- ; unset T
```

The private key. This loads the newest `.pem` file in Downloads, and needs nothing typed:

```bash
ls -t ~/Downloads/*.private-key.pem | head -1 | xargs cat | v kv patch -mount=aiops-demo source github_app_private_key=-
```

Check both, without showing the key. You should see the App ID, then the key's first line, which starts with `-----BEGIN` and names a private key:

```bash
v kv get -mount=aiops-demo -field=github_app_id source && v kv get -mount=aiops-demo -field=github_app_private_key source | head -1
```

Then delete the `.pem` file from Downloads: the key now lives only in Vault.

**If you created the App before the index refresh** (with Webhook unticked), change two settings. In GitHub, open Settings > Developer settings > GitHub Apps > `acme-knowledge-bot` > **Edit**:

1. On the **General** page, under Webhook: tick **Active**, set Webhook URL to `https://example.invalid`, leave the secret empty, and click **Save changes**.
2. On the **Permissions & events** page, under Subscribe to events: tick **Push**, and click **Save changes**.

Phase 07 points the webhook at AAP. Its report says if the App is not subscribed to push events.

**The reset token**, so `reset.yml` can remove the knowledge loop's resolutions from `main` for a clean demo (DD34). It acts as you, and you are on `main`'s bypass list; the bot is not, so the bot still cannot publish. In GitHub, open Settings > Developer settings > Personal access tokens > Fine-grained tokens > **Generate new token**, and set:

- Token name `aiops-demo-reset`, with an expiry that covers your demo period
- Repository access: **Only select repositories**, `aiops-enrichment-demo`
- Repository permissions: **Contents**, Read and write. Nothing else

Then store it. The command prints a prompt and waits; nothing shows as you paste:

```bash
printf 'Reset token: ' && read -rs T && echo && printf %s "$T" | v kv patch -mount=aiops-demo source github_reset_token=- ; unset T
```

**Protect `main`**, so a knowledge article is published only when a person approves it. Do this after you have pushed the kit, including `.github/workflows/knowledge.yml`: the push runs the check once, and GitHub only offers a check as required once it has run. You can see it under the repository's **Actions** tab, as a run of *knowledge*.

1. In the repository, open **Settings**, then in the left sidebar **Rules** > **Rulesets**.
2. Click **New ruleset** > **New branch ruleset**.
3. **Ruleset name**: `protect-main`.
4. **Enforcement status**: change it from *Disabled* to **Active**. A disabled ruleset is saved but does nothing.
5. **Bypass list**: click **Add bypass**, choose **Repository admin**, then **Add selected**. Leave it on *Always allow*, so you can still push the kit's own changes straight to `main`. The bot is not on the list, so it cannot bypass the rules; in a bank, nobody would be.
6. **Target branches**: click **Add target** > **Include default branch**.
7. **Branch rules**: leave **Restrict deletions** and **Block force pushes** ticked, as they are by default, and tick:
   - **Require a pull request before merging**, with **Required approvals** set to `1`. Leave its other options unticked.
   - **Require status checks to pass**. Click **Add checks**, type `Knowledge template check` and select it. Leave **Require branches to be up to date before merging** unticked, or every bot pull request needs updating each time `main` moves.
8. Leave everything else as it is, and click **Create**.

If the check is not offered in step 7, it has not run yet: check the **Actions** tab, then come back and edit the ruleset.

Two things to know:

- GitHub enforces rulesets on public repositories on any plan, so on this repository the approval is a real control. On a private copy owned by a personal account, GitHub saves the ruleset but does not enforce it, and says so in a banner; the demo still works, because the bot never merges, but the approval is then a habit rather than a control. In a bank, GitHub Enterprise enforces it.
- Because you can bypass, GitHub offers you a box to merge without the approval. In the demo, approve the pull request rather than bypass it, so the story holds: a person approved this before it became knowledge.

### The cluster

Skip this for now. The cluster secrets change with every demo environment, so they are loaded as part of each build: see step 3 of [build-guide.md](build-guide.md).

### Check and finish

Check what is stored without showing values, then drop the root token from your session:

```bash
keys() { v kv get -mount=aiops-demo -format=json "$1" | python3 -c 'import sys,json; print(sorted(json.load(sys.stdin)["data"]["data"]))'; }
keys entitlements; keys servicenow; keys source
unset VAULT_TOKEN
```

Once the downloads are in Vault, delete the pull secret and manifest from `~/Downloads`.

## 4 Build the execution environment

The build pulls the AAP 2.7 minimal execution environment image and installs certified collections from Automation Hub. It uses the registry login from step 1.

The Automation Hub token reaches the build as a build argument named on the command line **without a value**. Podman then reads the value from your environment. This matters: `ansible-builder` prints the full `podman build` command before running it, so a token passed as `NAME=value` would appear in your terminal. The token is declared only in the collection download stage, which is not part of the final image.

Run these one line at a time:

```bash
read -rs VAULT_TOKEN && export VAULT_TOKEN
export ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN=$(v kv get -mount=aiops-demo -field=automation_hub_token entitlements)
unset VAULT_TOKEN; echo ${#ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN}
```

The last line prints the token's length, not the token: expect several hundred characters. If it prints `0`, stop and check Vault.

```bash
ansible-builder build -f execution-environment/execution-environment.yml -t localhost/aiops-demo-ee:latest --build-arg ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN
```

That image runs on your laptop, so on Apple silicon it is built for arm64. AAP runs jobs on the cluster's x86_64 node, which cannot start an arm64 image (the job fails with `Exec format error`). Build a second image for the cluster while the token is still set. Podman emulates x86_64 for the build, so it takes noticeably longer:

```bash
ansible-builder build -f execution-environment/execution-environment.yml -t localhost/aiops-demo-ee:amd64 --build-arg ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN --extra-build-cli-args='--platform linux/amd64'
```

`playbooks/07_execution_environment.yml` publishes this one, and checks its architecture before pushing. On an Intel Mac, both builds give amd64 images.

Then remove the token from your session and the intermediate build images, which can record build argument values in their history:

```bash
unset ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN
podman image prune -f
```

Never pass the token as `--build-arg ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN="$ANSIBLE_GALAXY_SERVER_AUTOMATION_HUB_TOKEN"`. That form puts the value in the printed command.

Once it builds, record the collection versions it resolved and pin them in `collections/requirements.yml`:

```bash
podman run --rm localhost/aiops-demo-ee:latest ansible-galaxy collection list
```

## 5 Run preflight

```bash
source ~/.config/aiops-demo/approle.env
ansible-navigator run playbooks/00_preflight.yml -e preflight_include_cluster=false
```

Preflight logs in to Vault with each group's AppRole in turn and reads that group's secrets. It checks that each secret is set and in the right format, then checks that the credentials actually work: registry.redhat.io accepts your registry service account, Red Hat single sign-on accepts your Automation Hub token, and the ServiceNow PDI is awake and accepts the admin password. It revokes each Vault token once the group is read and reports secrets by name only, never by value. Exchanging the Automation Hub token also counts as using it, which resets its 30-day expiry.

Once you have a demo environment and have loaded the cluster secrets, run it without `-e preflight_include_cluster=false`. It then also checks that the cluster API is reachable and accepts the token, and reports the OpenShift version and instance type.

## Day to day

**When you finish a session**, stop Vault. Your secrets stay encrypted on the volume:

```bash
podman stop aiops-demo-vault
```

**To start it again**, or after a laptop restart, run the playbook with your unseal key. It starts the container and unseals Vault, which always starts sealed. Run each command on its own; the second prints a prompt and waits, and nothing shows as you paste:

```bash
podman machine start
```

```bash
printf 'Unseal key: ' && read -rs AIOPS_VAULT_UNSEAL_KEY && echo && export AIOPS_VAULT_UNSEAL_KEY
```

```bash
ansible-playbook playbooks/00_secrets.yml ; unset AIOPS_VAULT_UNSEAL_KEY
```

If `podman machine start` says the machine is already running, skip it.

**For each new demo environment**, issue new AppRole secret IDs at the same time as you load the new cluster token. Secret IDs expire after 7 days, and issuing new ones revokes the previous ones:

```bash
read -rs VAULT_TOKEN && export VAULT_TOKEN
ansible-playbook playbooks/00_secrets.yml -e vault_bootstrap_rotate_secret_id=true
unset VAULT_TOKEN
source ~/.config/aiops-demo/approle.env
```

Then load the cluster secrets and rerun preflight, as described in [build-guide.md](build-guide.md).

Issuing new secret IDs also creates the AppRole and read policy for any secret group added since Vault was set up, such as `source`, so a new group needs no other step once its secret is stored.

## Without Vault

The tested path is Vault. If you cannot run it, the local backend reads an encrypted file instead:

```bash
mkdir -p ~/.config/aiops-demo/local
cp secrets.example.yml ~/.config/aiops-demo/local/secrets.yml
# edit the file, then:
ansible-vault encrypt ~/.config/aiops-demo/local/secrets.yml

ansible-navigator run playbooks/00_preflight.yml \
  -e demo_secrets_backend=local -e preflight_include_cluster=false \
  --eev ~/.config/aiops-demo/local:/runner/aiops-secrets:Z \
  --pae false --ask-vault-pass
```

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `AttributeError: module 'dataclasses' has no attribute '_is_type'` | The virtual environment uses a Python that ansible-core does not support yet, usually after Homebrew upgrades `python3`. Recreate it with Python 3.14, as in step 1 |
| "This run uses verbosity 3" | Secrets are not resolved at `-vvv` and above, because some modules print credentials at that verbosity (see SECURITY.md). Use `-vv` |
| Preflight: "Cannot reach Vault at http://host.containers.internal:8200" | The Vault container is not running (`podman ps`), or the Podman machine is stopped. On Linux, `host.containers.internal` may not reach a port bound to `127.0.0.1`: set `AIOPS_VAULT_ADDR=http://127.0.0.1:8200` and add `--execution-environment-container-options="--net=host"` |
| `ansible-navigator`: "Cannot reach Vault at http://127.0.0.1:8200", while `ansible-playbook playbooks/00_secrets.yml` says Vault is running and unsealed | `AIOPS_VAULT_ADDR` is set to `http://127.0.0.1:8200` in this terminal. Inside the execution environment container, `127.0.0.1` is the container itself, not the laptop. Run `unset AIOPS_VAULT_ADDR` (and remove it from your shell profile, if it is there), then run the phase again. The exception is `playbooks/07_execution_environment.yml`, which runs on the laptop with `ansible-playbook` and uses `127.0.0.1` on purpose |
| "Vault is sealed" | The laptop or Podman machine restarted. Unseal as above |
| "Vault refused the ... AppRole login" or "approle.env has no credentials for ..." | The secret IDs expired or were rotated, or `approle.env` was not sourced in this terminal. Issue new ones as above |
| "The ServiceNow PDI is hibernating" | Sign in at developer.servicenow.com to wake it, and wait until it shows as online. Preflight, phases 04, 07 and 08, `verify.yml` and `reset.yml` all check first. PDIs hibernate after a period without use and are reclaimed if left long enough |
| "ServiceNow did not accept the administrator credentials" | The PDI password changes when an instance is reclaimed or upgraded. Update `aiops-demo/servicenow`. If the instance itself was reclaimed and you have a new one, follow section 15 of the [build guide](build-guide.md), which also rebuilds what the demo needs inside it. On a newer PDI, also check that `admin` holds `snc_basic_auth_api_access` (step 3) |
| "The API presents a certificate signed by a CA that is not publicly trusted" | Load the cluster's CA bundle, as in step 3 of [build-guide.md](build-guide.md) |
| "registry.redhat.io rejected registry_username and registry_password" | The registry service account was deleted or its token regenerated. Check it at access.redhat.com/terms-based-registry and update `aiops-demo/entitlements` |
| "Red Hat single sign-on rejected automation_hub_token" | The offline token expired after 30 days without use. Generate a new one and update it in Vault |
| Execution environment build fails to download collections | The Automation Hub token has expired. Run preflight to confirm, then generate a new one and update it in Vault |
