output "go_pages_hostname" {
  description = "The pages.dev hostname of the go site's project: the target of go's CNAME in zones.yaml."
  value       = module.go.pages_hostname
}
