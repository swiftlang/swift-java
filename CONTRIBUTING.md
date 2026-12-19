## Legal

By submitting a pull request, you represent that you have the right to license
your contribution to Apple and the community, and agree by submitting the patch
that your contributions are licensed under the Apache 2.0 license (see
`LICENSE.txt`).

## How to submit a bug report

Please ensure to specify the following:

* Commit hash
* Contextual information (e.g. what you were trying to achieve with swift-java)
* Simplest possible steps to reproduce
  * The more complex the steps, the lower the priority.
  * A pull request with failing test case is preferred, but it's just fine to paste the test case into the issue description.
* Anything that might be relevant in your opinion, such as:
  * Swift version or the output of `swift --version`
  * OS version and the output of `uname -a`

### Example

```
Commit hash: b17a8a9f0f814c01a56977680cb68d8a779c951f

Context:
While testing my application that uses swift-java, I noticed that ...

Steps to reproduce:
1. ...
2. ...
3. ...
4. ...

$ swift --version
Swift version 4.0.2 (swift-4.0.2-RELEASE)
Target: x86_64-unknown-linux-gnu

Operating system: Ubuntu Linux 16.04 64-bit

$ uname -a
Linux beefy.machine 4.4.0-101-generic #124-Ubuntu SMP Fri Nov 10 18:29:59 UTC 2017 x86_64 x86_64 x86_64 GNU/Linux

My system has IPv6 disabled.
```

## Writing a Patch

A good patch is:

1. Concise, and contains as few changes as needed to achieve the end result.
2. Tested, ensuring that any tests provided failed before the patch and pass after it.
3. Documented, adding API documentation as needed to cover new functions and properties.
4. Accompanied by a great commit message, using our commit message template.

### Code style and design

#### Swift style and API design

- **Prefer named types over complex tuples.** Define a small `struct` or `enum` instead of passing or returning multi-field named tuples.
- **Use existing domain typealiases** (such as `JavaClassName` and `JavaFullyQualifiedTypeName`) instead of raw `String` where they clarify what a value represents.
- **Keep predicates small and language-oriented.** Expose reusable predicates named after language concepts (for example `hasFailableInitializer`, `hasThrowingInitializer`, `hasAsyncInitializer`) and combine them with `!` / `&&` at the call site, rather than adding single-use helpers.
- **Centralize configuration defaults on `Configuration`.** Add `effective<OptionName>` computed properties on `Configuration` instead of repeating `config.someOption ?? defaultValue` across callers.
- **Avoid raw array indexing.** Prefer `.first`, pattern matching, or an explicit `precondition` with a clear message instead of `array[0]`.

#### Naming and Java idioms

- **Use the project's terminology.** Refer to the tools as `swift-java wrap-java` (or `wrap-java`) and `jextract`. Avoid turning CLI command names into adjectives or verbs in internal Swift function names (for example, prefer `arrayLeafType(of:)` over `jextractedArrayLeafType(of:)`).
- **Follow Java naming conventions in generated APIs.** Generated Java exception types should end with `...Exception` so they read naturally in Java `catch` blocks.
- **Annotate JNI upcall targets.** On Java methods invoked only from Swift through JNI, add:
  ```java
  @SuppressWarnings("unused") // Called by Swift through JNI upcall
  ```
- **Avoid reflection `setAccessible` workarounds** when visibility can be adjusted cleanly instead.

#### Generate bindings, do not hand-roll them

- Do not hand-write `@JavaClass` or JNI wrappers for Java/JDK types in `Sources/SwiftJava` or `Sources/JavaStdlib`. Add the class to the module's `swift-java.config` and run `./scripts/wrap-java-generate.sh`. CI checks that generated wrappers under `**/generated/*.swift` stay in sync with `wrap-java`.
- Reuse shared JNI types and Swift syntax analysis from `swift-java-jni-core` and `swift-binding-generator-core` rather than duplicating them in `swift-java`.

