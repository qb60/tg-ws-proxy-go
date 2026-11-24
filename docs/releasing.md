# Publishing a release

Use one `vMAJOR.MINOR.PATCH` tag per release. Start with `v0.1.0` for the first LuCI release. Use `v0.1.1` for fixes and `v0.2.0` for new features or breaking changes while the project is on `0.x`. After reaching `v1.0.0`, bump the major version for breaking changes. Choose the bump from the changes since the last release. The tag supplies the package version. [Semantic Versioning](https://semver.org/)

Merge the changes into `main` and wait for CI to pass. Fetch the latest refs and confirm that `origin/main` points to the commit you want to release.

```sh
git fetch --tags origin
git log -1 --oneline origin/main
git tag -a v0.1.0 -m "Release v0.1.0" origin/main
git push origin v0.1.0
```

Pushing the tag triggers the `release` workflow. Check the run in **Actions**, then verify that the binaries, both OpenWrt APKs, and the OpenWrt checksum file appear in **Releases**.

For a test build, use the artifacts from **OpenWrt packages** in the pull request. The release workflow publishes `v*` tags as stable releases, including tags with an `-rc` suffix.
