# Flecha APT repository

This repository publishes the official, signed Debian repository for the
Flecha programming language. It promotes the exact `.deb` package qualified by
the Flecha release workflow; it does not rebuild the compiler.

## Install Flecha

Flecha currently supports 64-bit Debian and Ubuntu systems (`amd64`). Install
the repository and the complete toolchain with one command:

```sh
curl --proto '=https' --tlsv1.2 -fsSL \
  https://apt.flecha-lang.org/install.sh \
  | sudo bash
```

The installer downloads the archive key and source definition over HTTPS,
verifies their expected checksums, installs them with fixed permissions, runs
`apt-get update`, and installs `flecha`. Repository setup is required only
once; future installs and upgrades use the normal APT commands:

```sh
sudo apt-get update
sudo apt-get install flecha
```

The installer accepts no arguments or configuration overrides and must run as
root. To audit it before running it, download and inspect it first:

```sh
curl --proto '=https' --tlsv1.2 -fsSLo flecha-install.sh \
  https://apt.flecha-lang.org/install.sh
less flecha-install.sh
sudo bash flecha-install.sh
rm flecha-install.sh
```

### Manual repository setup

The following commands are the auditable alternative to the bootstrap
installer. They install the same repository key and source definition:

```sh
sudo install -d -m 0755 /etc/apt/keyrings
curl --proto '=https' --tlsv1.2 -fsSL \
  https://apt.flecha-lang.org/flecha-archive-keyring.gpg \
  | sudo tee /etc/apt/keyrings/flecha-archive-keyring.gpg >/dev/null
curl --proto '=https' --tlsv1.2 -fsSL \
  https://apt.flecha-lang.org/flecha.sources \
  | sudo tee /etc/apt/sources.list.d/flecha.sources >/dev/null
sudo apt-get update
sudo apt-get install -y flecha
```

Verify the complete toolchain:

```sh
flecha --version
longbow --version
command -v flecha-lsp
```

The package installs the compiler, Longbow, language server, runtime, standard
library, documentation, and editor support together.

## Repository layout

- `releases.json` is the reviewed allowlist of release packages and SHA-256
  digests retained in the repository.
- `scripts/fetch-releases.sh` downloads each allowlisted package, verifies its
  checksum, and verifies its GitHub build-provenance attestation.
- `scripts/build-repository.sh` validates package metadata, creates APT indexes,
  signs `InRelease` and `Release.gpg`, and exports the public key.
- `.github/workflows/test.yml` qualifies the complete repository with an
  ephemeral signing key and tests the public bootstrap flow in a clean Ubuntu
  container.
- `.github/workflows/publish.yml` signs and atomically deploys the repository to
  GitHub Pages with the production key.

Add future stable versions to `releases.json`; do not remove old versions
unless a documented security response requires it.

## Production signing setup

Create a dedicated, offline-backed signing key. Export only its private key to
the GitHub Actions secret `APT_SIGNING_PRIVATE_KEY` and store its passphrase in
`APT_SIGNING_PASSPHRASE`:

```sh
gpg --quick-generate-key \
  'Flecha APT Repository <packages@flecha-lang.org>' rsa4096 sign 2y
gpg --armor --export-secret-keys KEY_FINGERPRINT \
  | gh secret set APT_SIGNING_PRIVATE_KEY --repo flecha-lang/apt
gh secret set APT_SIGNING_PASSPHRASE --repo flecha-lang/apt
```

Keep a revocation certificate and an encrypted backup outside GitHub. The
public key is generated during deployment from the imported private key, so the
published key and repository signatures cannot drift apart.

After setting the secrets, enable GitHub Pages with GitHub Actions as its
source and run the **Publish APT repository** workflow. Configure the DNS name
`apt.flecha-lang.org` as a CNAME for `flecha-lang.github.io`.

## Release promotion

For a new Flecha release:

1. Confirm the upstream GitHub Release and four-platform qualification passed.
2. Add the `.deb` version, asset name, and SHA-256 to `releases.json`.
3. Merge only after the APT test workflow clean-installs the package.
4. Run the publish workflow and verify the Pages deployment.
5. Test `apt-get update`, installation, compilation, and execution on a machine
   that has never used the Flecha repository.