#### Codegen and runtime correctness

- **Fix root causes in analysis or lowering** instead of patching symptoms in code printers, and avoid duplicating expansion logic across multiple printers.
- **Do not evaluate Swift calls twice** in generated thunks or wrappers if the expression can have side effects. Bind the result once and reuse it.
- **Do not swallow errors with `try?`** when failures should be propagated or surfaced.
- **Respect JNI local reference ownership.** Do not manually call `DeleteLocalRef` on a reference already owned by a wrapper holder whose `deinit` releases it.

#### Comments and prose

- Pull request descriptions and documentation should be human written, or human adjusted, do not generate large swaths of text which are difficult to read or review.
- Keep comments and documentation concise, accurate, and focus on the "why" something is happening, and not the "how".
- Avoid multiple TODO or FIXME items if you can fix them immediately; Explain in pull requests and discussion why a task must be left for later, and file issues for follow-up tasks.

### Testing

#### Use meaningful chunks in source-gen assertions

When testing code generation with `assertOutput`, assert on whole, meaningful generated chunks (an entire generated method, thunk, or declaration block) rather than one line per chunk. One-line chunks only prove that each line appeared somewhere in the file and can pass completely broken output.

At the same time, avoid asserting the entire generated file or function into a test when only a specific piece of it is being tested, as that makes tests brittle to unrelated generator changes. Use `detectChunkByInitialLines: 1` (the repo convention for JNI/FFM tests) and `...` wildcards for irrelevant interior lines when helpful.

Bad (one line per chunk - passes even if lines are reordered or belong to different methods):

```swift
try assertOutput(
  input: source,
  .jni,
  .java,
  expectedChunks: [
    "public static MyClass[] makeArray() {",
    "return result;",
    "}",
  ]
)
```

Good (whole generated method as a multi-line chunk):

```swift
try assertOutput(
  input: source,
  .jni,
  .java,
  detectChunkByInitialLines: 1,
  expectedChunks: [
    """
    public static MyClass[] makeArray(SwiftArena swiftArena) {
      long[] selfPointers = SwiftModule.$makeArray();
      ...
      return result;
    }
    """
  ]
)
```

Make use of the `...` mechanism in chunk assertions when you want to ignore a few lines of code between meaningful pieces of a chunk.

#### Parameterize tests over modes

Write new tests with Swift Testing (`@Test`). When a test covers both `.jni` and `.ffm` modes, prefer a single parameterized `@Test(arguments: ...)` over duplicating test functions and input strings.

#### Add end-to-end runtime tests in `Samples/`

The projects under `Samples/` serve as both end-to-end runtime tests and live documentation:

- For `jextract` features, add Swift definitions and JUnit tests exercising them in `Samples/SwiftJavaExtractJNISampleApp` (and `Samples/SwiftJavaExtractFFMSampleApp` when FFM is supported).
- For `wrap-java` or JavaKit macro features, add Swift tests in `Samples/JavaKitSampleApp` (or the relevant sample app).

You can run the same sample validation script CI uses:

```bash
.github/scripts/validate_sample.sh Samples/SwiftJavaExtractJNISampleApp
```

### Documentation and snippets

#### Keep feature docs up to date

When adding or changing user-facing features, update the corresponding DocC articles in `Sources/SwiftJavaDocumentation/Documentation.docc/` (such as `FeaturesJextract.md`, `FeaturesJavaKitMacros.md`, or `FeaturesOverview.md`).

#### Use symlinked snippets from real tests

Do not copy-paste Swift or Java signatures into documentation articles. Instead, pull snippets directly from compiled, tested code in `Samples/`:

1. Wrap the relevant code in a sample or test file with slice markers:
   ```swift
   // snippet.myFeature
   public func example() -> Int64 { 42 }
   // snippet.end
   ```
