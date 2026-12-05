# Runtime bootstrap

The first runtime target is intentionally minimal. \`runtime/ProstoTokRuntime.m\` is compiled into an arm64 iOS dynamic library named \`ProstoTok.dylib\`. Its constructor checks that the host bundle identifier is TikTok and emits one diagnostic log line.

This bootstrap proves only that we can produce a correctly targeted dylib artifact. It does not contain feature hooks and is not a user-facing mod release.

Build locally on macOS with Xcode command-line tools:

\`\`\`bash
tools/build_runtime.sh
\`\`\`

The output is \`build/runtime/ProstoTok.dylib\`. GitHub Actions also builds this target and uploads it as the \`prostotok-runtime-bootstrap\` artifact.

The next gate is to test the dylib against the exact TikTok executable and confirm:
- both binaries contain a compatible arm64 slice;
- the app executable has enough unused load-command space;
- the patched app is re-signed by the user;
- TikTok launches and the constructor log appears;
- no unexpected crashes occur.

Only after that baseline works should we add individual feature hooks, one at a time. A runtime load test is not evidence that region spoofing, ad filtering, downloading, or other mod features work.
