# setup-terraform

Downloads a pinned Linux Terraform binary from `releases.hashicorp.com`,
verifies the archive against a SHA-256 checksum committed in
`checksums.sha256`, and prepends it to `GITHUB_PATH`.

## Usage

```yaml
- name: Setup Terraform
  uses: ./.github/actions/setup-terraform
  with:
    version: "1.17.3"
```
