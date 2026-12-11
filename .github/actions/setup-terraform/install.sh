#!/usr/bin/env bash
set -euo pipefail

# Require the GitHub Actions runner environment and requested Terraform version.
: "${RUNNER_OS:?RUNNER_OS must be set}"
: "${RUNNER_ARCH:?RUNNER_ARCH must be set}"
: "${RUNNER_TEMP:?RUNNER_TEMP must be set}"
: "${GITHUB_PATH:?GITHUB_PATH must be set}"
: "${TERRAFORM_VERSION:?TERRAFORM_VERSION must be set}"

# Map the runner OS/architecture to HashiCorp's release archive naming.
if [[ "${RUNNER_OS}" != "Linux" ]]; then
  echo "::error::Unsupported runner OS: ${RUNNER_OS} (only Linux is supported)"
  exit 1
fi

case "${RUNNER_ARCH}" in
  X64) arch=amd64 ;;
  ARM64) arch=arm64 ;;
  *)
    echo "::error::Unsupported runner architecture: ${RUNNER_ARCH}"
    exit 1
    ;;
esac

# Require an exact X.Y.Z release version (no ranges, tags, or path characters).
if [[ ! "${TERRAFORM_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::Invalid Terraform version '${TERRAFORM_VERSION}'; expected an exact X.Y.Z release"
  exit 1
fi

# Look up the committed SHA-256 for this archive in checksums.sha256 and fail
# closed if it is missing, duplicated, or malformed.
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
archive="terraform_${TERRAFORM_VERSION}_linux_${arch}.zip"
checksums_file="${script_dir}/checksums.sha256"

matches="$(awk -v file="${archive}" 'NF == 2 && !/^[[:space:]]*#/ && $2 == file { print $1 }' "${checksums_file}")"
if [[ -z "${matches}" ]]; then
  echo "::error::No committed SHA-256 checksum for ${archive} in checksums.sha256"
  exit 1
fi

match_count="$(printf '%s\n' "${matches}" | wc -l | tr -d ' ')"
if [[ "${match_count}" -ne 1 ]]; then
  echo "::error::Expected exactly 1 checksum entry for ${archive} in checksums.sha256, found ${match_count}"
  exit 1
fi

expected_sha256="${matches}"
if [[ ! "${expected_sha256}" =~ ^[a-f0-9]{64}$ ]]; then
  echo "::error::Invalid SHA-256 format for ${archive} in checksums.sha256"
  exit 1
fi

# Download the release archive into a temporary directory (removed on exit) and
# verify it against the committed checksum before extracting anything.
download_dir="$(mktemp -d "${RUNNER_TEMP}/terraform-download.XXXXXX")"
trap 'rm -rf "${download_dir}"' EXIT

url="https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/${archive}"
echo "Downloading ${url}"
curl -fsSL --retry 5 --retry-all-errors -o "${download_dir}/${archive}" "${url}"

echo "${expected_sha256}  ${download_dir}/${archive}" | sha256sum --check --strict -

# Extract only the terraform binary and prepend it to GITHUB_PATH so subsequent
# steps resolve our verified binary ahead of anything preinstalled on the runner.
bin_dir="$(mktemp -d "${RUNNER_TEMP}/terraform-bin.XXXXXX")"
unzip -q -o "${download_dir}/${archive}" terraform -d "${bin_dir}"
chmod 0755 "${bin_dir}/terraform"

echo "${bin_dir}" >> "${GITHUB_PATH}"
"${bin_dir}/terraform" version
