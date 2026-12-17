# infra

The infrastructure behind farcloser's domains, as code. `zones.yaml` declares every
domain the organisation owns and every record set its zone carries; a pull request
changes a record, and the apply on `main` makes DNS match.

## zones.yaml

The file is the whole zone: a record set in DNS and not in the file is deleted on apply.
The zones are served by [deSEC](https://desec.io); Gandi is the registrar, which holds the
delegation to deSEC's nameservers and the DNSSEC key published for each zone.

[`dnsctl`](https://github.com/farcloser/dnsctl) applies it: it compares the file with
deSEC and Gandi on every run, keeps no state, and plans before it applies. It is a tool
directive in `.limen/tools/go.mod`, built by the pinned toolchain:

```sh
just check    # validate zones.yaml; no token, no network
just plan     # what apply would change
just apply    # make deSEC and Gandi match the file
just tokens-plan               # how the deSEC tokens differ from what the zones imply
just tokens-apply <directory>  # set them; a new token's secret goes to a file there
```

`plan` and `apply` read their tokens from the environment, as dnsctl's README lists them.
The deSEC tokens they use are named in `zones.yaml`, one per role: `plan` may only read,
`apply` writes the zones of the file, `create` only creates a zone. `tokens-plan` and
`tokens-apply` give each the rights its role implies and nothing more, creating the ones
the account lacks; they read `DESEC_ADMIN_TOKEN`, a token that may manage every other, so
it stays on the laptop and in no workflow. The directory given to `tokens-apply` must be
outside every repository: a new token's secret is written there once, moved where its runs
read it, then deleted.

## farcloser.world

The zone moves here from Gandi LiveDNS, where it was served signed. Its record sets are
those Gandi served, with four changes: every TTL is at least 3600, deSEC's floor; the apex,
the wildcard and `host-home` carry the home connection's current address, 76.14.116.244;
CNAME targets inside the zone are written absolute; and `dev` and its GitHub Pages
challenge are left out. `go` keeps its target on Netlify until its pages are served from
Cloudflare.

The move goes through an unsigned zone, in this order: Gandi's key is withdrawn at the
registrar; once the DS record's TTL has passed, the delegation moves to deSEC; once the old
delegation's TTL has passed (the longer of the registry's and Gandi's own), deSEC's key is
published. Each wait is what keeps a validating resolver from holding a key the zone it
reaches does not sign with. Gandi's copy of the zone has to keep answering, and answering
signed until the DS record's TTL has passed, until deSEC's key is published: whether it
stops signing when its key leaves the registry is checked at the withdrawal, before
anything else moves.
