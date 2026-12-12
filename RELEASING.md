# Releasing swift-java

This document is for maintainers: how swift-java's Java libraries get published
to Maven Central, and how to cut a release.

How to depend on the published libraries is described in the
[README](./README.md#consuming-the-java-libraries).

## How publishing works

[`.github/workflows/publish.yml`](.github/workflows/publish.yml) publishes
`swiftkit-core`, `swiftkit-ffm` and `swiftkit-native`:

| Trigger                                    | Version          | Published to                                             |
| ------------------------------------------ | ---------------- | -------------------------------------------------------- |
| Push to `main`                             | `X.Y.Z-SNAPSHOT` | https://central.sonatype.com/repository/maven-snapshots/ |
| Push of a SemVer tag                       | `N.N.N`, `N.N.N-beta4` | Maven Central                                            |

- Pull requests run the full test suite ([`pull_request.yml`](.github/workflows/pull_request.yml)), and it must pass.
- A merge to `main` publishes a snapshot, but only after the tests pass on that commit.
- A stable release is published by pushing a signed release tag.
- Every run uses the same two jobs, after `wrapper-validation` has checked
  `gradle/wrapper/gradle-wrapper.jar` against Gradle's published checksum.
  - `natives` builds `libSwiftJava` and `libSwiftRuntimeFunctions` on every platform in its matrix.
  - `publish` signs all modules and uploads them with Gradle's `maven-publish`.
- Snapshots go straight to the snapshots repository.
- Releases go to the OSSRH Staging API. [`central-release.sh`](.github/scripts/central-release.sh)
  then publishes them automatically and waits for Central's validation.
- To update Gradle, run `./gradlew wrapper --gradle-version <version>` twice, so the jar is updated too.
- To build with a newer Swift, update `SWIFT_VERSION`, the `swift:X.Y-*` images and Linux
  classifiers in `publish.yml`, and the classifier table in [Java artifacts](#java-artifacts).
- To add a platform, add a matrix entry.

The Gradle side lives in:
- [`build.gradle.kts`](./build.gradle.kts): version computation
- [`build-logic.java-publishing-conventions`](BuildLogic/src/main/kotlin/build-logic.java-publishing-conventions.gradle.kts): POM metadata, signing, and the `staging` and `sonatype` repositories, applied by every published module
- [`SwiftKitNative/build.gradle.kts`](SwiftKitNative/build.gradle.kts): the per-platform classifier jars

## Java artifacts

`swiftkit-native` is published with one classifier jar per platform:

| Classifier                        | Platform                     |
| --------------------------------- | ---------------------------- |
| `osx-aarch_64`                    | macOS, Apple silicon         |
| `ubuntu22.04-swift_6.3-x86_64`    | Ubuntu 22.04, x86_64         |
| `ubuntu22.04-swift_6.3-aarch_64`  | Ubuntu 22.04, arm64          |
| `ubuntu24.04-swift_6.3-x86_64`    | Ubuntu 24.04, x86_64         |
| `ubuntu24.04-swift_6.3-aarch_64`  | Ubuntu 24.04, arm64          |

## The `publish-jar` environment

The `publish` job of the publish workflow runs in the `publish-jar` environment
and reads four of its secrets:

| Secret                               | Value                                                    |
| ------------------------------------ | -------------------------------------------------------- |
| `SONATYPE_USER`                      | Portal user token username                               |
| `SONATYPE_TOKEN`                     | Portal user token password                               |
| `ORG_GRADLE_PROJECT_SIGNINGKEY`      | Contents of `private.asc`, including the BEGIN/END lines |
| `ORG_GRADLE_PROJECT_SIGNINGPASSWORD` | The key's passphrase                                     |

## Cutting a release

1. From a clean `main`, run `./scripts/release.sh`. It asks for the version,
   pins `swift-java-jni-core` to its latest release in `Package.swift`, checks
   that the Swift and Gradle builds pass, and pushes a `release/<version>` branch.
2. Open a pull request for that branch, qualify the release, and merge it.
3. Tag the merge commit on `main` and push the tag:

   ```bash
   git tag -s <version> -m <version>
   git push origin <version>
   ```

   This starts the publish workflow, which publishes `<version>` to Maven
   Central. Follow it in the workflow run on GitHub:
   the `Publish` step uploads the artifacts, hands them to the Central Portal as
   a deployment, and polls the Portal until Central has validated it (up to 30
   minutes). If Central rejects the deployment, the run fails and prints
   Central's errors. Once published, it can take a while until the artifacts
   show up on https://central.sonatype.com and in Maven Central's search.
4. Create a GitHub release for the tag.
5. Run `./scripts/release.sh --next` (or press Enter in the still running script)
   to point `swift-java-jni-core` back at `main` for the next development cycle.

> **Releases are permanent.** A published version can't be changed or deleted.
> If something ships broken, fix it and release the next patch version.

## Troubleshooting

- Check what would be uploaded, without credentials (unsigned without a key):

  ```bash
  rm -rf build/staging-deploy
  ./gradlew publishAllPublicationsToStagingRepository
  find build/staging-deploy -type f
  ```

- Check that signing works with the real key, without uploading anything:

  ```bash
  export ORG_GRADLE_PROJECT_signingKey="$(gpg --armor --export-secret-keys <KEY_ID>)"
  read -rs ORG_GRADLE_PROJECT_signingPassword && export ORG_GRADLE_PROJECT_signingPassword   # type the passphrase
  rm -rf build/staging-deploy
  ./gradlew --no-daemon publishAllPublicationsToStagingRepository
  find build/staging-deploy -name '*.jar' -exec gpg --verify {}.asc {} \;
  ```