2. Add a symlink in `Snippets/` pointing to that sample/test file. Never edit or add standalone files directly in `Snippets/` (see `Snippets/__DO_NOT_EDIT_SYMLINK_ONLY__`).
3. Reference the slice in DocC with `@Snippet(path: "Snippets/<SymlinkName>", slice: "myFeature")`.

#### Document `Configuration` options with examples

Doc comments (`///`) on properties in `Sources/SwiftJavaConfigurationShared/Configuration.swift` are used to generate the configuration reference documentation. Include concise Swift and Java examples in doc comments for new options.

#### Regenerating generated docs

Some documentation is generated from source and checked in, so CI can catch it drifting out of date. If you changed `Configuration.swift` or a CLI command's flags/help text, run `scripts/generate-docs.sh` (and `scripts/generate-cli-help-snippets.sh` if CLI help changed) and commit the generated changes. You can also run `.github/scripts/validate_docs.sh` to mirror the CI documentation check.

### Soundness checks

CI will validate "soundness" of all contributions, this includes checks for:

- **License headers:** Every new source file (Swift, Java, Kotlin, shell scripts) must include the standard Swift.org Apache 2.0 license header.
- **Formatting:** Format Swift sources with swift-format according to the project's style (`.swift-format`).
- **Focused diffs:** Avoid committing unrelated files.

### Run CI checks locally

You can run the Github Actions workflows locally using
[act](https://github.com/nektos/act). To run all the jobs that run on a pull
request, use the following command:

```
% act pull_request
```

To run just a single job, use `workflow_call -j <job>`, and specify the inputs
the job expects. For example, to run just shellcheck:

```
% act workflow_call -j soundness --input shell_check_enabled=true
```

To bind-mount the working directory to the container, rather than a copy, use
`--bind`. For example, to run just the formatting, and have the results
reflected in your working directory:

```
% act --bind workflow_call -j soundness --input format_check_enabled=true
```

If you'd like `act` to always run with certain flags, these can be placed in
an `.actrc` file either in the current working directory or your home
directory, for example:

```
--container-architecture=linux/amd64
--remote-name upstream
--action-offline-mode
```

For frequent contributors, we recommend running the soundness checks before pushing. You can wire that up as a [git pre-push hook](https://git-scm.com/book/en/v2/Customizing-Git-Git-Hooks):

```bash
cat << 'EOF' > .git/hooks/pre-push
#!/bin/sh
exec act workflow_call -j soundness --input format_check_enabled=true --input shell_check_enabled=true
EOF
chmod +x .git/hooks/pre-push
```

This only allows the `git push` to complete if the checks pass.

In the case of formatting issues, `git add` the formatting changes and attempt the push again.

### Related repositories

Some changes may need to be made outside `swift-java`, because core JNI functionality or the core of the Swift source analysis live in separate repositories part of the `swift-java` project:

- [swift-binding-generator-core](https://github.com/swiftlang/swift-binding-generator-core): home of `SwiftExtract` (Swift syntax parsing, symbol tables, declaration/type analysis), which handles how Swift declarations or types are parsed and analyzed. This project is reused by various language binding generators.
- [swift-java-jni-core](https://github.com/swiftlang/swift-java-jni-core): low-level JNI headers (`CJNI`) and core JNI types/helpers.

When a feature spans repositories, develop and test the changes together against local checkouts by cloning the repositories next to your `swift-java` checkout and pointing the corresponding environment variables at them:

```bash
export PROJECT_ROOT= # the directory containing your checkouts
cd $PROJECT_ROOT
ls
> swift-java
> swift-java-jni-core
> swift-binding-generator-core
> # ...and all the others here

export SWIFT_JAVA_JNI_CORE_PATH=$PROJECT_ROOT/swift-java-jni-core
export SWIFT_BINDING_GENERATOR_CORE_PATH=$PROJECT_ROOT/swift-binding-generator-core
swift build
```

## How to contribute your work

Please open a pull request at https://github.com/swiftlang/swift-java. Make sure the CI passes, and then wait for code review.
