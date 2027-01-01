# Runtime bootstrap

The first bootstrap stage is superseded by the feature runtime in `runtime/ProstoTokRuntime.m`. The target is TikTok 48.2.0 (482034), thin arm64. The constructor checks the host bundle identifier and exact version before installing anything; a different version runs plain.

The runtime now includes guarded feed list hooks, a local region profile (locale/time zone/carrier metadata), avatar shapes and rotation, a weather overlay, persistent settings, JSON export/import, diagnostics, and the floating PT menu. It is still an independent, version-specific runtime: every hook is optional and writes an `OK` or `MISS` line into the diagnostics page.

Build locally on macOS with Xcode command-line tools:

```bash
tools/build_runtime.sh
```

The output is `build/runtime/ProstoTok.dylib`. GitHub Actions builds the same target and uploads it as the `prostotok-runtime` artifact, together with the module ZIP. Run `#199` (`53194057946`, commit `929c5d6`) passed the runtime build, module packaging, installer build, 10 Python tests and 6 Swift tests.

The next gate is a real signed launch on the target iPhone:
- both binaries contain a compatible arm64 slice;
- the app executable has enough unused load-command space;
- the patched app is re-signed by the user;
- TikTok launches and the runtime log appears;
- the diagnostics page reports which hooks installed;
- no unexpected crashes occur during feed scrolling;
- each switch is tested separately and settings survive a restart.

Only after that test should `mod.json` compatibility or individual feature behavior be described as verified.
