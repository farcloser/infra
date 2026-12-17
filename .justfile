# This file is the project's own.
# Add recipes leveraging provided `do` ready-made recipes, or create your own.
# The import must be kept: it mounts every shared limen task under `just do ...`.
import '.limen/just/main.just'
import '.limen/just/lib.just'

# The FIRST recipe defined here becomes `just`'s default.
lint: do::lint::default
fix: do::fix::default
test: check
security: do::security::default

dnsctl := '"$LIMEN_BUILD/tools/dnsctl"'

# The zones file, loaded and validated by dnsctl; no token, no network.
check: (_go-tool "dnsctl" "github.com/farcloser/dnsctl/cmd/dnsctl")
    {{ dnsctl }} check zones.yaml

# A plan with changes in it is the recipe doing its job, not a failure, so the 2
# dnsctl exits with when something would change is accepted here; run dnsctl plan
# directly to gate on it.
# What an apply would change, at deSEC and the registrar.
plan: (_go-tool "dnsctl" "github.com/farcloser/dnsctl/cmd/dnsctl")
    {{ dnsctl }} plan zones.yaml || [ $? -eq 2 ]

# Make deSEC and the registrar match the zones file.
apply: (_go-tool "dnsctl" "github.com/farcloser/dnsctl/cmd/dnsctl")
    {{ dnsctl }} apply zones.yaml

# Reads DESEC_ADMIN_TOKEN, which may manage every token of the account: never give it
# to a workflow.
# How the deSEC tokens zones.yaml names differ from the rights its zones imply.
tokens-plan: (_go-tool "dnsctl" "github.com/farcloser/dnsctl/cmd/dnsctl")
    {{ dnsctl }} tokens plan zones.yaml || [ $? -eq 2 ]

# A new token's secret is written once, to its own file under `secrets`, which must be
# outside every repository; move it where its runs read it, then delete the file.
# Give those tokens their rights, creating the ones the account lacks.
tokens-apply secrets: (_go-tool "dnsctl" "github.com/farcloser/dnsctl/cmd/dnsctl")
    {{ dnsctl }} tokens apply zones.yaml --secrets-dir={{ quote(secrets) }}
