# One block per site. The content repository deploys itself: Cloudflare pulls
# it on push. What is declared here is that the site exists, where, and by
# what name; the matching CNAME is in zones.yaml. The module is forkcloser's,
# at a commit: it moves only when this ref does.

# The vanity import host for farcloser's Go modules: one page per module
# path, each carrying its go-import tag.
module "go" {
  source = "https://github.com/forkcloser/infra/archive/35bed9ac555b4d9254c89e22206ac3b2c54f2e96.tar.gz//infra-35bed9ac555b4d9254c89e22206ac3b2c54f2e96/modules/static-site"

  account_id = var.cloudflare_account_id
  name       = "website-go"
  owner      = "farcloser"
  repository = "website-go"
  zone       = "farcloser.world"
  subname    = "go"
}
