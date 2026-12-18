# edupkg.github.io

Website and APT repository of [edupkg](https://edupkg.github.io): unofficial
Debian packages for education.

## How the APT repository works

No package files are stored in git. Each project listed in `repos.conf`
publishes its `.deb` files as **GitHub release assets**, with an `apt.env`
asset saying where they go (`SUITE=trixie`, `COMPONENT=moodle-5.3`).

The **Publish** workflow (`.github/workflows/publish.yml`):

1. downloads the newest releases of each project (`KEEP=3`);
2. builds `debian/` with `apt-ftparchive`: `pool/<suite>/<component>/` and
   `dists/<suite>/` (Packages for amd64, arm64 and all);
3. signs `Release` (`InRelease`, `Release.gpg`) with the signing subkey in the
   `APT_SIGNING_KEY` secret;
4. deploys the site and the repository to GitHub Pages.

It runs on every push, when a project's release workflow asks for it, and
hourly as a fallback (it only deploys when a release changed).

### Adding a project

1. Make its release workflow upload the `.deb` files and an `apt.env`.
2. Add `edupkg/<project>` to `repos.conf`.
3. Add it to the package table in `index.html`.

## Signing key

| Key | Fingerprint | Expires |
|---|---|---|
| Primary (certify only, kept offline) | `5F81 44F8 B039 C3E0 F728 8BD6 210B DF33 0106 721C` | 2031-12-17 |
| Signing subkey (in CI) | `E2B4 3DC0 8D82 F063` | 2028-12-17 |

**Before the subkey expires**, extend it (or add a new one) with the
primary key, then update the public key here and the CI secret:

```sh
gpg --quick-set-expire <primary-fpr> 2y <subkey-fpr>
gpg --export <primary-fpr> > edupkg-archive-keyring.gpg
gpg --armor --export <primary-fpr> > edupkg-archive-keyring.asc
gpg --armor --export-secret-subkeys <primary-fpr> | gh secret set APT_SIGNING_KEY -R edupkg/edupkg.github.io
```

Clients only see the new expiry date after they download the keyring again
(`setup.sh` does that), so publish the extension well before the old date.
