# infra

The infrastructure behind farcloser's domains and sites, as code. `zones.yaml` declares
every domain the organisation owns and every record set its zone carries; `sites.tf`
declares every site Cloudflare Pages serves. A pull request changes either, and the apply
on `main` makes DNS and Cloudflare match.

Nothing is configured by hand except what no API in this repository's reach offers: the
Cloudflare Pages GitHub App installed on the organisation, the R2 bucket holding the state,
the two environments on this repository, and the accounts and tokens themselves.

## Tools

- [`dnsctl`](https://github.com/farcloser/dnsctl) holds DNS and the registrar: it makes
  deSEC and Gandi match `zones.yaml`. It compares the file with both on every run, keeps
  no state, and plans before it applies. It is a tool directive in `.limen/tools/go.mod`,
  built by the pinned toolchain.
- OpenTofu holds what lives at Cloudflare: the Pages project pulling a site's repository,
  and its custom domain. The `static-site` module is forkcloser/infra's, fetched as the
  archive of one commit; it changes here only when `sites.tf` names another.

```sh
just lint         # the shared limen baseline, plus tofu fmt and validate
just test         # tofu validate without the backend, and dnsctl check on zones.yaml
just plan         # plan-sites, then plan-dns
just apply        # apply-sites, then apply-dns
just plan-sites   # the Cloudflare plan, to .build/tofu.plan
just apply-sites  # apply .build/tofu.plan, and only that
just plan-dns     # what dnsctl would change at deSEC and Gandi
just apply-dns    # make deSEC and Gandi match zones.yaml
just tokens-plan               # how the deSEC tokens differ from what the zones imply
just tokens-apply <directory>  # set them; a new token's secret goes to a file there
just lock         # refresh provider hashes for every platform in the lock file
```

`just lint` and `just test` fetch the module archive and the provider, about 200 MB, on a
clean clone. The `-sites` recipes need the Cloudflare, R2 and passphrase variables below;
the `-dns` recipes need only the deSEC and Gandi tokens.

The Cloudflare provider is pinned twice, in `versions.tf` and in the module, and OpenTofu
refuses two different pins: a bump moves both, with `sites.tf` naming a forkcloser/infra
commit that carries the same version.

Plan and apply read every credential from the environment and nothing from the tree:

| Variable | What |
|----------|------|
| `CLOUDFLARE_ACCOUNT_ID`, `TF_VAR_cloudflare_account_id` | The account that owns the Pages projects and the state bucket. |
| `CLOUDFLARE_API_TOKEN` | Pages on that account, nothing else: Cloudflare Pages Read for a plan, Cloudflare Pages Edit for an apply. |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | An R2 token scoped to the `farcloser-tofu-state` bucket: Object Read only for a plan, which then runs with `-lock=false` since the lock is a write; Object Read & Write for an apply. |
| `TF_VAR_state_passphrase` | The passphrase the state encryption key derives from, at least 16 characters. Every recipe that reaches the backend needs it, `just init` included, since OpenTofu evaluates the encryption block before it opens the bucket. |
| `DESEC_API_TOKEN` | A deSEC token restricted to the zones in the file. |
| `DESEC_CREATE_TOKEN` | A deSEC token whose only right is to create domains. Apply needs it when a zone in the file does not exist yet. |
| `GANDI_PERSONAL_ACCESS_TOKEN` | A Gandi personal access token with domain management. |

Both Cloudflare tokens are account API tokens, owned by the account rather than by whoever
made them; account API tokens verify at `/accounts/<id>/tokens/verify`, never at
`/user/tokens/verify`, which answers "Invalid API Token" for them:

- The bucket and its token come from the R2 page: **R2 → Create bucket**, named
  `farcloser-tofu-state`, default location, no jurisdiction; then **R2 → Overview →
  Account Details → API Tokens → Manage → Create Account API token**, scoped to that
  bucket, which gives the access key id (the token's id) and the secret above.
- `CLOUDFLARE_API_TOKEN` comes from the account's settings, **Account settings → Access
  management → Account API tokens** (the older dashboard's **Manage account → Account API
  tokens**), never from the user's own **API tokens** page, which lists only tokens the
  user owns: start from scratch, Cloudflare Pages Read for `plan`, Cloudflare Pages Edit
  for `production`, nothing else.

The state is ciphertext in the bucket and the plan file is ciphertext on disk; OpenTofu is
set to refuse either unencrypted.

## The workflow

`.github/workflows/infra.yaml` runs on a push to `main` alone. The `plan` job runs in the
`plan` environment, which holds the read-only tokens, admits `main` alone and has no
reviewer, so the plan is printed as soon as `main` moves. The `apply` job runs in
`production`, which holds the write tokens and the deSEC creation token, admits `main` alone,
and waits for the owner's approval, given with the plan's output in view; it plans again
and applies that plan. `just plan` writes `.build/changes`, true when Cloudflare, deSEC or
the registrar would change, and `apply` is skipped when it says false, so a push that
changes nothing, a dependency bump, asks for no approval. Both jobs name the same secrets,
apply one more, the deSEC creation token; the environment decides which value a job gets,
and the repository level holds none.

A pull request runs no plan: a secret a pull request's job can read is one any write
account prints, whatever the token's scope. Pull requests verify the tree with `just lint`
and `just test`.

## zones.yaml

The file is the whole zone: a record set in DNS and not in the file is deleted on apply.
The zones are served by [deSEC](https://desec.io); Gandi is the registrar, which holds the
delegation to deSEC's nameservers and the DNSSEC key published for each zone.

The deSEC tokens the `-dns` recipes use are named in `zones.yaml`, one per role: `plan` may
only read, `apply` writes the zones of the file, `create` only creates a zone.
`tokens-plan` and `tokens-apply` give each the rights its role implies and nothing more,
creating the ones the account lacks; they read `DESEC_ADMIN_TOKEN`, a token that may
manage every other, so it stays on the laptop and in no workflow. The directory given to
`tokens-apply` must be outside every repository: a new token's secret is written there
once, moved where its runs read it, then deleted.

## Adding a site

One block in `sites.tf`:

```hcl
module "example" {
  source = "https://github.com/forkcloser/infra/archive/<commit>.tar.gz//infra-<commit>/modules/static-site"

  account_id = var.cloudflare_account_id
  name       = "website-example"   # the Pages project, and its pages.dev hostname
  owner      = "farcloser"
  repository = "website-example"   # pulled from github.com/farcloser on push
  zone       = "farcloser.world"
  subname    = "example"           # example.farcloser.world
}
```

And one record set in `zones.yaml`, the CNAME to the project's pages.dev hostname,
absolute. Cloudflare appends a suffix to the project's name when that hostname is taken,
so the target is the one reported after the apply by an output in `outputs.tf` over the
module's `pages_hostname`, not the name assumed:

```yaml
      - subname: example
        type: CNAME
        ttl: 3600
        records: ["website-example.pages.dev."]
```

The content repository serves its `site/` directory as committed, production from `main`
and a preview per branch. The Cloudflare Pages App on the organisation must have access to
the repository before the apply: Cloudflare binds the repository to the project at
creation and never again, and a project created before the access existed builds nothing.
The way back is to bump the block's `connection`, which replaces the project and its domain.

## farcloser.world

The zone moved here from Gandi LiveDNS, where it was served signed, through dnsctl's
phases: staged, unsigned, delegated, then signed with deSEC's key. Its record sets are
those Gandi served, with four changes: every TTL is at least 3600, deSEC's floor; the apex,
the wildcard and `host-home` carry the home connection's current address, 76.14.116.244;
CNAME targets inside the zone are written absolute; and `dev` and its GitHub Pages
challenge are left out.

`go`, the vanity import host for farcloser's Go modules, moves from Netlify to the Pages
project `website-go`: the site is declared in `sites.tf`, and its CNAME follows once the
apply reports the project's hostname, the `go_pages_hostname` output.
